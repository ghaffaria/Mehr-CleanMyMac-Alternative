import Foundation

public enum PerformanceTrashService {
    public static func canRemove(_ item: PerformanceItem, home: URL, systemHome: Bool) -> Bool {
        switch item.kind {
        case .backgroundItem:
            guard !item.isShared else { return false }
            let root = home.appendingPathComponent("Library/LaunchAgents", isDirectory: true)
                .standardizedFileURL.path
            let path = URL(fileURLWithPath: item.path).standardizedFileURL.path
            return path.hasPrefix(root + "/") && path.hasSuffix(".plist")
        case .loginItem:
            if systemHome { return true }
            let fixtureRoot = home.standardizedFileURL.path
            let path = URL(fileURLWithPath: item.path).standardizedFileURL.path
            return path.hasPrefix(fixtureRoot + "/")
        }
    }

    @discardableResult
    public static func remove(_ item: PerformanceItem, home: URL, systemHome: Bool) throws -> ReceiptItem {
        guard canRemove(item, home: home, systemHome: systemHome) else {
            throw TrashError.protectedPath(item.path)
        }
        switch item.kind {
        case .backgroundItem:
            let trashURL = try TrashMover.move(item.url)
            return .trashed(name: item.name, originalPath: item.path, trashURL: trashURL, bytes: 0)
        case .loginItem:
            if systemHome {
                try removeSystemLoginItem(named: item.label)
                return .cleared(name: item.name, originalPath: item.path, bytes: 0)
            }
            try removeFixtureLoginItem(item, home: home)
            return .cleared(name: item.name, originalPath: item.path, bytes: 0)
        }
    }

    private static func removeFixtureLoginItem(_ item: PerformanceItem, home: URL) throws {
        let url = home.appendingPathComponent("Library/LoginItems.plist")
        guard let data = try? Data(contentsOf: url),
              var rows = try PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [[String: String]] else {
            throw TrashError.protectedPath(item.path)
        }
        rows.removeAll { $0["path"] == item.path }
        let updated = try PropertyListSerialization.data(fromPropertyList: rows, format: .xml, options: 0)
        try updated.write(to: url)
        if FileManager.default.fileExists(atPath: item.path) {
            _ = try TrashMover.move(item.url)
        }
    }

    private static func removeSystemLoginItem(named name: String) throws {
        let escaped = name.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let script = "tell application \"System Events\" to delete login item \"\(escaped)\""
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]
        process.standardError = Pipe()
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            throw TrashError.protectedPath(name)
        }
    }
}

public enum MaintenanceRunner {
    public static func run(_ task: MaintenanceTask, home: URL, allowSystemChanges: Bool) throws -> String {
        switch task {
        case .flushDNS:
            guard allowSystemChanges else {
                return "Flush DNS Cache was skipped in the fixture session."
            }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/dscacheutil")
            process.arguments = ["-flushcache"]
            try process.run()
            process.waitUntilExit()
            if process.terminationStatus != 0 {
                throw NSError(domain: "Mehr.Performance", code: 1, userInfo: [
                    NSLocalizedDescriptionKey: "macOS did not flush the DNS cache."
                ])
            }
            return "DNS cache flushed."
        case .clearQuickLookCache:
            let cache = home.appendingPathComponent("Library/Caches/com.apple.QuickLook.thumbnailcache", isDirectory: true)
            guard FileManager.default.fileExists(atPath: cache.path) else {
                return "No Quick Look cache was found."
            }
            _ = try TrashMover.move(cache)
            return "Quick Look cache moved to Trash."
        }
    }
}
