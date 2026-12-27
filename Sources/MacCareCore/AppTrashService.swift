import AppKit
import Foundation

public enum AppTrashService {
    public static func canTrashApp(_ app: InstalledApp, home: URL) -> Bool {
        if app.isSystemProtected { return false }
        let path = PathSafety.resolvedPath(app.path)
        if path.hasPrefix("/System/") { return false }
        if path.contains("/Mehr.app") || path.contains("/Apollo.app") { return false }
        let allowed = [
            PathSafety.resolvedPath("/Applications"),
            PathSafety.resolvedPath(home.appendingPathComponent("Applications").path)
        ]
        return allowed.contains { path.hasPrefix($0 + "/") } && path.hasSuffix(".app")
    }

    public static func canTrashLeftover(_ item: AppLeftover, home: URL) -> Bool {
        let path = PathSafety.resolvedPath(item.path)
        let roots = leftoverRoots(home: home).map(PathSafety.resolvedPath)
        if roots.contains(path) { return false }
        return roots.contains { path.hasPrefix($0 + "/") }
    }

    public static func leftoverRoots(home: URL) -> [String] {
        [
            home.appendingPathComponent("Downloads").path,
            home.appendingPathComponent("Desktop").path,
            home.appendingPathComponent("Library/Preferences").path,
            home.appendingPathComponent("Library/Application Support").path,
            home.appendingPathComponent("Library/Caches").path,
            home.appendingPathComponent("Library/Logs").path,
            home.appendingPathComponent("Library/Saved Application State").path,
            home.appendingPathComponent("Library/Containers").path,
            home.appendingPathComponent("Library/Group Containers").path,
            home.appendingPathComponent("Library/HTTPStorages").path,
            home.appendingPathComponent("Library/WebKit").path,
            home.appendingPathComponent("Library/Application Scripts").path,
            home.appendingPathComponent("Library/LaunchAgents").path,
            home.appendingPathComponent("Library/Receipts").path,
            home.appendingPathComponent("Library/Cookies").path,
            "/Library/Receipts"
        ]
    }

    @discardableResult
    public static func moveAppToTrash(_ app: InstalledApp, home: URL, relatedPaths: [String]? = nil) throws -> [ReceiptItem] {
        guard canTrashApp(app, home: home) else {
            throw TrashError.protectedPath(app.path)
        }
        var receipts: [ReceiptItem] = []
        if FileManager.default.fileExists(atPath: app.path) {
            let trashURL = try trashItem(at: app.url)
            receipts.append(.trashed(name: app.name, originalPath: app.path, trashURL: trashURL, bytes: app.size))
        }
        let paths = relatedPaths ?? app.relatedPaths
        for related in paths where app.relatedPaths.contains(related) {
            let item = AppLeftover(name: URL(fileURLWithPath: related).lastPathComponent, path: related, size: 0, kind: .leftoverFile)
            if canTrashLeftover(item, home: home), FileManager.default.fileExists(atPath: related) {
                let trashURL = try trashItem(at: item.url)
                receipts.append(.trashed(name: item.name, originalPath: item.path, trashURL: trashURL, bytes: item.size))
            }
        }
        return receipts
    }

    @discardableResult
    public static func moveLeftoverToTrash(_ item: AppLeftover, home: URL) throws -> ReceiptItem {
        guard canTrashLeftover(item, home: home) else {
            throw TrashError.protectedPath(item.path)
        }
        let trashURL = try trashItem(at: item.url)
        return .trashed(name: item.name, originalPath: item.path, trashURL: trashURL, bytes: item.size)
    }

    private static func trashItem(at url: URL) throws -> URL? {
        do {
            return try TrashMover.move(url)
        } catch {
            try trashWithFinder(url)
            return nil
        }
    }

    private static func trashWithFinder(_ url: URL) throws {
        let escaped = try PathSafety.appleScriptEscaped(url.path)
        let source = """
        tell application "Finder"
            delete POSIX file "\(escaped)"
        end tell
        """
        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else {
            throw TrashError.protectedPath(url.path)
        }
        script.executeAndReturnError(&error)
        if let error {
            let message = error[NSAppleScript.errorMessage] as? String ?? "Finder could not move the item to Trash."
            throw NSError(domain: "Apollo.Trash", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
        }
        if FileManager.default.fileExists(atPath: url.path) {
            throw NSError(
                domain: "Apollo.Trash",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "macOS did not move \(url.lastPathComponent) to Trash. Administrator approval may be required."]
            )
        }
    }
}
