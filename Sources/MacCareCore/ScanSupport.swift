import Foundation

public final class ScanCancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    public init() {}

    public func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }

    public var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }
}

public final class ScanProgressBox: @unchecked Sendable {
    private let lock = NSLock()
    private var filesVisited = 0
    private var bytesSeen: Int64 = 0
    private var skippedCount = 0
    private let progress: (@Sendable (ScanProgress) -> Void)?
    private let reportEvery: Int

    public init(progress: (@Sendable (ScanProgress) -> Void)?, reportEvery: Int = 250) {
        self.progress = progress
        self.reportEvery = reportEvery
    }

    public func add(files: Int, bytes: Int64, skipped: Int = 0, path: String) {
        lock.lock()
        filesVisited += files
        bytesSeen += bytes
        skippedCount += skipped
        let snapshot = ScanProgress(
            filesVisited: filesVisited,
            bytesSeen: bytesSeen,
            currentPath: path,
            skippedCount: skippedCount
        )
        let shouldReport = snapshot.filesVisited == files || snapshot.filesVisited % reportEvery == 0 || skipped > 0
        lock.unlock()
        if shouldReport {
            progress?(snapshot)
        }
    }

    public var skipped: Int {
        lock.lock()
        defer { lock.unlock() }
        return skippedCount
    }
}

public enum ScanSupport {
    public static let resourceKeys: [URLResourceKey] = [
        .isDirectoryKey,
        .isSymbolicLinkKey,
        .isPackageKey,
        .isHiddenKey,
        .isRegularFileKey,
        .fileSizeKey,
        .totalFileAllocatedSizeKey,
        .nameKey
    ]

    public static let resourceKeySet = Set(resourceKeys)

    public static func allocatedSize(from values: URLResourceValues?) -> Int64 {
        if values?.isSymbolicLink == true { return 0 }
        guard values?.isRegularFile == true else { return 0 }
        return Int64(values?.totalFileAllocatedSize ?? values?.fileSize ?? 0)
    }

    public static func allocatedSize(of url: URL) -> Int64 {
        allocatedSize(from: try? url.resourceValues(forKeys: resourceKeySet))
    }

    public static func directorySize(
        of url: URL,
        cancelFlag: ScanCancelFlag? = nil,
        progress: ScanProgressBox? = nil
    ) -> (size: Int64, files: Int, skipped: Int) {
        let values = try? url.resourceValues(forKeys: resourceKeySet)
        if values?.isSymbolicLink == true {
            return (0, 0, 0)
        }
        if values?.isDirectory != true {
            let size = Int64(values?.totalFileAllocatedSize ?? values?.fileSize ?? 0)
            progress?.add(files: 1, bytes: size, path: url.path)
            return (size, 1, 0)
        }

        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: resourceKeys,
            options: []
        ) else {
            progress?.add(files: 0, bytes: 0, skipped: 1, path: url.path)
            return (0, 0, 1)
        }

        var total: Int64 = 0
        var files = 0
        for case let file as URL in enumerator {
            if cancelFlag?.isCancelled == true { break }
            let fileValues = try? file.resourceValues(forKeys: resourceKeySet)
            if fileValues?.isSymbolicLink == true { continue }
            guard fileValues?.isRegularFile == true else { continue }
            let size = allocatedSize(from: fileValues)
            total += size
            files += 1
            progress?.add(files: 1, bytes: size, path: file.path)
        }
        return (total, files, 0)
    }

    public static func isIgnored(_ path: String, ignoreList: [String]) -> Bool {
        ignoreList.contains { ignored in
            let trimmed = ignored.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return false }
            return path == trimmed || path.hasPrefix(trimmed.hasSuffix("/") ? trimmed : trimmed + "/")
        }
    }
}
