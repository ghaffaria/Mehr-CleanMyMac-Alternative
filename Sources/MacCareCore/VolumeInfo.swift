import Foundation

public struct VolumeInfo: Identifiable, Hashable, Sendable {
    public var id: String { path }
    public var name: String
    public var path: String
    public var totalBytes: Int64
    public var availableBytes: Int64
    public var isInternal: Bool
    public var scanRoots: [String]

    public init(
        name: String,
        path: String,
        totalBytes: Int64,
        availableBytes: Int64,
        isInternal: Bool,
        scanRoots: [String]
    ) {
        self.name = name
        self.path = path
        self.totalBytes = totalBytes
        self.availableBytes = availableBytes
        self.isInternal = isInternal
        self.scanRoots = scanRoots
    }

    public var usedBytes: Int64 {
        max(0, totalBytes - availableBytes)
    }
}

public enum VolumeService {
    public static func mountedVolumes() -> [VolumeInfo] {
        let keys: [URLResourceKey] = [
            .volumeNameKey,
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityKey,
            .volumeIsInternalKey,
            .volumeIsBrowsableKey
        ]

        let urls = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: keys,
            options: [.skipHiddenVolumes]
        ) ?? []

        var volumes: [VolumeInfo] = []
        var seen = Set<String>()

        for url in urls {
            let values = try? url.resourceValues(forKeys: Set(keys))
            if values?.volumeIsBrowsable == false {
                continue
            }

            let path = url.path
            let isBoot = path == "/"
            let displayName: String
            let scanRoots: [String]
            let total: Int64
            let available: Int64

            if isBoot {
                displayName = bootVolumeName()
                scanRoots = bootScanRoots()
                let dataValues = try? URL(fileURLWithPath: "/System/Volumes/Data")
                    .resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey])
                total = Int64(dataValues?.volumeTotalCapacity ?? values?.volumeTotalCapacity ?? 0)
                available = Int64(dataValues?.volumeAvailableCapacity ?? values?.volumeAvailableCapacity ?? 0)
            } else {
                displayName = values?.volumeName ?? url.lastPathComponent
                scanRoots = [path]
                total = Int64(values?.volumeTotalCapacity ?? 0)
                available = Int64(values?.volumeAvailableCapacity ?? 0)
            }

            if seen.contains(displayName + path) {
                continue
            }
            seen.insert(displayName + path)

            volumes.append(
                VolumeInfo(
                    name: displayName,
                    path: path,
                    totalBytes: total,
                    availableBytes: available,
                    isInternal: values?.volumeIsInternal ?? isBoot,
                    scanRoots: scanRoots
                )
            )
        }

        return volumes.sorted { lhs, rhs in
            if lhs.isInternal != rhs.isInternal {
                return lhs.isInternal && !rhs.isInternal
            }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    public static func bootScanRoots() -> [String] {
        let candidates = [
            "/Users",
            "/Applications",
            "/Library",
            "/opt",
            "/usr/local",
            "/private/var",
            "/private/etc"
        ]
        return candidates.filter { FileManager.default.fileExists(atPath: $0) }
    }

    private static func bootVolumeName() -> String {
        let dataURL = URL(fileURLWithPath: "/System/Volumes/Data")
        if let name = try? dataURL.resourceValues(forKeys: [.volumeNameKey]).volumeName, !name.isEmpty {
            if name == "Data" {
                return "Macintosh HD"
            }
            return name
        }
        return "Macintosh HD"
    }
}
