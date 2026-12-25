import CoreGraphics
import CryptoKit
import Foundation
import ImageIO

public actor ClutterScanner {
    private var cancelFlag = ScanCancelFlag()

    public init() {}

    public func cancel() {
        cancelFlag.cancel()
    }

    public func scan(
        options: ClutterScanOptions,
        progress: (@Sendable (ScanProgress) -> Void)? = nil
    ) async throws -> ClutterScanResult {
        cancelFlag = ScanCancelFlag()
        let flag = cancelFlag
        return try await Task.detached(priority: .userInitiated) {
            try ClutterScanWorker(options: options, cancelFlag: flag, progress: progress).scan()
        }.value
    }
}

private struct ClutterFile {
    var url: URL
    var size: Int64
    var modified: Date?
    var linkCount: Int
    var resourceID: String
    var isCloud: Bool
}

private struct ClutterScanWorker {
    let options: ClutterScanOptions
    let cancelFlag: ScanCancelFlag
    let progressBox: ScanProgressBox

    private static let downloadExtensions: Set<String> = [
        "dmg", "pkg", "mpkg", "iso", "xip", "zip", "rar", "7z",
        "download", "crdownload", "part", "partial"
    ]
    private static let imageExtensions: Set<String> = [
        "jpg", "jpeg", "png", "heic", "heif", "gif", "tif", "tiff", "webp", "bmp"
    ]

    init(options: ClutterScanOptions, cancelFlag: ScanCancelFlag, progress: (@Sendable (ScanProgress) -> Void)?) {
        self.options = options
        self.cancelFlag = cancelFlag
        self.progressBox = ScanProgressBox(progress: progress, reportEvery: 40)
    }

    func scan() throws -> ClutterScanResult {
        var files: [ClutterFile] = []
        var skipped = 0

        for root in options.roots {
            try checkCancelled()
            files += collectFiles(in: root, skipped: &skipped)
        }

        var items: [ClutterItem] = []
        let cutoff = Date().addingTimeInterval(-options.oldFileAge)

        for file in files {
            if file.size >= options.largeFileMinimum {
                items.append(makeItem(file, kind: .large, detail: fileNotes(file)))
            }
            if file.size >= options.oldFileMinimum, let modified = file.modified, modified < cutoff {
                items.append(makeItem(file, kind: .old, detail: fileNotes(file)))
            }
        }

        items += duplicateItems(from: files)
        items += downloadItems(from: files)
        items += try similarImageItems(existing: files, skipped: &skipped)
        items += try backupItems()
        return ClutterScanResult(items: items, skippedCount: skipped)
    }

    private func collectFiles(in root: URL, skipped: inout Int) -> [ClutterFile] {
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        let keys = ScanSupport.resourceKeys + [
            .contentModificationDateKey,
            .contentAccessDateKey,
            .linkCountKey,
            .fileResourceIdentifierKey,
            .isUbiquitousItemKey
        ]
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else {
            skipped += 1
            return []
        }

        var files: [ClutterFile] = []
        for case let url as URL in enumerator {
            if cancelFlag.isCancelled { break }
            let values = try? url.resourceValues(forKeys: Set(keys))
            if values?.isSymbolicLink == true { continue }
            if values?.isDirectory == true { continue }
            guard values?.isRegularFile == true else { continue }
            let size = ScanSupport.allocatedSize(from: values)
            let dates = [values?.contentAccessDate, values?.contentModificationDate].compactMap { $0 }
            files.append(
                ClutterFile(
                    url: url,
                    size: size,
                    modified: dates.max(),
                    linkCount: values?.linkCount ?? 1,
                    resourceID: values?.fileResourceIdentifier.map { String(describing: $0) } ?? url.path,
                    isCloud: values?.isUbiquitousItem == true || url.lastPathComponent.hasSuffix(".icloud")
                )
            )
            progressBox.add(files: 1, bytes: size, path: url.path)
        }
        return files
    }

