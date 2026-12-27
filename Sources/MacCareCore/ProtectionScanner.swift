import Foundation

public final class ProtectionScanner: @unchecked Sendable {
    private let cancelFlag = ScanCancelFlag()

    public init() {}

    public func cancel() {
        cancelFlag.cancel()
    }

    public func scan(home: URL, options: ProtectionScanOptions = ProtectionScanOptions()) throws -> ProtectionScanResult {
        let systemHome = home.standardizedFileURL.path == URL(fileURLWithPath: NSHomeDirectory()).standardizedFileURL.path
        var items: [ProtectionItem] = []

        if options.includePrivacy {
            items.append(contentsOf: scanPrivacy(home: home, includeBrowsers: options.includeBrowsers))
        }
        try checkCancel()
        if options.includePermissions {
            items.append(contentsOf: scanPermissions(home: home, systemHome: systemHome))
        }
        try checkCancel()
        if options.includeSystemSecurity {
            items.append(contentsOf: scanSystemSecurity(home: home, systemHome: systemHome))
        }
        try checkCancel()
        if options.includeAccessSharing {
            items.append(contentsOf: scanAccess(home: home, systemHome: systemHome))
        }
        try checkCancel()
        if options.includeDownloads {
            items.append(contentsOf: scanDownloads(home: home))
        }
        try checkCancel()
        if options.includeXProtect {
            items.append(contentsOf: scanXProtect(home: home, systemHome: systemHome))
        }

        items.sort {
            if $0.category.rawValue != $1.category.rawValue {
                return $0.category.rawValue < $1.category.rawValue
            }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
        return ProtectionScanResult(items: items)
    }

    private func checkCancel() throws {
        if cancelFlag.isCancelled {
            throw CancellationError()
        }
    }

    private func scanPrivacy(home: URL, includeBrowsers: Bool) -> [ProtectionItem] {
        var items: [ProtectionItem] = []
        let lists = home.appendingPathComponent("Library/Application Support/com.apple.sharedfilelist", isDirectory: true)
        let knownLists: [(String, String, String)] = [
            ("com.apple.LSSharedFileList.RecentDocuments.sfl2", "Recently Opened Documents", "Recent Items Lists"),
            ("com.apple.LSSharedFileList.RecentDocuments.sfl3", "Recently Opened Documents", "Recent Items Lists"),
            ("com.apple.LSSharedFileList.RecentApplications.sfl2", "Recently Used Applications", "Recent Items Lists"),
            ("com.apple.LSSharedFileList.RecentApplications.sfl3", "Recently Used Applications", "Recent Items Lists"),
            ("com.apple.LSSharedFileList.RecentServers.sfl2", "Recently Accessed Servers", "Recent Items Lists"),
            ("com.apple.LSSharedFileList.RecentServers.sfl3", "Recently Accessed Servers", "Recent Items Lists")
        ]
        var seenGroups = Set<String>()
        for (file, name, group) in knownLists {
            let url = lists.appendingPathComponent(file)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            if seenGroups.contains(name) { continue }
            seenGroups.insert(name)
            let count = max(1, estimatedRecordCount(at: url))
            items.append(
                ProtectionItem(
                    id: url.path,
                    name: name,
                    detail: "Recent items stored by macOS. Clearing the list does not delete the original files.",
                    path: url.path,
                    category: .privacy,
                    group: group,
                    severity: .info,
                    itemCount: count,
                    removable: true
                )
            )
        }

        if includeBrowsers {
            items.append(contentsOf: scanBrowser(
                name: "Safari",
                history: home.appendingPathComponent("Library/Safari/History.db"),
                cookies: home.appendingPathComponent("Library/Cookies/Cookies.binarycookies"),
                downloads: home.appendingPathComponent("Library/Safari/Downloads.plist")
            ))
            let chromeRoot = home.appendingPathComponent("Library/Application Support/Google/Chrome", isDirectory: true)
            items.append(contentsOf: scanChromiumProfiles(browser: "Google Chrome", root: chromeRoot))
            let edgeRoot = home.appendingPathComponent("Library/Application Support/Microsoft Edge", isDirectory: true)
            items.append(contentsOf: scanChromiumProfiles(browser: "Microsoft Edge", root: edgeRoot))
            items.append(contentsOf: scanFirefox(home: home))
        }
        return items
    }

    private func scanBrowser(name: String, history: URL, cookies: URL, downloads: URL) -> [ProtectionItem] {
        var items: [ProtectionItem] = []
        if FileManager.default.fileExists(atPath: history.path) {
            let count = sqliteCount(history, sql: "SELECT COUNT(*) FROM history_items;")
                ?? sqliteCount(history, sql: "SELECT COUNT(*) FROM urls;")
                ?? 1
            items.append(browserItem(name: "\(name) History", path: history, count: count, detail: "Local browsing history stored on this Mac."))
        }
        if FileManager.default.fileExists(atPath: cookies.path) {
            items.append(browserItem(name: "\(name) Cookies", path: cookies, count: 1, detail: "Local cookies stored on this Mac."))
        }
        if FileManager.default.fileExists(atPath: downloads.path) {
            items.append(browserItem(name: "\(name) Downloads List", path: downloads, count: 1, detail: "Local download history stored on this Mac."))
        }
        return items
    }

    private func scanChromiumProfiles(browser: String, root: URL) -> [ProtectionItem] {
        guard let profiles = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else {
            return []
        }
        var items: [ProtectionItem] = []
        for profile in profiles where profile.hasDirectoryPath {
            let history = profile.appendingPathComponent("History")
            let cookies = profile.appendingPathComponent("Cookies")
            if FileManager.default.fileExists(atPath: history.path) {
                let count = sqliteCount(history, sql: "SELECT COUNT(*) FROM urls;") ?? 1
                items.append(browserItem(
                    name: "\(browser) History · \(profile.lastPathComponent)",
                    path: history,
                    count: count,
                    detail: "Local browsing history stored on this Mac."
                ))
            }
            if FileManager.default.fileExists(atPath: cookies.path) {
                items.append(browserItem(
                    name: "\(browser) Cookies · \(profile.lastPathComponent)",
                    path: cookies,
                    count: 1,
                    detail: "Local cookies stored on this Mac."
                ))
            }
        }
        return items
    }

    private func scanFirefox(home: URL) -> [ProtectionItem] {
        let root = home.appendingPathComponent("Library/Application Support/Firefox/Profiles", isDirectory: true)
        guard let profiles = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else {
            return []
        }
        var items: [ProtectionItem] = []
        for profile in profiles where profile.hasDirectoryPath {
            let places = profile.appendingPathComponent("places.sqlite")
            let cookies = profile.appendingPathComponent("cookies.sqlite")
            if FileManager.default.fileExists(atPath: places.path) {
                let count = sqliteCount(places, sql: "SELECT COUNT(*) FROM moz_places;") ?? 1
                items.append(browserItem(
                    name: "Firefox History · \(profile.lastPathComponent)",
                    path: places,
                    count: count,
                    detail: "Local browsing history stored on this Mac."
                ))
            }
            if FileManager.default.fileExists(atPath: cookies.path) {
                items.append(browserItem(
                    name: "Firefox Cookies · \(profile.lastPathComponent)",
                    path: cookies,
                    count: 1,
                    detail: "Local cookies stored on this Mac."
                ))
            }
        }
        return items
    }

    private func browserItem(name: String, path: URL, count: Int, detail: String) -> ProtectionItem {
        ProtectionItem(
            id: path.path,
            name: name,
            detail: detail,
            path: path.path,
            category: .privacy,
            group: name.components(separatedBy: " · ").first ?? name,
            severity: .info,
            itemCount: max(count, 1),
            removable: true
        )
    }

    private func scanPermissions(home: URL, systemHome: Bool) -> [ProtectionItem] {
        var databases = [home.appendingPathComponent("Library/Application Support/com.apple.TCC/TCC.db")]
        if systemHome {
            databases.append(URL(fileURLWithPath: "/Library/Application Support/com.apple.TCC/TCC.db"))
        }
        var items: [ProtectionItem] = []
        var readable = false
        for database in databases where FileManager.default.fileExists(atPath: database.path) {
            let rows = sqliteRows(
                database,
                sql: "SELECT client, service, auth_value FROM access;"
            )
            if rows.isEmpty && !canReadSQLite(database) {
                continue
            }
            readable = true
            for row in rows {
                let parts = row.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
                guard parts.count >= 3 else { continue }
                let client = parts[0]
                let service = parts[1]
                let auth = Int(parts[2]) ?? 0
                guard auth == 2 || auth == 3 else { continue }
                let title = permissionTitle(service)
                items.append(
                    ProtectionItem(
                        id: "\(database.path)|\(client)|\(service)",
                        name: appName(for: client),
                        detail: "\(title) is allowed for this app.",
                        path: client.hasPrefix("/") ? client : database.path,
                        category: .permissions,
                        group: title,
                        severity: sensitivePermission(service) ? .warning : .info,
                        itemCount: 1,
                        removable: false,
                        settingsURL: permissionSettingsURL(service)
                    )
                )
            }
        }
        if items.isEmpty {
            items.append(
                ProtectionItem(
                    id: "permissions-unavailable",
                    name: readable ? "No granted permissions found" : "Permission list needs Full Disk Access",
                    detail: readable
                        ? "Mehr did not find allowed camera, microphone, or disk permissions."
                        : "macOS keeps the permission database private. Grant Full Disk Access to Mehr to review which apps can use the camera, microphone, screen, and files.",
                    path: home.appendingPathComponent("Library/Application Support/com.apple.TCC/TCC.db").path,
                    category: .permissions,
                    group: "Application Permissions",
                    severity: readable ? .ok : .warning,
                    removable: false,
                    settingsURL: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
                )
            )
        }
        return items
    }

    private func scanSystemSecurity(home: URL, systemHome: Bool) -> [ProtectionItem] {
        let status = systemHome ? liveSecurityStatus() : fixtureStatus(home: home)
        return [
            statusItem(
                id: "filevault",
                name: "FileVault",
                on: status["fileVault"] == "on",
                onDetail: "The startup disk is encrypted.",
                offDetail: "The startup disk is not encrypted. Turn on FileVault in System Settings.",
                path: "/System",
                settings: "x-apple.systempreferences:com.apple.preference.security?FDE"
            ),
            statusItem(
                id: "firewall",
                name: "Firewall",
                on: status["firewall"] == "on",
                onDetail: "The application firewall is on.",
                offDetail: "The application firewall is off. Incoming connections are less restricted.",
                path: "/System",
                settings: "x-apple.systempreferences:com.apple.preference.security?Firewall"
            ),
            statusItem(
                id: "stealth",
                name: "Firewall Stealth Mode",
                on: status["stealth"] == "on",
                onDetail: "The Mac does not answer unsolicited probes.",
                offDetail: "Stealth mode is off. The Mac may answer network probes.",
                path: "/System",
                settings: "x-apple.systempreferences:com.apple.preference.security?Firewall",
                offSeverity: .info
            ),
            statusItem(
                id: "gatekeeper",
                name: "Gatekeeper",
                on: status["gatekeeper"] == "on",
                onDetail: "macOS checks apps before they open.",
                offDetail: "Gatekeeper is off. Apps from unidentified developers can open more easily.",
                path: "/System",
                settings: "x-apple.systempreferences:com.apple.preference.security?General"
            ),
            statusItem(
                id: "sip",
                name: "System Integrity Protection",
                on: status["sip"] == "on",
                onDetail: "System Integrity Protection is enabled.",
                offDetail: "System Integrity Protection is disabled. System files are less protected.",
                path: "/System",
                settings: nil,
                offSeverity: .critical
            ),
            statusItem(
                id: "autologin",
                name: "Automatic Login",
                on: (status["autoLogin"] ?? "").isEmpty,
                onDetail: "Automatic login is off.",
                offDetail: "Automatic login is on for \(status["autoLogin"] ?? "a user"). Anyone who starts the Mac can reach that account.",
                path: "/Library/Preferences/com.apple.loginwindow.plist",
                settings: "x-apple.systempreferences:com.apple.preferences.users",
                invert: true
            ),
            statusItem(
                id: "guest",
                name: "Guest Account",
                on: status["guest"] != "on",
                onDetail: "The guest account is off.",
                offDetail: "The guest account is on. A visitor can use the Mac without your password.",
                path: "/Library/Preferences/com.apple.loginwindow.plist",
                settings: "x-apple.systempreferences:com.apple.preferences.users",
                invert: true
            )
        ]
    }

    private func scanAccess(home: URL, systemHome: Bool) -> [ProtectionItem] {
        let status = systemHome ? liveSecurityStatus() : fixtureStatus(home: home)
        var items: [ProtectionItem] = [
            accessItem(
                id: "remote-login",
                name: "Remote Login (SSH)",
                enabled: status["remoteLogin"] == "on",
                path: "/System",
                settings: "x-apple.systempreferences:com.apple.preferences.sharing"
            ),
            accessItem(
                id: "screen-sharing",
                name: "Screen Sharing",
                enabled: status["screenSharing"] == "on",
                path: "/System",
                settings: "x-apple.systempreferences:com.apple.preferences.sharing"
            ),
            accessItem(
                id: "file-sharing",
                name: "File Sharing",
                enabled: status["fileSharing"] == "on",
                path: "/System",
                settings: "x-apple.systempreferences:com.apple.preferences.sharing"
            ),
            accessItem(
                id: "remote-management",
                name: "Remote Management",
                enabled: status["remoteManagement"] == "on",
                path: "/System",
                settings: "x-apple.systempreferences:com.apple.preferences.sharing"
            )
        ]

        let listeners = systemHome ? liveListeners() : fixtureListeners(home: home)
        for listener in listeners {
            items.append(
                ProtectionItem(
                    id: "listen-\(listener.port)-\(listener.process)",
                    name: "Listening port \(listener.port)",
                    detail: "\(listener.process) is accepting local network connections on port \(listener.port).",
                    path: listener.path,
                    category: .accessSharing,
                    group: "Listening Ports",
                    severity: riskyPort(listener.port) ? .warning : .info,
                    removable: false
                )
            )
        }

        let sshDir = home.appendingPathComponent(".ssh", isDirectory: true)
        let authorized = sshDir.appendingPathComponent("authorized_keys")
        if FileManager.default.fileExists(atPath: authorized.path) {
            let lines = (try? String(contentsOf: authorized, encoding: .utf8))?
                .split(whereSeparator: \.isNewline)
                .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty && !$0.hasPrefix("#") }
                .count ?? 0
            items.append(
                ProtectionItem(
                    id: authorized.path,
                    name: "SSH authorized keys",
                    detail: "\(lines) key(s) can log in to this account over SSH.",
                    path: authorized.path,
                    category: .accessSharing,
                    group: "SSH",
                    severity: lines > 0 ? .warning : .info,
                    itemCount: max(lines, 1),
                    removable: false
                )
            )
        }
        if let mode = posixMode(sshDir), mode & 0o077 != 0 {
            items.append(
                ProtectionItem(
                    id: sshDir.path + "-mode",
                    name: "SSH folder permissions",
                    detail: "The .ssh folder is readable by other users. It should be 700.",
                    path: sshDir.path,
                    category: .accessSharing,
                    group: "SSH",
                    severity: .warning,
                    removable: false
                )
            )
        }
        return items
    }

