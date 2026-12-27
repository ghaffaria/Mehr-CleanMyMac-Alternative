import CryptoKit
import Foundation
import XCTest
@testable import MacCareCore

final class MehrUpdateTests: XCTestCase {
    private func release(tag: String = "v0.17.10", host: String = "github.com",
                         digest: String = "sha256:" + String(repeating: "a", count: 64)) -> Data {
        Data("""
        {"tag_name":"\(tag)","draft":false,"prerelease":false,"assets":[{
          "name":"Mehr.dmg","size":12,"digest":"\(digest)",
          "browser_download_url":"https://\(host)/ghaffaria/Mehr-CleanMyMac-Alternative/releases/download/\(tag)/Mehr.dmg"
        }]}
        """.utf8)
    }

    func testComparesVersionComponentsAndPreventsDowngrades() throws {
        XCTAssertEqual(try MehrUpdate.parse(release(), after: "0.17.9")?.version, "0.17.10")
        XCTAssertNil(try MehrUpdate.parse(release(), after: "0.17.10"))
        XCTAssertNil(try MehrUpdate.parse(release(), after: "0.18.0"))
    }

    func testRejectsUntrustedOrIncompleteReleaseMetadata() {
        XCTAssertThrowsError(try MehrUpdate.parse(release(host: "example.com"), after: "0.17.9"))
        XCTAssertThrowsError(try MehrUpdate.parse(release(digest: ""), after: "0.17.9"))
        XCTAssertThrowsError(try MehrUpdate.parse(release(tag: "v0.18.0-beta"), after: "0.17.9"))
    }

    func testRejectsTamperedImageBeforeInstallation() async throws {
        let update = try XCTUnwrap(MehrUpdate.parse(release(), after: "0.17.9"))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        let image = folder.appendingPathComponent("Mehr.dmg")
        try Data(repeating: 0, count: update.size).write(to: image)
        do {
            try await update.install(image: image, at: folder.appendingPathComponent("Mehr.app")) { _ in
                XCTFail("Unexpected restart")
            }
            XCTFail("Expected verification failure")
        } catch {
            XCTAssertEqual(error as? MehrUpdate.Failure, .invalidDownload)
        }
    }

    func testRejectsAppWithWrongIdentifier() async throws {
        let folder = try makeUpdateFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let destination = folder.appendingPathComponent("Mehr.app")
        try makeSignedApp(at: destination, identifier: "local.arg.Mehr", version: "0.17.5")
        let image = try makeDiskImage(
            in: folder,
            identifier: "com.example.Other",
            version: "0.17.6"
        )
        let update = try update(for: image, version: "0.17.6")
        do {
            try await update.install(image: image, at: destination, lockURL: folder.appendingPathComponent("update.lock")) { _ in
                XCTFail("Unexpected restart")
            }
            XCTFail("Expected invalid app")
        } catch {
            XCTAssertEqual(error as? MehrUpdate.Failure, .invalidApp)
        }
        XCTAssertEqual(bundleVersion(at: destination), "0.17.5")
    }

    func testInstallsVerifiedAppAndRollsBackWhenRestartFails() async throws {
        let folder = try makeUpdateFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let destination = folder.appendingPathComponent("Mehr.app")
        try makeSignedApp(at: destination, identifier: "local.arg.Mehr", version: "0.17.5")
        let image = try makeDiskImage(in: folder, identifier: "local.arg.Mehr", version: "0.17.6")
        let update = try update(for: image, version: "0.17.6")
        let lockURL = folder.appendingPathComponent("update.lock")

        try await update.install(image: image, at: destination, lockURL: lockURL) { _ in }
        XCTAssertEqual(bundleVersion(at: destination), "0.17.6")

        try makeSignedApp(at: destination, identifier: "local.arg.Mehr", version: "0.17.5")
        do {
            try await update.install(image: image, at: destination, lockURL: lockURL) { _ in
                throw CocoaError(.executableLoad)
            }
            XCTFail("Expected restart failure")
        } catch {
            XCTAssertEqual(error as? MehrUpdate.Failure, .restart)
        }
        XCTAssertEqual(bundleVersion(at: destination), "0.17.5")
    }

    private func makeUpdateFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("MehrUpdate-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func update(for image: URL, version: String) throws -> MehrUpdate {
        let data = try Data(contentsOf: image)
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        return MehrUpdate(
            version: version,
            downloadURL: image,
            size: data.count,
            digest: "sha256:\(digest)"
        )
    }

    private func makeDiskImage(in folder: URL, identifier: String, version: String) throws -> URL {
        let stage = folder.appendingPathComponent("stage-\(version)-\(identifier)", isDirectory: true)
        try FileManager.default.createDirectory(at: stage, withIntermediateDirectories: true)
        try makeSignedApp(at: stage.appendingPathComponent("Mehr.app"), identifier: identifier, version: version)
        let image = folder.appendingPathComponent("Mehr-\(version).dmg")
        try run("/usr/bin/hdiutil", ["create", "-volname", "Mehr", "-srcfolder", stage.path, "-ov", "-format", "UDZO", image.path])
        return image
    }

    private func makeSignedApp(at url: URL, identifier: String, version: String) throws {
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
        let macos = url.appendingPathComponent("Contents/MacOS", isDirectory: true)
        try FileManager.default.createDirectory(at: macos, withIntermediateDirectories: true)
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>CFBundleIdentifier</key><string>\(identifier)</string>
            <key>CFBundleExecutable</key><string>Mehr</string>
            <key>CFBundleName</key><string>Mehr</string>
            <key>CFBundlePackageType</key><string>APPL</string>
            <key>CFBundleShortVersionString</key><string>\(version)</string>
            <key>CFBundleVersion</key><string>1</string>
        </dict>
        </plist>
        """
        try plist.write(to: url.appendingPathComponent("Contents/Info.plist"), atomically: true, encoding: .utf8)
        let executable = macos.appendingPathComponent("Mehr")
        try "#!/bin/zsh\nexit 0\n".write(to: executable, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
        try run("/usr/bin/codesign", ["--force", "--sign", "-", url.path])
    }

    private func bundleVersion(at url: URL) -> String? {
        let info = url.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: info),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return nil
        }
        return plist["CFBundleShortVersionString"] as? String
    }

    private func run(_ launchPath: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launchPath)
        process.arguments = arguments
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0, "\(launchPath) \(arguments.joined(separator: " "))")
    }
}