    private func duplicateItems(from files: [ClutterFile]) -> [ClutterItem] {
        let candidates = files.filter { $0.size >= options.duplicateMinimum }
        let bySize = Dictionary(grouping: candidates, by: \.size)
        var items: [ClutterItem] = []

        for (_, group) in bySize where group.count > 1 {
            var byHash: [String: [ClutterFile]] = [:]
            for file in group {
                if cancelFlag.isCancelled { break }
                guard let hash = sha256(of: file.url) else { continue }
                byHash[hash, default: []].append(file)
            }
            for (hash, matches) in byHash where matches.count > 1 {
                let keeper = recommendedKeep(matches)
                let uniqueResources = Set(matches.map(\.resourceID))
                for file in matches {
                    let hardLink = file.linkCount > 1 || uniqueResources.count < matches.count
                    var notes = [file.url.path == keeper.url.path ? "Keep this copy" : "Extra copy"]
                    if hardLink {
                        notes.append("Hard link · removing one name may not free space")
                    }
                    if file.isCloud {
                        notes.append("Cloud file")
                    }
                    items.append(
                        makeItem(
                            file,
                            kind: .duplicate,
                            groupID: hash,
                            detail: notes.joined(separator: " · "),
                            keepRecommended: file.url.path == keeper.url.path,
                            isHardLink: hardLink
                        )
                    )
                }
            }
        }
        return items
    }

    private func downloadItems(from files: [ClutterFile]) -> [ClutterItem] {
        let downloads = options.home.appendingPathComponent("Downloads").standardizedFileURL.path
        return files.compactMap { file in
            let path = file.url.standardizedFileURL.path
            guard path.hasPrefix(downloads + "/") else { return nil }
            let ext = file.url.pathExtension.lowercased()
            guard Self.downloadExtensions.contains(ext) else { return nil }
            return makeItem(
                file,
                kind: .downloads,
                detail: downloadDetail(ext)
            )
        }
    }

    private func similarImageItems(existing: [ClutterFile], skipped: inout Int) throws -> [ClutterItem] {
        var images = existing.filter { Self.imageExtensions.contains($0.url.pathExtension.lowercased()) && $0.size >= options.similarImageMinimum }
        for root in options.pictureRoots {
            try checkCancelled()
            let extra = collectFiles(in: root, skipped: &skipped).filter {
                Self.imageExtensions.contains($0.url.pathExtension.lowercased()) && $0.size >= options.similarImageMinimum
            }
            let known = Set(images.map(\.url.path))
            images += extra.filter { !known.contains($0.url.path) }
        }

        var hashes: [(file: ClutterFile, hash: UInt64)] = []
        for image in images {
            try checkCancelled()
            guard let hash = averageHash(of: image.url) else { continue }
            hashes.append((image, hash))
        }

        var parent = Array(hashes.indices)
        func find(_ index: Int) -> Int {
            var current = index
            while parent[current] != current {
                parent[current] = parent[parent[current]]
                current = parent[current]
            }
            return current
        }
        func union(_ a: Int, _ b: Int) {
            let left = find(a)
            let right = find(b)
            if left != right { parent[right] = left }
        }

        if hashes.count <= 2_500 {
            for i in hashes.indices {
                for j in hashes.indices where j > i {
                    if (hashes[i].hash ^ hashes[j].hash).nonzeroBitCount <= 10 {
                        union(i, j)
                    }
                }
            }
        } else {
            let buckets = Dictionary(grouping: hashes.indices, by: { hashes[$0].hash >> 52 })
            for (_, bucket) in buckets {
                for i in bucket.indices {
                    for j in bucket.indices where j > i {
                        let left = bucket[i]
                        let right = bucket[j]
                        if (hashes[left].hash ^ hashes[right].hash).nonzeroBitCount <= 10 {
                            union(left, right)
                        }
                    }
                }
            }
        }

        var groups: [Int: [Int]] = [:]
        for index in hashes.indices {
            groups[find(index), default: []].append(index)
        }

        var items: [ClutterItem] = []
        for (_, members) in groups where members.count > 1 {
            let files = members.map { hashes[$0].file }
            let keeper = files.max { lhs, rhs in
                if lhs.size != rhs.size { return lhs.size < rhs.size }
                return (lhs.modified ?? .distantPast) < (rhs.modified ?? .distantPast)
            } ?? files[0]
            let groupID = String(members.map { hashes[$0].hash }.min() ?? 0)
            for file in files {
                var notes = [file.url.path == keeper.url.path ? "Keep this image" : "Similar image"]
                if file.isCloud { notes.append("Cloud file") }
                items.append(
                    makeItem(
                        file,
                        kind: .similar,
                        groupID: groupID,
                        detail: notes.joined(separator: " · "),
                        keepRecommended: file.url.path == keeper.url.path
                    )
                )
            }
        }
        return items
    }

