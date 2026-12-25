import Foundation

public struct ScanProgress: Sendable {
    public var filesVisited: Int
    public var bytesSeen: Int64
    public var currentPath: String
    public var skippedCount: Int

    public init(filesVisited: Int = 0, bytesSeen: Int64 = 0, currentPath: String = "", skippedCount: Int = 0) {
        self.filesVisited = filesVisited
        self.bytesSeen = bytesSeen
        self.currentPath = currentPath
        self.skippedCount = skippedCount
    }
}

public struct ScanOptions: Sendable {
    public var minimumIndividualFileSize: Int64
    public var skipDirectoryNames: Set<String>
    public var skipPathPrefixes: [String]
    public var ignoreList: [String]
    public var maxConcurrency: Int

    public init(
        minimumIndividualFileSize: Int64 = 512 * 1024,
        skipDirectoryNames: Set<String> = [".Spotlight-V100", ".fseventsd", ".DocumentRevisions-V100", ".TemporaryItems", ".Trashes"],
        skipPathPrefixes: [String] = ["/dev", "/System", "/Volumes/.timemachine", "/private/var/vm"],
        ignoreList: [String] = [],
        maxConcurrency: Int = max(4, ProcessInfo.processInfo.activeProcessorCount)
    ) {
        self.minimumIndividualFileSize = minimumIndividualFileSize
        self.skipDirectoryNames = skipDirectoryNames
        self.skipPathPrefixes = skipPathPrefixes
        self.ignoreList = ignoreList
        self.maxConcurrency = maxConcurrency
    }
}

public enum ScanError: Error, LocalizedError {
    case cancelled
    case noRoots

    public var errorDescription: String? {
        switch self {
        case .cancelled:
            return "Scan cancelled."
        case .noRoots:
            return "No folders were available to scan."
        }
    }
}

public actor DiskScanner {
    private let options: ScanOptions
    private var cancelFlag = ScanCancelFlag()

    public init(options: ScanOptions = ScanOptions()) {
        self.options = options
    }

    public func cancel() {
        cancelFlag.cancel()
    }

    public func scan(
        roots: [URL],
        displayName: String,
        displayPath: String,
        progress: (@Sendable (ScanProgress) -> Void)? = nil
    ) async throws -> DiskNode {
        cancelFlag = ScanCancelFlag()
        guard !roots.isEmpty else { throw ScanError.noRoots }

        let options = self.options
        let flag = cancelFlag
        return try await Task.detached(priority: .userInitiated) {
            try await DiskWalker(options: options, cancelFlag: flag, progress: progress)
                .scan(roots: roots, displayName: displayName, displayPath: displayPath)
        }.value
    }
}

private final class StorageLedger: @unchecked Sendable {
    private let lock = NSLock()
    private var seen = Set<String>()

    func uniqueSize(for url: URL, apparent: Int64) -> (size: Int64, shared: Bool) {
        let values = try? url.resourceValues(forKeys: [
            .fileContentIdentifierKey,
            .fileResourceIdentifierKey,
            .linkCountKey,
            .mayShareFileContentKey
        ])
        let identity: String
        if let content = values?.fileContentIdentifier {
            identity = "content:\(content)"
        } else if let resource = values?.fileResourceIdentifier {
            identity = "resource:\(String(describing: resource))"
        } else {
            identity = "path:\(url.path)"
        }
        let sharedHint = (values?.linkCount ?? 1) > 1 || values?.mayShareFileContent == true
        lock.lock()
        let alreadySeen = seen.contains(identity)
        if !alreadySeen {
            seen.insert(identity)
        }
        lock.unlock()
        if alreadySeen {
            return (0, true)
        }
        return (apparent, sharedHint)
    }
}

private struct DiskWalker: Sendable {
    let options: ScanOptions
    let cancelFlag: ScanCancelFlag
    let progressBox: ScanProgressBox
    let ledger: StorageLedger

    init(options: ScanOptions, cancelFlag: ScanCancelFlag, progress: (@Sendable (ScanProgress) -> Void)?) {
        self.options = options
        self.cancelFlag = cancelFlag
        self.progressBox = ScanProgressBox(progress: progress)
        self.ledger = StorageLedger()
    }

    func scan(roots: [URL], displayName: String, displayPath: String) async throws -> DiskNode {
        var children: [DiskNode] = []
        for root in roots {
            try checkCancelled()
            if shouldSkip(url: root) { continue }
            children.append(try await scanItem(url: root, depth: 0))
        }

        if children.count == 1, let only = children.first {
            return DiskNode(
                name: displayName,
                path: displayPath,
                size: only.size,
                apparentSize: only.apparentSize,
                isDirectory: true,
                isHidden: only.isHidden,
                isPackage: only.isPackage,
                fileCount: only.fileCount,
                skippedCount: only.skippedCount,
                children: only.children
            )
        }

        return DiskNode(
            name: displayName,
            path: displayPath,
            size: children.reduce(0) { $0 + $1.size },
            apparentSize: children.reduce(0) { $0 + $1.apparentSize },
            isDirectory: true,
            isHidden: false,
            fileCount: children.reduce(0) { $0 + $1.fileCount },
            skippedCount: children.reduce(0) { $0 + $1.skippedCount },
            children: children.sorted { $0.size > $1.size }
        )
    }