    private func scanDownloads(home: URL) -> [ProtectionItem] {
        let downloads = home.appendingPathComponent("Downloads", isDirectory: true)
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: downloads,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        let riskyExtensions: Set<String> = ["app", "dmg", "pkg", "command", "tool", "apk", "iso"]
        var items: [ProtectionItem] = []
        for file in files {
            let ext = file.pathExtension.lowercased()
            guard riskyExtensions.contains(ext) || FileManager.default.isExecutableFile(atPath: file.path) else { continue }
            guard hasQuarantine(file) else { continue }
            items.append(
                ProtectionItem(
                    id: file.path,
                    name: file.lastPathComponent,
                    detail: "This download still has a quarantine flag. Review it before opening.",
                    path: file.path,
                    category: .downloads,
                    group: "Downloads",
                    severity: .warning,
                    removable: true
                )
            )
        }
        return items
    }

    private func statusItem(
        id: String,
        name: String,
        on: Bool,
        onDetail: String,
        offDetail: String,
        path: String,
        settings: String?,
        offSeverity: ProtectionSeverity = .warning,
        invert: Bool = false
    ) -> ProtectionItem {
        let healthy = invert ? on : on
        return ProtectionItem(
            id: id,
            name: name,
            detail: healthy ? onDetail : offDetail,
            path: path,
            category: .systemSecurity,
            group: "System Security",
            severity: healthy ? .ok : offSeverity,
            removable: false,
            settingsURL: settings
        )
    }

