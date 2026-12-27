import CryptoKit
import Darwin
import Foundation
import Security

public struct MehrUpdate: Sendable {
    public let version: String
    let downloadURL: URL
    let size: Int
    let digest: String

    private static let repository = "ghaffaria/Mehr-CleanMyMac-Alternative"
    public static let releasesURL = URL(string: "https://github.com/\(repository)/releases/latest")!

    private struct Release: Decodable {
        let tag_name: String
        let draft: Bool
        let prerelease: Bool
        let assets: [Asset]

        struct Asset: Decodable {
            let name: String
            let browser_download_url: String
            let size: Int
            let digest: String?
        }
    }

    enum Failure: String, LocalizedError {
        case unavailable = "GitHub could not provide the latest release. Try again later."
        case invalidRelease = "The release has no verifiable Mehr disk image."
        case invalidDownload = "The download failed verification. Try again."
        case invalidApp = "The disk image does not contain a valid copy of this version of Mehr."
        case installation = "Mehr could not replace this copy. Install the release from GitHub."
        case restart = "Mehr could not reopen the update. The previous version was restored."

        var errorDescription: String? { rawValue }
    }

    public static func latest(after current: String) async throws -> MehrUpdate? {
        let url = URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure.unavailable }
        return try parse(data, after: current)
    }

    static func parse(_ data: Data, after current: String) throws -> MehrUpdate? {
        let release = try JSONDecoder().decode(Release.self, from: data)
        guard !release.draft, !release.prerelease, release.tag_name.hasPrefix("v") else {
            throw Failure.invalidRelease
        }
        let version = String(release.tag_name.dropFirst())
        guard try components(current).lexicographicallyPrecedes(components(version)) else { return nil }
        let url = URL(string: "https://github.com/\(repository)/releases/download/\(release.tag_name)/Mehr.dmg")!
        guard let asset = release.assets.first(where: { $0.name == "Mehr.dmg" }),
              asset.browser_download_url == url.absoluteString,
              (1...256 * 1024 * 1024).contains(asset.size),
              let digest = asset.digest, digest.wholeMatch(of: /sha256:[a-f0-9]{64}/) != nil else {
            throw Failure.invalidRelease
        }
        return MehrUpdate(version: version, downloadURL: url, size: asset.size, digest: digest)
    }

    private static func components(_ version: String) throws -> [Int] {
        let parts = version.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { throw Failure.invalidRelease }
        return try parts.map { part in
            guard let number = Int(part), number >= 0, String(number) == part else {
                throw Failure.invalidRelease
            }
            return number
        }
    }

    public func downloadAndInstall(at destination: URL, restart: @MainActor (URL) async throws -> Void) async throws {
        let (image, response) = try await URLSession.shared.download(from: downloadURL)
        defer { try? FileManager.default.removeItem(at: image) }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure.unavailable }
        try await install(image: image, at: destination, restart: restart)
    }

    func install(
        image: URL,
        at destination: URL,
        lockURL: URL = MehrUpdate.defaultLockURL,
        restart: @MainActor (URL) async throws -> Void
    ) async throws {
        let files = FileManager.default
        let data = try Data(contentsOf: image, options: .mappedIfSafe)
        let checksum = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard data.count == size, checksum == digest.dropFirst(7) else {
            throw Failure.invalidDownload
        }
        try files.createDirectory(at: lockURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !files.fileExists(atPath: lockURL.path) {
            files.createFile(atPath: lockURL.path, contents: Data())
        }
        let fd = open(lockURL.path, O_RDWR | O_CLOEXEC)
        guard fd >= 0 else { throw Failure.installation }
        defer { close(fd) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { throw Failure.installation }

        // Bundle caches Info.plist by path, even after a different app has replaced the original.
        let info = try Data(contentsOf: destination.appendingPathComponent("Contents/Info.plist"))
        let current = try PropertyListSerialization.propertyList(from: info, format: nil) as? [String: Any]
        guard destination.pathExtension == "app",
              try destination.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false,
              current?["CFBundleIdentifier"] as? String == "local.arg.Mehr",
              let installed = current?["CFBundleShortVersionString"] as? String,
              try Self.components(installed).lexicographicallyPrecedes(Self.components(version)) else {
            throw Failure.installation
        }

        let work = try files.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                 appropriateFor: destination, create: true)
        var cleanUp = true
        defer { if cleanUp { try? files.removeItem(at: work) } }
        let candidate = work.appendingPathComponent("Mehr.app")
        try copyApp(from: image, into: candidate)
        try verifyApp(candidate, replacing: destination)
        try Task.checkCancellation()
        try swap(destination, candidate)
        do {
            try await restart(destination)
        } catch {
            // Preserve the backup if a second filesystem error prevents the rollback.
            cleanUp = false
            do {
                try swap(destination, candidate)
                cleanUp = true
            } catch {
                throw NSError(domain: "Mehr.Update", code: 1, userInfo: [
                    NSLocalizedDescriptionKey: "Restart failed. The previous copy is at \(candidate.path)."
                ])
            }
            throw Failure.restart
        }
    }

    private func copyApp(from image: URL, into candidate: URL) throws {
        let files = FileManager.default
        let mount = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try files.createDirectory(at: mount, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: mount) }
        try diskImage(["attach", "-readonly", "-nobrowse", "-noautoopen", "-mountpoint", mount.path, image.path])
        defer { try? diskImage(["detach", mount.path]) }
        let source = mount.appendingPathComponent("Mehr.app")
        let attributes = try source.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard attributes.isDirectory == true, attributes.isSymbolicLink == false else { throw Failure.invalidApp }
        try files.copyItem(at: source, to: candidate)
    }

    private func diskImage(_ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure.invalidDownload }
    }

    static var defaultLockURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Mehr/update.lock")
    }

    private func verifyApp(_ url: URL, replacing destination: URL) throws {
        var code: SecStaticCode?
        var requirement: SecRequirement?
        let flags = SecCSFlags(rawValue: UInt32(kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate))
        let requirementText = "identifier \"local.arg.Mehr\""
        guard SecRequirementCreateWithString(requirementText as CFString, [], &requirement) == errSecSuccess,
              let requirement,
              SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess,
              let code, SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess,
              let app = Bundle(url: url), app.bundleIdentifier == "local.arg.Mehr",
              app.infoDictionary?["CFBundleShortVersionString"] as? String == version,
              app.infoDictionary?["CFBundleExecutable"] as? String == "Mehr",
              let executable = app.executableURL, FileManager.default.isExecutableFile(atPath: executable.path) else {
            throw Failure.invalidApp
        }
        if let destinationTeam = signingTeam(of: destination) {
            guard signingTeam(of: url) == destinationTeam else {
                throw Failure.invalidApp
            }
        }
    }

    private func signingTeam(of url: URL) -> String? {
        var code: SecStaticCode?
        var info: CFDictionary?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess,
              let code,
              SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let dictionary = info as? [String: Any] else {
            return nil
        }
        return dictionary[kSecCodeInfoTeamIdentifier as String] as? String
    }

    private func swap(_ first: URL, _ second: URL) throws {
        guard renamex_np(first.path, second.path, UInt32(RENAME_SWAP)) == 0 else {
            throw Failure.installation
        }
    }
}
