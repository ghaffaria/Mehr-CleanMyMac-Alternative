import Foundation

public enum ReceiptDisposition: String, Codable, Sendable {
    case movedToTrash
    case permanentlyRemoved
    case clearedInPlace
    case restored
    case missingFromTrash

    public var title: String {
        switch self {
        case .movedToTrash: return "Moved to Trash"
        case .permanentlyRemoved: return "Removed permanently"
        case .clearedInPlace: return "Cleared in place"
        case .restored: return "Put back"
        case .missingFromTrash: return "No longer in Trash"
        }
    }
}

public struct ReceiptItem: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var originalPath: String
    public var trashPath: String?
    public var bytes: Int64
    public var disposition: ReceiptDisposition

    public init(
        id: UUID = UUID(),
        name: String,
        originalPath: String,
        trashPath: String? = nil,
        bytes: Int64,
        disposition: ReceiptDisposition
    ) {
        self.id = id
        self.name = name
        self.originalPath = originalPath
        self.trashPath = trashPath
        self.bytes = bytes
        self.disposition = disposition
    }

    public var canPutBack: Bool {
        guard disposition == .movedToTrash, let trashPath else { return false }
        return FileManager.default.fileExists(atPath: trashPath)
    }

    public static func trashed(name: String, originalPath: String, trashURL: URL?, bytes: Int64) -> ReceiptItem {
        ReceiptItem(
            name: name,
            originalPath: originalPath,
            trashPath: trashURL?.path,
            bytes: bytes,
            disposition: .movedToTrash
        )
    }

    public static func permanent(name: String, originalPath: String, bytes: Int64) -> ReceiptItem {
        ReceiptItem(name: name, originalPath: originalPath, bytes: bytes, disposition: .permanentlyRemoved)
    }

    public static func cleared(name: String, originalPath: String, bytes: Int64) -> ReceiptItem {
        ReceiptItem(name: name, originalPath: originalPath, bytes: bytes, disposition: .clearedInPlace)
    }
}

public struct CleanupReceipt: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var date: Date
    public var module: ActivityModule
    public var title: String
    public var items: [ReceiptItem]

    public init(
        id: UUID = UUID(),
        date: Date = Date(),
        module: ActivityModule,
        title: String,
        items: [ReceiptItem]
    ) {
        self.id = id
        self.date = date
        self.module = module
        self.title = title
        self.items = items
    }

    public var trashedCount: Int {
        items.filter { $0.disposition == .movedToTrash }.count
    }

    public var permanentCount: Int {
        items.filter { $0.disposition == .permanentlyRemoved }.count
    }

    public var restoredCount: Int {
        items.filter { $0.disposition == .restored }.count
    }
}
