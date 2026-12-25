import Foundation

public enum ClutterTrashService {
    public static func canTrash(_ item: ClutterItem, home: URL) -> Bool {
        let roots = allowedRoots(home: home)
        if roots.contains(item.path) { return false }
        return roots.contains { item.path.hasPrefix($0 + "/") }
    }

    @discardableResult
    public static func moveToTrash(_ item: ClutterItem, home: URL) throws -> ReceiptItem {
        guard canTrash(item, home: home) else {
            throw TrashError.protectedPath(item.path)
        }
        let trashURL = try TrashMover.move(item.url)
        return .trashed(name: item.name, originalPath: item.path, trashURL: trashURL, bytes: item.size)
    }

    private static func allowedRoots(home: URL) -> [String] {
        [
            home.appendingPathComponent("Downloads").path,
            home.appendingPathComponent("Desktop").path,
            home.appendingPathComponent("Documents").path,
            home.appendingPathComponent("Pictures").path,
            home.appendingPathComponent("Library/Application Support/MobileSync/Backup").path
        ]
    }
}