    private func accessItem(id: String, name: String, enabled: Bool, path: String, settings: String) -> ProtectionItem {
        ProtectionItem(
            id: id,
            name: name,
            detail: enabled
                ? "\(name) is on. Another device may be able to reach this Mac."
                : "\(name) is off.",
            path: path,
            category: .accessSharing,
            group: "Sharing",
            severity: enabled ? .warning : .ok,
            removable: false,
            settingsURL: settings
        )
    }

    private func liveSecurityStatus() -> [String: String] {
        var status: [String: String] = [:]
        let fileVault = LocalCommand.run("/usr/bin/fdesetup", ["status"]).lowercased()
        status["fileVault"] = fileVault.contains("on") ? "on" : "off"
        let firewall = LocalCommand.run("/usr/libexec/ApplicationFirewall/socketfilterfw", ["--getglobalstate"]).lowercased()
        status["firewall"] = firewall.contains("enabled") ? "on" : "off"
        let stealth = LocalCommand.run("/usr/libexec/ApplicationFirewall/socketfilterfw", ["--getstealthmode"]).lowercased()
        status["stealth"] = stealth.contains("on") ? "on" : "off"
        let gatekeeper = LocalCommand.run("/usr/sbin/spctl", ["--status"]).lowercased()
        status["gatekeeper"] = gatekeeper.contains("enabled") ? "on" : "off"
        let sip = LocalCommand.run("/usr/bin/csrutil", ["status"]).lowercased()
        status["sip"] = sip.contains("enabled") ? "on" : "off"
        status["autoLogin"] = LocalCommand.run("/usr/bin/defaults", ["read", "/Library/Preferences/com.apple.loginwindow", "autoLoginUser"])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if status["autoLogin"]?.contains("does not exist") == true {
            status["autoLogin"] = ""
        }
        let guest = LocalCommand.run("/usr/bin/defaults", ["read", "/Library/Preferences/com.apple.loginwindow", "GuestEnabled"])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        status["guest"] = guest == "1" ? "on" : "off"
        status["remoteLogin"] = sharingEnabled("com.openssh.sshd") || listenerOpen(22) ? "on" : "off"
        status["screenSharing"] = sharingEnabled("com.apple.screensharing") || listenerOpen(5900) ? "on" : "off"
        status["fileSharing"] = listenerOpen(548) || listenerOpen(445) ? "on" : "off"
        status["remoteManagement"] = sharingEnabled("com.apple.RemoteDesktop.PrivilegeProxy") ? "on" : "off"
        return status
    }

