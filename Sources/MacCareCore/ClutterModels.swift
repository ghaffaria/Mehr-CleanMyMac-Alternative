import Foundation

public enum ClutterKind: String, Sendable {
    case large
    case old
    case duplicate
    case downloads
    case similar
    case backups
}

public struct ClutterItem: Identifiable, Hashable, Sendable {
    public var id: String { "\(kind.rawValue):\(path)" }
    public var name: String
    public var path: String
    public var size: Int64
    public var modified: Date?
    public var kind: ClutterKind
    public var groupID: String
    public var detail: String
    public var keepRecommended: Bool
    public var isHardLink: Bool
    public var isCloud: Bool

    public init(
        name: String,
        path: String,
        size: Int64,
        modified: Date?,
        kind: ClutterKind,
        groupID: String = "",
        detail: String = "",
        keepRecommended: Bool = false,
        isHardLink: Bool = false,
        isCloud: Bool = false
    ) {
        self.name = name
        self.path = path
        self.size = size
        self.modified = modified
        self.kind = kind
        self.groupID = groupID
        self.detail = detail
        self.keepRecommended = keepRecommended
        self.isHardLink = isHardLink
        self.isCloud = isCloud
    }

    public var url: URL { URL(fileURLWithPath: path) }

    public var requiresReview: Bool {
        switch kind {
        case .similar, .backups, .downloads:
            return true
        case .large, .old, .duplicate:
            return isCloud || isHardLink
        }
    }
}

public struct ClutterScanResult: Sendable {
    public var items: [ClutterItem]
    public var skippedCount: Int

    public init(items: [ClutterItem] = [], skippedCount: Int = 0) {
        self.items = items
        self.skippedCount = skippedCount
    }

    public func items(of kind: ClutterKind) -> [ClutterItem] {
        items.filter { $0.kind == kind }.sorted { $0.size > $1.size }
    }

    public func size(of kind: ClutterKind) -> Int64 {
        items(of: kind).reduce(0) { $0 + $1.size }
    }
}

public struct ClutterScanOptions: Sendable {
    public var home: URL
    public var roots: [URL]
    public var pictureRoots: [URL]
    public var backupRoot: URL
    public var largeFileMinimum: Int64
    public var oldFileMinimum: Int64
    public var oldFileAge: TimeInterval
    public var duplicateMinimum: Int64
    public var similarImageMinimum: Int64

    public init(
        home: URL,
        roots: [URL]? = nil,
        pictureRoots: [URL]? = nil,
        backupRoot: URL? = nil,
        largeFileMinimum: Int64 = 50 * 1024 * 1024,
        oldFileMinimum: Int64 = 1 * 1024 * 1024,
        oldFileAge: TimeInterval = 60 * 60 * 24 * 180,
        duplicateMinimum: Int64 = 1 * 1024 * 1024,
        similarImageMinimum: Int64 = 20 * 1024
    ) {
        self.home = home
        self.roots = roots ?? [
            home.appendingPathComponent("Downloads"),
            home.appendingPathComponent("Desktop"),
            home.appendingPathComponent("Documents")
        ]
        self.pictureRoots = pictureRoots ?? [
            home.appendingPathComponent("Pictures")
        ]
        self.backupRoot = backupRoot ?? home.appendingPathComponent("Library/Application Support/MobileSync/Backup")
        self.largeFileMinimum = largeFileMinimum
        self.oldFileMinimum = oldFileMinimum
        self.oldFileAge = oldFileAge
        self.duplicateMinimum = duplicateMinimum
        self.similarImageMinimum = similarImageMinimum
    }
}