    private func backupItems() throws -> [ClutterItem] {
        let root = options.backupRoot
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        let children: [URL]
        do {
            children = try FileManager.default.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles]
            )
        } catch {
            return []
        }

        var items: [ClutterItem] = []
        for folder in children {
            try checkCancelled()
            let values = try? folder.resourceValues(forKeys: [.isDirectoryKey, .contentModificationDateKey])
            guard values?.isDirectory == true else { continue }
            let info = backupInfo(in: folder)
            let size = ScanSupport.directorySize(of: folder, cancelFlag: cancelFlag, progress: progressBox).size
            let name = info.deviceName.isEmpty ? folder.lastPathComponent : info.deviceName
            var notes = ["Local device backup"]
            if !info.product.isEmpty { notes.append(info.product) }
            if let date = info.date ?? values?.contentModificationDate {
                notes.append(date.formatted(date: .abbreviated, time: .omitted))
            }
            items.append(
                ClutterItem(
                    name: name,
                    path: folder.path,
                    size: size,
                    modified: info.date ?? values?.contentModificationDate,
                    kind: .backups,
                    detail: notes.joined(separator: " · ")
                )
            )
        }
        return items
    }

    private func backupInfo(in folder: URL) -> (deviceName: String, product: String, date: Date?) {
        let plistURL = folder.appendingPathComponent("Info.plist")
        guard let data = try? Data(contentsOf: plistURL),
              let object = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dict = object as? [String: Any] else {
            return ("", "", nil)
        }
        let device = dict["Device Name"] as? String ?? ""
        let product = [dict["Product Type"] as? String, dict["Product Version"] as? String]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        let date = dict["Last Backup Date"] as? Date
        return (device, product, date)
    }

    private func recommendedKeep(_ files: [ClutterFile]) -> ClutterFile {
        files.sorted { lhs, rhs in
            if lhs.isCloud != rhs.isCloud { return !lhs.isCloud && rhs.isCloud }
            let leftRank = keepRank(lhs.url.path)
            let rightRank = keepRank(rhs.url.path)
            if leftRank != rightRank { return leftRank < rightRank }
            let leftDate = lhs.modified ?? .distantPast
            let rightDate = rhs.modified ?? .distantPast
            if leftDate != rightDate { return leftDate > rightDate }
            return lhs.url.path.count < rhs.url.path.count
        }.first ?? files[0]
    }

    private func keepRank(_ path: String) -> Int {
        if path.contains("/Documents/") { return 0 }
        if path.contains("/Desktop/") { return 1 }
        if path.contains("/Pictures/") { return 2 }
        if path.contains("/Downloads/") { return 3 }
        return 4
    }

    private func fileNotes(_ file: ClutterFile) -> String {
        var notes: [String] = []
        if file.isCloud { notes.append("Cloud file") }
        if file.linkCount > 1 { notes.append("Hard link") }
        return notes.joined(separator: " · ")
    }

    private func downloadDetail(_ ext: String) -> String {
        switch ext {
        case "dmg", "pkg", "mpkg", "iso", "xip":
            return "Installer left in Downloads"
        case "download", "crdownload", "part", "partial":
            return "Incomplete download"
        default:
            return "Archive left in Downloads"
        }
    }

    private func averageHash(of url: URL) -> UInt64? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 32,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let width = 8
        let height = 8
        var pixels = [UInt8](repeating: 0, count: width * height)
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        context.interpolationQuality = .low
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let average = pixels.reduce(0) { $0 + Int($1) } / max(pixels.count, 1)
        var hash: UInt64 = 0
        for (index, pixel) in pixels.enumerated() where Int(pixel) >= average {
            hash |= (1 << index)
        }
        return hash
    }

    private func sha256(of url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let data = handle.readData(ofLength: 1024 * 1024)
            if data.isEmpty { break }
            hasher.update(data: data)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private func makeItem(
        _ file: ClutterFile,
        kind: ClutterKind,
        groupID: String = "",
        detail: String = "",
        keepRecommended: Bool = false,
        isHardLink: Bool = false
    ) -> ClutterItem {
        ClutterItem(
            name: file.url.lastPathComponent,
            path: file.url.path,
            size: file.size,
            modified: file.modified,
            kind: kind,
            groupID: groupID,
            detail: detail,
            keepRecommended: keepRecommended,
            isHardLink: isHardLink,
            isCloud: file.isCloud
        )
    }

    private func checkCancelled() throws {
        if cancelFlag.isCancelled || Task.isCancelled {
            throw ScanError.cancelled
        }
    }
}