    private func scanXProtect(home: URL, systemHome: Bool) -> [ProtectionItem] {
        let info = systemHome ? liveXProtect() : fixtureXProtect(home: home)
        let bundlePath = info["path"] ?? ""
        let version = info["version"] ?? ""
        let updated = info["updated"] ?? ""
        let definitions = info["definitions"] == "on"
        let present = !version.isEmpty && definitions
        var items = [
            ProtectionItem(
                id: "xprotect-definitions",
                name: "XProtect Definitions",
                detail: present
                    ? "XProtect \(version) is installed. Definitions were updated \(updated.isEmpty ? "at an unknown time" : updated). Mehr reports this status only and does not scan files for malware."
                    : "XProtect definitions were not found. macOS normally keeps these definitions on this Mac.",
                path: bundlePath,
                category: .xprotect,
                group: "XProtect",
                severity: present ? .ok : .warning,
                removable: false
            )
        ]
        if let appVersion = info["appVersion"], !appVersion.isEmpty {
            items.append(
                ProtectionItem(
                    id: "xprotect-app",
                    name: "XProtect Remediator",
                    detail: "XProtect Remediator \(appVersion) is installed. Mehr does not run a malware scan.",
                    path: info["appPath"] ?? "",
                    category: .xprotect,
                    group: "XProtect",
                    severity: .ok,
                    removable: false
                )
            )
        }
        if present, info["stale"] == "on" {
            items.append(
                ProtectionItem(
                    id: "xprotect-stale",
                    name: "XProtect Update Age",
                    detail: "The XProtect bundle has not changed in more than 45 days. macOS usually updates these definitions automatically.",
                    path: bundlePath,
                    category: .xprotect,
                    group: "XProtect",
                    severity: .info,
                    removable: false
                )
            )
        }
        return items
    }

