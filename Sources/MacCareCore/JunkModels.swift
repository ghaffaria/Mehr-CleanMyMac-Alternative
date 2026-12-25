import Foundation

public enum JunkGroup: String, CaseIterable, Identifiable, Sendable {
    case systemJunk
    case aiClutter
    case developer
    case storage

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .systemJunk: return "System Junk"
        case .aiClutter: return "AI Clutter"
        case .developer: return "Developer Caches"
        case .storage: return "Storage Review"
        }
    }

    public var summary: String {
        switch self {
        case .systemJunk: return "Caches and logs that take storage and slow the Mac down."
        case .aiClutter: return "Temporary files and downloaded models from AI apps."
        case .developer: return "Xcode, Homebrew, Node, and other developer tool caches."
        case .storage: return "Trash, mail attachments, and project build folders that need a manual review."
        }
    }
}

public enum JunkCategory: String, CaseIterable, Identifiable, Sendable {
    case userCache
    case userLogs
    case aiJunk
    case localModels
    case xcodeJunk
    case homebrewCache
    case nodeCache
    case devToolCaches
    case dockerCache
    case trashBins
    case mailAttachments
    case nodeModules
    case rustTargets

    public var id: String { rawValue }

    public var group: JunkGroup {
        switch self {
        case .userCache, .userLogs: return .systemJunk
        case .aiJunk, .localModels: return .aiClutter
        case .xcodeJunk, .homebrewCache, .nodeCache, .devToolCaches, .dockerCache: return .developer
        case .trashBins, .mailAttachments, .nodeModules, .rustTargets: return .storage
        }
    }

    public var title: String {
        switch self {
        case .userCache: return "User Cache Files"
        case .userLogs: return "User Log Files"
        case .aiJunk: return "AI Junk Files"
        case .localModels: return "Local Models"
        case .xcodeJunk: return "Xcode Junk"
        case .homebrewCache: return "Homebrew Cache"
        case .nodeCache: return "Node Cache"
        case .devToolCaches: return "Dev Tool Caches"
        case .dockerCache: return "Docker Cache"
        case .trashBins: return "Trash Bins"
        case .mailAttachments: return "Mail Attachments"
        case .nodeModules: return "node_modules"
        case .rustTargets: return "Rust Targets"
        }
    }

    public var summary: String {
        switch self {
        case .userCache:
            return "Cache files from apps. They can be rebuilt, but an app may open more slowly the next time."
        case .userLogs:
            return "Log files written by apps. Old logs are usually safe to remove."
        case .aiJunk:
            return "Caches, logs, and temporary files created by AI tools."
        case .localModels:
            return "Downloaded local models. Removing one means the related app must download it again."
        case .xcodeJunk:
            return "Derived data, archives, device support, and Xcode caches."
        case .homebrewCache:
            return "Homebrew download caches. Packages can be downloaded again."
        case .nodeCache:
            return "npm, Yarn, and pnpm download caches."
        case .devToolCaches:
            return "Package and build caches for tools such as pip, Cargo, Go, and Gradle."
        case .dockerCache:
            return "Docker images, containers, and build cache stored on this Mac."
        case .trashBins:
            return "Items already in Trash. Emptying Trash cannot be undone."
        case .mailAttachments:
            return "Downloaded Mail attachments. The original message stays in Mail."
        case .nodeModules:
            return "Project dependency folders. The project must install them again."
        case .rustTargets:
            return "Rust build folders. The project must compile again."
        }
    }

    public var requiresReview: Bool {
        switch self {
        case .localModels, .dockerCache, .trashBins, .mailAttachments, .nodeModules, .rustTargets:
            return true
        case .userCache, .userLogs, .aiJunk, .xcodeJunk, .homebrewCache, .nodeCache, .devToolCaches:
            return false
        }
    }
}

public struct JunkItem: Identifiable, Hashable, Sendable {
    public var id: String { path }
    public var name: String
    public var path: String
    public var size: Int64
    public var category: JunkCategory
    public var detail: String
    public var reviewRequired: Bool

    public init(
        name: String,
        path: String,
        size: Int64,
        category: JunkCategory,
        detail: String = "",
        reviewRequired: Bool? = nil
    ) {
        self.name = name
        self.path = path
        self.size = size
        self.category = category
        self.detail = detail
        self.reviewRequired = reviewRequired ?? category.requiresReview
    }

    public var url: URL { URL(fileURLWithPath: path) }
}

public struct JunkScanResult: Sendable {
    public var items: [JunkItem]
    public var skippedCount: Int

    public init(items: [JunkItem] = [], skippedCount: Int = 0) {
        self.items = items
        self.skippedCount = skippedCount
    }

    public var totalSize: Int64 {
        items.reduce(0) { $0 + $1.size }
    }

    public func items(in category: JunkCategory) -> [JunkItem] {
        items.filter { $0.category == category }.sorted { $0.size > $1.size }
    }

    public func size(in category: JunkCategory) -> Int64 {
        items(in: category).reduce(0) { $0 + $1.size }
    }

    public func size(in group: JunkGroup) -> Int64 {
        items.filter { $0.category.group == group }.reduce(0) { $0 + $1.size }
    }
}

public struct CleanupLogEntry: Identifiable, Sendable {
    public var id: String { path }
    public var name: String
    public var path: String
    public var size: Int64
    public var succeeded: Bool
    public var message: String

    public init(name: String, path: String, size: Int64, succeeded: Bool, message: String) {
        self.name = name
        self.path = path
        self.size = size
        self.succeeded = succeeded
        self.message = message
    }
}
