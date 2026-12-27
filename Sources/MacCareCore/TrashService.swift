import Foundation

public enum TrashError: Error, LocalizedError {
    case protectedPath(String)
    case syntheticItem

    public var errorDescription: String? {
        switch self {
        case .protectedPath(let path):
            return "Mehr will not move this protected path to Trash: \(path)"
        case .syntheticItem:
            return "This grouped item cannot be moved to Trash. Open the folder and choose specific files."
        }
    }
}

public enum TrashService {
    private static let protectedPaths: Set<String> = [
        "/",
        "/Users",
        "/Applications",
        "/Library",
        "/System",
        "/private",
        "/opt",
        "/usr",
        "/Volumes",
        NSHomeDirectory()
    ]

    public static func canTrash(_ node: DiskNode) -> Bool {
        if DiskDisplay.isSynthetic(node) {
            return false
        }
        let path = PathSafety.resolvedPath(node.path)
        if protectedPaths.contains(path) || protectedPaths.contains(node.path) {
            return false
        }
        if path == "/System" || path.hasPrefix("/System/") {
            return false
        }
        return true
    }

    @discardableResult
    public static func moveToTrash(_ node: DiskNode) throws -> ReceiptItem {
        if DiskDisplay.isSynthetic(node) {
            throw TrashError.syntheticItem
        }
        if !canTrash(node) {
            throw TrashError.protectedPath(node.path)
        }
        let trashURL = try TrashMover.move(node.url)
        return .trashed(name: node.name, originalPath: node.path, trashURL: trashURL, bytes: node.size)
    }
}