    private func liveXProtect() -> [String: String] {
        let bundle = URL(fileURLWithPath: "/Library/Apple/System/Library/CoreServices/XProtect.bundle")
        let app = URL(fileURLWithPath: "/Library/Apple/System/Library/CoreServices/XProtect.app")
        let infoPlist = bundle.appendingPathComponent("Contents/Info.plist")
        let definitions = bundle.appendingPathComponent("Contents/Resources/XProtect.plist")
        let version = plistString(infoPlist, key: "CFBundleShortVersionString")
        let appVersion = plistString(app.appendingPathComponent("Contents/Info.plist"), key: "CFBundleShortVersionString")
        let values = try? bundle.resourceValues(forKeys: [.contentModificationDateKey])
        let updatedDate = values?.contentModificationDate
        let stale = updatedDate.map { Date().timeIntervalSince($0) > 45 * 24 * 60 * 60 } ?? false
        return [
            "path": bundle.path,
            "version": version,
            "updated": updatedDate?.formatted(date: .abbreviated, time: .omitted) ?? "",
            "definitions": FileManager.default.fileExists(atPath: definitions.path) ? "on" : "off",
            "appVersion": appVersion,
            "appPath": app.path,
            "stale": stale ? "on" : "off"
        ]
    }

    private func fixtureXProtect(home: URL) -> [String: String] {
        let url = home.appendingPathComponent("Library/Protection/xprotect.json")
        guard let data = try? Data(contentsOf: url),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: String] else {
            return [
                "path": home.appendingPathComponent("Library/Protection/XProtect.bundle").path,
                "version": "",
                "updated": "",
                "definitions": "off",
                "appVersion": "",
                "appPath": "",
                "stale": "off"
            ]
        }
        return object
    }

    private func plistString(_ url: URL, key: String) -> String {
        guard let data = try? Data(contentsOf: url),
              let object = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dict = object as? [String: Any] else {
            return ""
        }
        return dict[key] as? String ?? ""
    }

    private func fixtureStatus(home: URL) -> [String: String] {
        let url = home.appendingPathComponent("Library/Protection/status.json")
        guard let data = try? Data(contentsOf: url),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: String] else {
            return [
                "fileVault": "on",
                "firewall": "on",
                "stealth": "on",
                "gatekeeper": "on",
                "sip": "on",
                "autoLogin": "",
                "guest": "off",
                "remoteLogin": "off",
                "screenSharing": "off",
                "fileSharing": "off",
                "remoteManagement": "off"
            ]
        }
        return object
    }

    private func liveListeners() -> [(port: Int, process: String, path: String)] {
        let output = LocalCommand.run("/usr/sbin/lsof", ["-nP", "-iTCP", "-sTCP:LISTEN"])
        var rows: [(Int, String, String)] = []
        for line in output.split(separator: "\n").dropFirst() {
            let parts = line.split(whereSeparator: \.isWhitespace).map(String.init)
            guard parts.count >= 9 else { continue }
            let process = parts[0]
            let endpoint = parts[8]
            guard let port = Int(endpoint.split(separator: ":").last ?? "") else { continue }
            rows.append((port, process, "/"))
        }
        return Array(Set(rows.map { "\($0.0)|\($0.1)" })).sorted().compactMap { key in
            let bits = key.split(separator: "|")
            guard bits.count == 2, let port = Int(bits[0]) else { return nil }
            return (port, String(bits[1]), "/")
        }
    }

    private func fixtureListeners(home: URL) -> [(port: Int, process: String, path: String)] {
        let url = home.appendingPathComponent("Library/Protection/listeners.json")
        guard let data = try? Data(contentsOf: url),
              let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }
        return rows.compactMap { row in
            guard let port = row["port"] as? Int, let process = row["process"] as? String else { return nil }
            return (port, process, home.path)
        }
    }

    private func sharingEnabled(_ label: String) -> Bool {
        let output = LocalCommand.run("/bin/launchctl", ["print", "system/\(label)"]).lowercased()
        return output.contains("state = running") || output.contains("pid =")
    }

    private func listenerOpen(_ port: Int) -> Bool {
        liveListeners().contains { $0.port == port }
    }

    private func riskyPort(_ port: Int) -> Bool {
        [22, 23, 445, 548, 5900, 5901, 3389, 3283].contains(port)
    }

    private func estimatedRecordCount(at url: URL) -> Int {
        guard let data = try? Data(contentsOf: url) else { return 1 }
        let text = String(decoding: data, as: UTF8.self)
        let hits = text.components(separatedBy: "file://").count - 1
        return max(hits, 1)
    }

    private func sqliteCount(_ url: URL, sql: String) -> Int? {
        let output = LocalCommand.run("/usr/bin/sqlite3", ["-readonly", url.path, sql])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return Int(output)
    }

    private func sqliteRows(_ url: URL, sql: String) -> [String] {
        let output = LocalCommand.run("/usr/bin/sqlite3", ["-readonly", "-separator", "|", url.path, sql])
        return output.split(separator: "\n").map(String.init).filter { !$0.isEmpty }
    }

    private func canReadSQLite(_ url: URL) -> Bool {
        let output = LocalCommand.run("/usr/bin/sqlite3", ["-readonly", url.path, "SELECT COUNT(*) FROM access;"])
        return Int(output.trimmingCharacters(in: .whitespacesAndNewlines)) != nil
    }

    private func permissionTitle(_ service: String) -> String {
        switch service {
        case "kTCCServiceCamera": return "Camera"
        case "kTCCServiceMicrophone": return "Microphone"
        case "kTCCServiceScreenCapture": return "Screen Recording"
        case "kTCCServiceAccessibility": return "Accessibility"
        case "kTCCServiceSystemPolicyAllFiles": return "Full Disk Access"
        case "kTCCServiceSystemPolicyDesktopFolder": return "Desktop Folder"
        case "kTCCServiceSystemPolicyDocumentsFolder": return "Documents Folder"
        case "kTCCServiceSystemPolicyDownloadsFolder": return "Downloads Folder"
        case "kTCCServiceListenEvent": return "Input Monitoring"
        case "kTCCServicePostEvent": return "Input Control"
        case "kTCCServiceAppleEvents": return "Automation"
        case "kTCCServiceLocation": return "Location"
        case "kTCCServicePhotos": return "Photos"
        case "kTCCServiceAddressBook": return "Contacts"
        case "kTCCServiceCalendar": return "Calendar"
        case "kTCCServiceReminders": return "Reminders"
        case "kTCCServiceBluetoothAlways": return "Bluetooth"
        default: return service.replacingOccurrences(of: "kTCCService", with: "")
        }
    }

    private func sensitivePermission(_ service: String) -> Bool {
        [
            "kTCCServiceCamera",
            "kTCCServiceMicrophone",
            "kTCCServiceScreenCapture",
            "kTCCServiceAccessibility",
            "kTCCServiceSystemPolicyAllFiles",
            "kTCCServiceListenEvent",
            "kTCCServicePostEvent"
        ].contains(service)
    }

    private func permissionSettingsURL(_ service: String) -> String {
        switch service {
        case "kTCCServiceCamera":
            return "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera"
        case "kTCCServiceMicrophone":
            return "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
        case "kTCCServiceScreenCapture":
            return "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
        case "kTCCServiceAccessibility":
            return "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        case "kTCCServiceSystemPolicyAllFiles":
            return "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
        default:
            return "x-apple.systempreferences:com.apple.preference.security?Privacy"
        }
    }

    private func appName(for client: String) -> String {
        if client.hasPrefix("/") {
            return URL(fileURLWithPath: client).deletingPathExtension().lastPathComponent
        }
        return client
    }

    private func hasQuarantine(_ url: URL) -> Bool {
        let output = LocalCommand.run("/usr/bin/xattr", ["-p", "com.apple.quarantine", url.path])
        return !output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !output.lowercased().contains("no such xattr")
    }

    private func posixMode(_ url: URL) -> Int? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let mode = attrs[.posixPermissions] as? Int else {
            return nil
        }
        return mode
    }
}

struct LocalCommandResult {
    var output: String
    var status: Int32
}

enum LocalCommand {
    static func run(_ launchPath: String, _ arguments: [String], timeout: TimeInterval = 4) -> String {
        runWithStatus(launchPath, arguments, timeout: timeout).output
    }

    static func runWithStatus(_ launchPath: String, _ arguments: [String], timeout: TimeInterval = 4) -> LocalCommandResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launchPath)
        process.arguments = arguments
        let output = Pipe()
        let error = Pipe()
        process.standardOutput = output
        process.standardError = error
        do {
            try process.run()
        } catch {
            return LocalCommandResult(output: "", status: -1)
        }
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.05)
        }
        if process.isRunning {
            process.terminate()
            process.waitUntilExit()
            return LocalCommandResult(output: "", status: process.terminationStatus == 0 ? -1 : process.terminationStatus)
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        let err = error.fileHandleForReading.readDataToEndOfFile()
        let text = String(data: data, encoding: .utf8) ?? ""
        let combined: String
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            combined = String(data: err, encoding: .utf8) ?? ""
        } else {
            combined = text
        }
        return LocalCommandResult(output: combined, status: process.terminationStatus)
    }
}
