import Foundation

public enum ProtectionPrivacyService {
    public static func remove(items: [ProtectionItem], home: URL) -> (removed: [ProtectionItem], failed: [ProtectionItem], receipts: [ReceiptItem]) {
        let root = home.standardizedFileURL.path
        var removed: [ProtectionItem] = []
        var failed: [ProtectionItem] = []
        var receipts: [ReceiptItem] = []
        for item in items where item.removable {
            let path = URL(fileURLWithPath: item.path).standardizedFileURL.path
            guard path.hasPrefix(root + "/") else {
                failed.append(item)
                continue
            }
            do {
                if item.category == .privacy, path.hasSuffix(".db") || path.hasSuffix("History") || path.hasSuffix(".sqlite") {
                    try clearDatabase(at: path)
                    receipts.append(.cleared(name: item.name, originalPath: path, bytes: 0))
                } else {
                    let trashURL = try TrashMover.move(URL(fileURLWithPath: path))
                    receipts.append(.trashed(name: item.name, originalPath: path, trashURL: trashURL, bytes: 0))
                }
                removed.append(item)
            } catch {
                failed.append(item)
            }
        }
        return (removed, failed, receipts)
    }

    private static func clearDatabase(at path: String) throws {
        let statements: [String]
        if path.hasSuffix("History.db") {
            statements = ["DELETE FROM history_visits;", "DELETE FROM history_items;"]
        } else if path.hasSuffix("places.sqlite") {
            statements = ["DELETE FROM moz_historyvisits;", "DELETE FROM moz_places;"]
        } else if path.hasSuffix("History") {
            statements = ["DELETE FROM visits;", "DELETE FROM urls;"]
        } else {
            _ = try TrashMover.move(URL(fileURLWithPath: path))
            return
        }
        for sql in statements {
            _ = LocalCommand.run("/usr/bin/sqlite3", [path, sql])
        }
    }
}
