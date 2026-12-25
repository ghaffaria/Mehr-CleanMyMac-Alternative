import Foundation

public final class ReceiptStore: @unchecked Sendable {
    public static let shared = ReceiptStore()

    private let lock = NSLock()
    public var home: URL

    public init(home: URL = URL(fileURLWithPath: NSHomeDirectory())) {
        self.home = home
    }

    public func load() -> [CleanupReceipt] {
        lock.lock()
        defer { lock.unlock() }
        return loadUnlocked()
    }

    public func record(_ receipt: CleanupReceipt) {
        guard !receipt.items.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        var receipts = loadUnlocked()
        receipts.insert(receipt, at: 0)
        if receipts.count > 200 {
            receipts = Array(receipts.prefix(200))
        }
        saveUnlocked(receipts)
    }

    public func markMissingTrashItems() {
        lock.lock()
        defer { lock.unlock() }
        var receipts = loadUnlocked()
        var changed = false
        for receiptIndex in receipts.indices {
            for itemIndex in receipts[receiptIndex].items.indices {
                let item = receipts[receiptIndex].items[itemIndex]
                guard item.disposition == .movedToTrash else { continue }
                let missing = item.trashPath.map { !FileManager.default.fileExists(atPath: $0) } ?? true
                if missing {
                    receipts[receiptIndex].items[itemIndex].disposition = .missingFromTrash
                    changed = true
                }
            }
        }
        if changed {
            saveUnlocked(receipts)
        }
    }

    public func markRestored(receiptID: UUID, itemID: UUID) {
        lock.lock()
        defer { lock.unlock() }
        var receipts = loadUnlocked()
        guard let receiptIndex = receipts.firstIndex(where: { $0.id == receiptID }),
              let itemIndex = receipts[receiptIndex].items.firstIndex(where: { $0.id == itemID }) else {
            return
        }
        receipts[receiptIndex].items[itemIndex].disposition = .restored
        saveUnlocked(receipts)
    }

    private func loadUnlocked() -> [CleanupReceipt] {
        guard let data = try? Data(contentsOf: fileURL),
              let receipts = try? JSONDecoder().decode([CleanupReceipt].self, from: data) else {
            return []
        }
        return receipts.sorted { $0.date > $1.date }
    }

    private func saveUnlocked(_ receipts: [CleanupReceipt]) {
        let folder = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(receipts) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    private var fileURL: URL {
        home.appendingPathComponent("Library/Application Support/Mehr/receipts.json")
    }
}

public enum TrashMover {
    public static func move(_ url: URL) throws -> URL? {
        var resulting: NSURL?
        try FileManager.default.trashItem(at: url, resultingItemURL: &resulting)
        return resulting as URL?
    }
}

public enum PutBackError: Error, LocalizedError {
    case notRestorable
    case missingFromTrash
    case originalOccupied
    case unsafeTrashPath

    public var errorDescription: String? {
        switch self {
        case .notRestorable:
            return "This item was not moved to Trash, so Mehr cannot put it back."
        case .missingFromTrash:
            return "The item is no longer in Trash."
        case .originalOccupied:
            return "The original location already has a file. Mehr will not overwrite it."
        case .unsafeTrashPath:
            return "Mehr only puts back items that are still inside Trash."
        }
    }
}

public enum PutBackService {
    public static func restore(_ item: ReceiptItem) throws {
        guard item.canPutBack, let trashPath = item.trashPath else {
            throw PutBackError.notRestorable
        }
        let trashURL = URL(fileURLWithPath: trashPath).standardizedFileURL
        guard isTrashPath(trashURL.path) else {
            throw PutBackError.unsafeTrashPath
        }
        guard FileManager.default.fileExists(atPath: trashURL.path) else {
            throw PutBackError.missingFromTrash
        }
        let original = URL(fileURLWithPath: item.originalPath).standardizedFileURL
        guard !FileManager.default.fileExists(atPath: original.path) else {
            throw PutBackError.originalOccupied
        }
        let parent = original.deletingLastPathComponent()
        if !FileManager.default.fileExists(atPath: parent.path) {
            try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        }
        try FileManager.default.moveItem(at: trashURL, to: original)
    }

    public static func isTrashPath(_ path: String) -> Bool {
        path.contains("/.Trash/") || path.contains("/.Trashes/")
    }
}