    private func scanItem(url: URL, depth: Int) async throws -> DiskNode {
        try checkCancelled()

        let values = try? url.resourceValues(forKeys: ScanSupport.resourceKeySet)
        let name = values?.name ?? url.lastPathComponent
        let isHidden = values?.isHidden ?? name.hasPrefix(".")
        let isSymlink = values?.isSymbolicLink ?? false
        let isDirectory = (values?.isDirectory ?? false) && !isSymlink
        let isPackage = values?.isPackage ?? false

        if isSymlink || !isDirectory {
            let apparent = Int64(values?.totalFileAllocatedSize ?? values?.fileSize ?? 0)
            let unique = ledger.uniqueSize(for: url, apparent: apparent)
            progressBox.add(files: 1, bytes: unique.size, path: url.path)
            return DiskNode(
                name: name,
                path: url.path,
                size: unique.size,
                apparentSize: apparent,
                isDirectory: false,
                isHidden: isHidden,
                isPackage: isPackage,
                fileCount: 1,
                sharedStorage: unique.shared
            )
        }

        if shouldSkip(url: url) {
            return DiskNode(
                name: name,
                path: url.path,
                size: 0,
                isDirectory: true,
                isHidden: isHidden,
                isPackage: isPackage
            )
        }

        let contents: [URL]
        do {
            contents = try FileManager.default.contentsOfDirectory(
                at: url,
                includingPropertiesForKeys: ScanSupport.resourceKeys,
                options: []
            )
        } catch {
            progressBox.add(files: 0, bytes: 0, skipped: 1, path: url.path)
            return DiskNode(
                name: name,
                path: url.path,
                size: 0,
                isDirectory: true,
                isHidden: isHidden,
                isPackage: isPackage,
                skippedCount: 1
            )
        }

        var fileNodes: [DiskNode] = []
        var directoryURLs: [URL] = []
        var smallFilesSize: Int64 = 0
        var smallFilesApparent: Int64 = 0
        var smallFilesCount = 0
        var smallHidden = false

        for child in contents {
            try checkCancelled()
            if shouldSkip(url: child) { continue }
            let childValues = try? child.resourceValues(forKeys: ScanSupport.resourceKeySet)
            let childIsSymlink = childValues?.isSymbolicLink ?? false
            let childIsDirectory = (childValues?.isDirectory ?? false) && !childIsSymlink
            if childIsDirectory {
                directoryURLs.append(child)
                continue
            }

            let childName = childValues?.name ?? child.lastPathComponent
            let childHidden = childValues?.isHidden ?? childName.hasPrefix(".")
            let apparent = Int64(childValues?.totalFileAllocatedSize ?? childValues?.fileSize ?? 0)
            let unique = ledger.uniqueSize(for: child, apparent: apparent)
            progressBox.add(files: 1, bytes: unique.size, path: child.path)
            let node = DiskNode(
                name: childName,
                path: child.path,
                size: unique.size,
                apparentSize: apparent,
                isDirectory: false,
                isHidden: childHidden,
                isPackage: childValues?.isPackage ?? false,
                fileCount: 1,
                sharedStorage: unique.shared
            )
            if node.apparentSize < options.minimumIndividualFileSize {
                smallFilesSize += node.size
                smallFilesApparent += node.apparentSize
                smallFilesCount += 1
                smallHidden = smallHidden || node.isHidden
            } else {
                fileNodes.append(node)
            }
        }

        let directoryNodes = try await scanDirectories(directoryURLs, depth: depth)
        var children = fileNodes + directoryNodes

        if smallFilesCount > 0 {
            children.append(
                DiskNode(
                    name: "Smaller Items (\(smallFilesCount))",
                    path: url.path + "/.maccare-smaller-items",
                    size: smallFilesSize,
                    apparentSize: smallFilesApparent,
                    isDirectory: false,
                    isHidden: smallHidden,
                    fileCount: smallFilesCount
                )
            )
        }

        children.sort { $0.size > $1.size }
        return DiskNode(
            name: name,
            path: url.path,
            size: children.reduce(0) { $0 + $1.size },
            apparentSize: children.reduce(0) { $0 + $1.apparentSize },
            isDirectory: true,
            isHidden: isHidden,
            isPackage: isPackage,
            fileCount: children.reduce(0) { $0 + $1.fileCount },
            skippedCount: children.reduce(0) { $0 + $1.skippedCount },
            children: children
        )
    }

    private func scanDirectories(_ urls: [URL], depth: Int) async throws -> [DiskNode] {
        guard !urls.isEmpty else { return [] }
        if urls.count == 1 || depth >= 4 {
            var nodes: [DiskNode] = []
            nodes.reserveCapacity(urls.count)
            for url in urls {
                nodes.append(try await scanItem(url: url, depth: depth + 1))
            }
            return nodes
        }

        return try await withThrowingTaskGroup(of: DiskNode.self) { group in
            var iterator = urls.makeIterator()
            var inFlight = 0
            var nodes: [DiskNode] = []
            nodes.reserveCapacity(urls.count)

            func enqueueNext() {
                guard inFlight < options.maxConcurrency, let url = iterator.next() else { return }
                inFlight += 1
                group.addTask {
                    try await self.scanItem(url: url, depth: depth + 1)
                }
            }

            for _ in 0..<min(options.maxConcurrency, urls.count) {
                enqueueNext()
            }

            while let node = try await group.next() {
                inFlight -= 1
                nodes.append(node)
                enqueueNext()
            }
            return nodes
        }
    }

    private func shouldSkip(url: URL) -> Bool {
        let path = url.path
        if options.skipDirectoryNames.contains(url.lastPathComponent) {
            return true
        }
        if ScanSupport.isIgnored(path, ignoreList: options.ignoreList) {
            return true
        }
        return options.skipPathPrefixes.contains { prefix in
            path == prefix || path.hasPrefix(prefix + "/")
        }
    }

    private func checkCancelled() throws {
        if cancelFlag.isCancelled || Task.isCancelled {
            throw ScanError.cancelled
        }
    }
}
