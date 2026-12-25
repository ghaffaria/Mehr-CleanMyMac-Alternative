import Foundation

public struct DiskNode: Identifiable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    public var path: String
    public var size: Int64
    public var apparentSize: Int64
    public var isDirectory: Bool
    public var isHidden: Bool
    public var isPackage: Bool
    public var fileCount: Int
    public var skippedCount: Int
    public var children: [DiskNode]
    public var sharedStorage: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        path: String,
        size: Int64,
        apparentSize: Int64? = nil,
        isDirectory: Bool,
        isHidden: Bool,
        isPackage: Bool = false,
        fileCount: Int = 0,
        skippedCount: Int = 0,
        children: [DiskNode] = [],
        sharedStorage: Bool = false
    ) {
        self.id = id
        self.name = name
        self.path = path
        self.size = size
        self.apparentSize = apparentSize ?? size
        self.isDirectory = isDirectory
        self.isHidden = isHidden
        self.isPackage = isPackage
        self.fileCount = fileCount
        self.skippedCount = skippedCount
        self.children = children
        self.sharedStorage = sharedStorage
    }

    public var url: URL {
        URL(fileURLWithPath: path)
    }

    public func node(at path: String) -> DiskNode? {
        if self.path == path {
            return self
        }
        for child in children where child.path == path || path.hasPrefix(child.path.hasSuffix("/") ? child.path : child.path + "/") {
            if let match = child.node(at: path) {
                return match
            }
        }
        return nil
    }

    public func replacing(path: String, with replacement: DiskNode) -> DiskNode {
        if self.path == path {
            return replacement
        }
        var copy = self
        copy.children = children.map { $0.replacing(path: path, with: replacement) }
        copy.size = copy.children.reduce(0) { $0 + $1.size }
        copy.apparentSize = copy.children.reduce(0) { $0 + $1.apparentSize }
        copy.fileCount = copy.children.reduce(0) { $0 + $1.fileCount }
        copy.skippedCount = copy.children.reduce(0) { $0 + $1.skippedCount }
        return copy
    }

    public func removing(paths: Set<String>) -> DiskNode {
        var copy = self
        copy.children = children.compactMap { child in
            if paths.contains(child.path) {
                return nil
            }
            return child.removing(paths: paths)
        }
        if isDirectory {
            copy.size = copy.children.reduce(0) { $0 + $1.size }
            copy.apparentSize = copy.children.reduce(0) { $0 + $1.apparentSize }
            copy.fileCount = copy.children.reduce(0) { $0 + $1.fileCount }
            copy.skippedCount = copy.children.reduce(0) { $0 + $1.skippedCount }
        }
        return copy
    }

    public func flattened() -> [DiskNode] {
        [self] + children.flatMap { $0.flattened() }
    }

    public var sortedChildren: [DiskNode] {
        children.sorted { lhs, rhs in
            if lhs.size == rhs.size {
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
            return lhs.size > rhs.size
        }
    }
}

public enum DiskDisplay {
    public static let otherItemsSuffix = "/.apollo-other-items"
    public static let visibleLimit = 8

    public static func groupedChildren(of node: DiskNode, showingOtherItems: Bool) -> [DiskNode] {
        let children = node.sortedChildren
        if showingOtherItems {
            return Array(children.dropFirst(visibleLimit))
        }
        if children.count <= visibleLimit + 1 {
            return children
        }
        let visible = Array(children.prefix(visibleLimit))
        let rest = Array(children.dropFirst(visibleLimit))
        let other = DiskNode(
            name: "Other items",
            path: node.path + otherItemsSuffix,
            size: rest.reduce(0) { $0 + $1.size },
            apparentSize: rest.reduce(0) { $0 + $1.apparentSize },
            isDirectory: true,
            isHidden: false,
            fileCount: rest.reduce(0) { $0 + $1.fileCount },
            children: rest
        )
        return visible + [other]
    }

    public static func isSynthetic(_ node: DiskNode) -> Bool {
        node.path.hasSuffix(otherItemsSuffix) || node.path.hasSuffix("/.maccare-smaller-items")
    }
}

public enum DiskInsights {
    public static func hiddenItems(in root: DiskNode, limit: Int = 200) -> [DiskNode] {
        root.flattened()
            .filter { $0.path != root.path && ($0.isHidden || $0.name.hasPrefix(".")) }
            .sorted { $0.size > $1.size }
            .prefix(limit)
            .map { $0 }
    }

    public static func largeFolders(in root: DiskNode, limit: Int = 50) -> [DiskNode] {
        root.flattened()
            .filter { $0.isDirectory && $0.path != root.path }
            .sorted { $0.size > $1.size }
            .prefix(limit)
            .map { $0 }
    }
}
