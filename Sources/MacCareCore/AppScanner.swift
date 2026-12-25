import Foundation

public actor AppScanner {
    private var cancelFlag = ScanCancelFlag()

    public init() {}

    public func cancel() {
        cancelFlag.cancel()
    }

    public func scan(
        options: AppScanOptions,
        progress: (@Sendable (ScanProgress) -> Void)? = nil
    ) async throws -> AppScanResult {
        cancelFlag = ScanCancelFlag()
        let flag = cancelFlag
        return try await Task.detached(priority: .userInitiated) {
            try AppScanWorker(options: options, cancelFlag: flag, progress: progress).scan()
        }.value
    }
}

private struct AppScanWorker {
    let options: AppScanOptions
    let cancelFlag: ScanCancelFlag
    let progressBox: ScanProgressBox

    init(options: AppScanOptions, cancelFlag: ScanCancelFlag, progress: (@Sendable (ScanProgress) -> Void)?) {
        self.options = options
        self.cancelFlag = cancelFlag
        self.progressBox = ScanProgressBox(progress: progress, reportEvery: 8)
    }

    func scan() throws -> AppScanResult {
        var apps: [InstalledApp] = []
        var skipped = 0

        for root in options.applicationRoots {
            try checkCancelled()
            apps += scanApps(in: root, skipped: &skipped)
        }

        let installedIDs = Set(apps.map(\.bundleIdentifier).filter { !$0.isEmpty })
        let installedNames = Set(apps.map { $0.name.replacingOccurrences(of: ".app", with: "").lowercased() })

        apps = apps.map { app in
            var copy = app
            let related = relatedPaths(for: app)
            copy.relatedPaths = related
            copy.relatedSize = related.reduce(Int64(0)) { partial, path in
                partial + ScanSupport.directorySize(of: URL(fileURLWithPath: path), cancelFlag: cancelFlag).size
            }
            return copy
        }

        var leftovers = try scanInstallers(skipped: &skipped)
        leftovers += scanLeftoverFiles(installedIDs: installedIDs, installedNames: installedNames, skipped: &skipped)

        return AppScanResult(
            apps: apps.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending },
            leftovers: leftovers.sorted { $0.size > $1.size },
            skippedCount: skipped
        )
    }

    private func scanApps(in root: URL, skipped: inout Int) -> [InstalledApp] {
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        let children: [URL]
        do {
            children = try FileManager.default.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
                options: [.skipsHiddenFiles]
            )
        } catch {
            skipped += 1
            return []
        }

        var apps: [InstalledApp] = []
        for child in children {
            if cancelFlag.isCancelled { break }
            let isApp = child.pathExtension == "app"
            let isDirectory = (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if isApp {
                if let app = readApp(child) {
                    apps.append(app)
                    progressBox.add(files: 1, bytes: app.size, path: child.path)
                } else {
                    skipped += 1
                }
            } else if isDirectory {
                apps += scanApps(in: child, skipped: &skipped)
            }
        }
        return apps
    }

    private func readApp(_ url: URL) -> InstalledApp? {
        let infoURL = infoPlistURL(for: url)
        let info = infoURL.flatMap { NSDictionary(contentsOf: $0) as? [String: Any] }
        let bundleID = info?["CFBundleIdentifier"] as? String ?? ""
        let version = (info?["CFBundleShortVersionString"] as? String)
            ?? (info?["CFBundleVersion"] as? String)
            ?? ""
        let displayName = (info?["CFBundleDisplayName"] as? String)
            ?? (info?["CFBundleName"] as? String)
            ?? url.deletingPathExtension().lastPathComponent
        let size = ScanSupport.directorySize(of: url, cancelFlag: cancelFlag).size
        let receiptRoot = infoURL?.deletingLastPathComponent().deletingLastPathComponent() ?? url
        let receipt = receiptRoot.appendingPathComponent("Contents/_MASReceipt/receipt")
        let store: AppStoreKind = FileManager.default.fileExists(atPath: receipt.path) ? .appStore : .other
        let vendor = vendorName(bundleID: bundleID, store: store)
        let protected = url.path.hasPrefix("/System/") || bundleID.hasPrefix("com.apple.") && url.path.hasPrefix("/System")

        return InstalledApp(
            name: displayName.hasSuffix(".app") ? displayName : "\(displayName).app",
            path: url.path,
            bundleIdentifier: bundleID,
            version: version,
            size: size,
            lastUsed: lastUsedDate(url),
            store: store,
            vendor: vendor,
            isSystemProtected: protected || url.path.hasPrefix("/System/")
        )
    }

    private func relatedPaths(for app: InstalledApp) -> [String] {
        let home = options.home
        let baseName = app.name.replacingOccurrences(of: ".app", with: "")
        let bundleID = app.bundleIdentifier
        var candidates: [String] = [
            home.appendingPathComponent("Library/Application Support/\(baseName)").path,
            home.appendingPathComponent("Library/Logs/\(baseName)").path
        ]
        if !bundleID.isEmpty {
            let named = [
                "Library/Application Support/\(bundleID)",
                "Library/Caches/\(bundleID)",
                "Library/Preferences/\(bundleID).plist",
                "Library/Logs/\(bundleID)",
                "Library/Saved Application State/\(bundleID).savedState",
                "Library/Containers/\(bundleID)",
                "Library/HTTPStorages/\(bundleID)",
                "Library/WebKit/\(bundleID)",
                "Library/Application Scripts/\(bundleID)",
                "Library/Cookies/\(bundleID).binarycookies",
                "Library/LaunchAgents/\(bundleID).plist",
                "Library/Receipts/\(bundleID).plist",
                "Library/Receipts/\(bundleID).bom"
            ]
            candidates += named.map { home.appendingPathComponent($0).path }
            candidates += groupContainerPaths(home: home, bundleID: bundleID)
            candidates += launchAgentPaths(home: home, bundleID: bundleID, appName: baseName)
            candidates += receiptPaths(bundleID: bundleID)
        }
        var seen = Set<String>()
        return candidates.compactMap { path in
            let standardized = URL(fileURLWithPath: path).standardizedFileURL.path
            guard FileManager.default.fileExists(atPath: standardized) else { return nil }
            guard seen.insert(standardized).inserted else { return nil }
            return standardized
        }
    }

    private func groupContainerPaths(home: URL, bundleID: String) -> [String] {
        let root = home.appendingPathComponent("Library/Group Containers")
        guard let children = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
            return []
        }
        return children.compactMap { child in
            let name = child.lastPathComponent
            if name == bundleID || name.contains(bundleID) || name.hasSuffix(".\(bundleID)") {
                return child.path
            }
            return nil
        }
    }

    private func launchAgentPaths(home: URL, bundleID: String, appName: String) -> [String] {
        let root = home.appendingPathComponent("Library/LaunchAgents")
        guard let children = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
            return []
        }
        return children.compactMap { child in
            guard child.pathExtension == "plist" else { return nil }
            let name = child.deletingPathExtension().lastPathComponent
            if name == bundleID || name.hasPrefix(bundleID + ".") || name.localizedCaseInsensitiveContains(appName) {
                return child.path
            }
            if let plist = NSDictionary(contentsOf: child),
               let label = plist["Label"] as? String,
               label == bundleID || label.hasPrefix(bundleID + ".") {
                return child.path
            }
            return nil
        }
    }

    private func receiptPaths(bundleID: String) -> [String] {
        let roots = [
            options.home.appendingPathComponent("Library/Receipts"),
            URL(fileURLWithPath: "/Library/Receipts")
        ]
        var paths: [String] = []
        for root in roots {
            for ext in ["plist", "bom"] {
                let url = root.appendingPathComponent("\(bundleID).\(ext)")
                if FileManager.default.fileExists(atPath: url.path) {
                    paths.append(url.path)
                }
            }
        }
        return paths
    }

    private func scanInstallers(skipped: inout Int) throws -> [AppLeftover] {
        var items: [AppLeftover] = []
        let extensions: Set<String> = ["dmg", "pkg", "iso"]
        for root in options.installerRoots {
            try checkCancelled()
            guard FileManager.default.fileExists(atPath: root.path) else { continue }
            guard let children = try? FileManager.default.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: ScanSupport.resourceKeys,
                options: [.skipsHiddenFiles]
            ) else {
                skipped += 1
                continue
            }
            for child in children where extensions.contains(child.pathExtension.lowercased()) {
                let size = ScanSupport.allocatedSize(of: child)
                items.append(AppLeftover(name: child.lastPathComponent, path: child.path, size: size, kind: .installer))
                progressBox.add(files: 1, bytes: size, path: child.path)
            }
        }
        return items
    }

    private func scanLeftoverFiles(installedIDs: Set<String>, installedNames: Set<String>, skipped: inout Int) -> [AppLeftover] {
        var items: [AppLeftover] = []
        let roots: [(String, Bool)] = [
            ("Library/Preferences", false),
            ("Library/Application Support", true),
            ("Library/Caches", true),
            ("Library/Logs", true),
            ("Library/Containers", true),
            ("Library/Group Containers", true),
            ("Library/HTTPStorages", true),
            ("Library/WebKit", true),
            ("Library/Saved Application State", true),
            ("Library/Application Scripts", true),
            ("Library/LaunchAgents", false),
            ("Library/Receipts", false)
        ]
        for (relative, directoriesOnly) in roots {
            let root = options.home.appendingPathComponent(relative)
            guard FileManager.default.fileExists(atPath: root.path) else { continue }
            guard let children = try? FileManager.default.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) else {
                skipped += 1
                continue
            }
            for child in children {
                if cancelFlag.isCancelled { break }
                let identity = leftoverIdentity(child)
                guard isOrphanIdentity(identity, installedIDs: installedIDs, installedNames: installedNames) else { continue }
                let isDirectory = (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                if directoriesOnly && !isDirectory { continue }
                let size = isDirectory
                    ? ScanSupport.directorySize(of: child, cancelFlag: cancelFlag).size
                    : ScanSupport.allocatedSize(of: child)
                if size <= 0 { continue }
                items.append(AppLeftover(name: child.lastPathComponent, path: child.path, size: size, kind: .leftoverFile))
                progressBox.add(files: 1, bytes: size, path: child.path)
            }
        }
        return items
    }

    private func leftoverIdentity(_ url: URL) -> String {
        var name = url.lastPathComponent
        for suffix in [".plist", ".savedState", ".binarycookies", ".bom"] where name.hasSuffix(suffix) {
            name = String(name.dropLast(suffix.count))
        }
        return name
    }

    private func isOrphanIdentity(_ identity: String, installedIDs: Set<String>, installedNames: Set<String>) -> Bool {
        let lowered = identity.lowercased()
        if identity.hasPrefix("com.apple.") || identity.hasPrefix("group.com.apple.") { return false }
        if identity.hasPrefix(".") { return false }
        if installedNames.contains(lowered) { return false }
        if installedIDs.contains(identity) { return false }
        if installedIDs.contains(where: { identity == $0 || identity.hasPrefix($0 + ".") || identity.contains($0) }) {
            return false
        }
        return identity.contains(".")
    }

    private func infoPlistURL(for appURL: URL) -> URL? {
        let standard = appURL.appendingPathComponent("Contents/Info.plist")
        if FileManager.default.fileExists(atPath: standard.path) {
            return standard
        }

        let wrapper = appURL.appendingPathComponent("Wrapper")
        guard let children = try? FileManager.default.contentsOfDirectory(at: wrapper, includingPropertiesForKeys: nil) else {
            return nil
        }
        for child in children where child.pathExtension == "app" {
            let nested = child.appendingPathComponent("Contents/Info.plist")
            if FileManager.default.fileExists(atPath: nested.path) {
                return nested
            }
        }
        return nil
    }

    private func lastUsedDate(_ url: URL) -> Date? {
        let values = try? url.resourceValues(forKeys: [.contentAccessDateKey, .attributeModificationDateKey])
        return values?.contentAccessDate ?? values?.attributeModificationDate
    }

    private func vendorName(bundleID: String, store: AppStoreKind) -> String {
        if bundleID.hasPrefix("com.apple.") { return "Apple" }
        if bundleID.localizedCaseInsensitiveContains("adobe") { return "Adobe" }
        if store == .appStore { return "App Store" }
        let parts = bundleID.split(separator: ".")
        if parts.count >= 2 { return String(parts[1]).capitalized }
        return "Other"
    }

    private func checkCancelled() throws {
        if cancelFlag.isCancelled || Task.isCancelled {
            throw ScanError.cancelled
        }
    }
}
