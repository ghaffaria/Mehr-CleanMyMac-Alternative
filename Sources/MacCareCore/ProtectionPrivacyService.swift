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
        let sql: String
        if path.hasSuffix("History.db") {
            sql = """
            BEGIN IMMEDIATE;
            DELETE FROM history_visits;
            DELETE FROM history_items;
            COMMIT;
            """
        } else if path.hasSuffix("places.sqlite") {
            sql = """
            BEGIN IMMEDIATE;
            DELETE FROM moz_historyvisits;
            DELETE FROM moz_places WHERE id NOT IN (SELECT fk FROM moz_bookmarks WHERE fk IS NOT NULL);
            COMMIT;
            """
        } else if path.hasSuffix("History") {
            sql = """
            BEGIN IMMEDIATE;
            DELETE FROM visits;
            DELETE FROM urls;
            COMMIT;
            """
        } else {
            _ = try TrashMover.move(URL(fileURLWithPath: path))
            return
        }
        let result = LocalCommand.runWithStatus("/usr/bin/sqlite3", ["-bail", "-cmd", ".timeout 0", path, sql], timeout: 30)
        guard result.status == 0 else {
            throw NSError(domain: "Mehr.Privacy", code: Int(result.status), userInfo: [
                NSLocalizedDescriptionKey: "Close the browser before clearing its history."
            ])
        }
    }
}
