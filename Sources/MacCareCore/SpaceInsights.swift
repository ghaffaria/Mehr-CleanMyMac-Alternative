import Foundation

public struct VolumeAccounting: Sendable, Equatable {
    public var totalBytes: Int64
    public var availableBytes: Int64
    public var importantAvailableBytes: Int64
    public var purgeableBytes: Int64

    public init(
        totalBytes: Int64,
        availableBytes: Int64,
        importantAvailableBytes: Int64,
        purgeableBytes: Int64
    ) {
        self.totalBytes = totalBytes
        self.availableBytes = availableBytes
        self.importantAvailableBytes = importantAvailableBytes
        self.purgeableBytes = purgeableBytes
    }

    public var usedBytes: Int64 {
        max(0, totalBytes - availableBytes)
    }
}

public struct LocalSnapshot: Identifiable, Hashable, Sendable {
    public var id: String { name }
    public var name: String
    public var dateToken: String

    public init(name: String, dateToken: String) {
        self.name = name
        self.dateToken = dateToken
    }
}

public enum AppleSpaceKind: String, Sendable, CaseIterable, Identifiable {
    case intelligence
    case screenSavers
    case garageBand
    case appleLoops

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .intelligence: return "Apple Intelligence"
        case .screenSavers: return "Screen Savers"
        case .garageBand: return "GarageBand"
        case .appleLoops: return "Apple Loops"
        }
    }
}

public struct AppleSpaceItem: Identifiable, Hashable, Sendable {
    public var id: String { path }
    public var name: String
    public var path: String
    public var size: Int64
    public var kind: AppleSpaceKind

    public init(name: String, path: String, size: Int64, kind: AppleSpaceKind) {
        self.name = name
        self.path = path
        self.size = size
        self.kind = kind
    }
}

public struct SpaceLensInsights: Sendable {
    public var accounting: VolumeAccounting
    public var snapshots: [LocalSnapshot]
    public var appleSpace: [AppleSpaceItem]
    public var apparentScanBytes: Int64
    public var uniqueScanBytes: Int64

    public init(
        accounting: VolumeAccounting,
        snapshots: [LocalSnapshot] = [],
        appleSpace: [AppleSpaceItem] = [],
        apparentScanBytes: Int64 = 0,
        uniqueScanBytes: Int64 = 0
    ) {
        self.accounting = accounting
        self.snapshots = snapshots
        self.appleSpace = appleSpace
        self.apparentScanBytes = apparentScanBytes
        self.uniqueScanBytes = uniqueScanBytes
    }

    public var sharedBytes: Int64 {
        max(0, apparentScanBytes - uniqueScanBytes)
    }
}

public enum SpaceInsightsService {
    public static func volumeAccounting(for path: String) -> VolumeAccounting {
        let url = URL(fileURLWithPath: path)
        let values = try? url.resourceValues(forKeys: [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey
        ])
        let total = Int64(values?.volumeTotalCapacity ?? 0)
        let available = Int64(values?.volumeAvailableCapacity ?? 0)
        let important = values?.volumeAvailableCapacityForImportantUsage ?? available
        let purgeable = max(0, important - available)
        return VolumeAccounting(
            totalBytes: total,
            availableBytes: available,
            importantAvailableBytes: important,
            purgeableBytes: purgeable
        )
    }

    public static func listLocalSnapshots(home: URL, systemHome: Bool) -> [LocalSnapshot] {
        if !systemHome {
            let fixture = home.appendingPathComponent("Library/Application Support/Mehr/snapshots.txt")
            guard let text = try? String(contentsOf: fixture, encoding: .utf8) else { return [] }
            return parseSnapshots(text)
        }
        return parseSnapshots(run("/usr/bin/tmutil", ["listlocalsnapshots", "/"]))
    }

    public static func parseSnapshots(_ text: String) -> [LocalSnapshot] {
        text.split(whereSeparator: \.isNewline).compactMap { line in
            let name = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard name.hasPrefix("com.apple.TimeMachine."), name.hasSuffix(".local") else { return nil }
            let token = name
                .replacingOccurrences(of: "com.apple.TimeMachine.", with: "")
                .replacingOccurrences(of: ".local", with: "")
            guard token.range(of: #"^\d{4}-\d{2}-\d{2}-\d{6}$"#, options: .regularExpression) != nil else {
                return nil
            }
            return LocalSnapshot(name: name, dateToken: token)
        }
    }

    public static func deleteLocalSnapshot(_ snapshot: LocalSnapshot, home: URL, systemHome: Bool) throws {
        guard parseSnapshots(snapshot.name).count == 1 else {
            throw SnapshotError.protectedSnapshot(snapshot.name)
        }
        if !systemHome {
            throw SnapshotError.fixtureDeleteBlocked
        }
        let output = run("/usr/bin/tmutil", ["deletelocalsnapshots", snapshot.dateToken])
        if output.localizedCaseInsensitiveContains("error") || output.localizedCaseInsensitiveContains("fail") {
            throw SnapshotError.deleteFailed(output.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    public static func appleSpace(home: URL, systemHome: Bool) -> [AppleSpaceItem] {
        var items: [AppleSpaceItem] = []
        for entry in appleRoots(home: home, systemHome: systemHome) {
            guard FileManager.default.fileExists(atPath: entry.url.path) else { continue }
            let size = ScanSupport.directorySize(of: entry.url).size
            items.append(
                AppleSpaceItem(
                    name: entry.name,
                    path: entry.url.path,
                    size: size,
                    kind: entry.kind
                )
            )
        }
        return items.sorted { $0.size > $1.size }
    }

    private static func appleRoots(home: URL, systemHome: Bool) -> [(name: String, url: URL, kind: AppleSpaceKind)] {
        var roots: [(String, URL, AppleSpaceKind)] = [
            ("Screen Savers", home.appendingPathComponent("Library/Screen Savers"), .screenSavers),
            ("GarageBand", home.appendingPathComponent("Library/Application Support/GarageBand"), .garageBand),
            ("Apple Loops", home.appendingPathComponent("Library/Audio/Apple Loops"), .appleLoops),
            ("Apple Intelligence", home.appendingPathComponent("Library/Intelligence"), .intelligence),
            ("Apple Intelligence Platform", home.appendingPathComponent("Library/AppleIntelligencePlatform"), .intelligence),
            ("Intelligence Platform", home.appendingPathComponent("Library/IntelligencePlatform"), .intelligence)
        ]
        if systemHome {
            roots += [
                ("System Screen Savers", URL(fileURLWithPath: "/Library/Screen Savers"), .screenSavers),
                ("macOS Screen Savers", URL(fileURLWithPath: "/System/Library/Screen Savers"), .screenSavers),
                ("GarageBand Library", URL(fileURLWithPath: "/Library/Application Support/GarageBand"), .garageBand),
                ("Apple Loops Library", URL(fileURLWithPath: "/Library/Audio/Apple Loops"), .appleLoops),
                ("Generative Models", URL(fileURLWithPath: "/System/Library/AssetsV2/com_apple_MobileAsset_UAF_FM_GenerativeModels"), .intelligence),
                ("Visual Models", URL(fileURLWithPath: "/System/Library/AssetsV2/com_apple_MobileAsset_UAF_FM_Visual"), .intelligence),
                ("Model Overrides", URL(fileURLWithPath: "/System/Library/AssetsV2/com_apple_MobileAsset_UAF_FM_Overrides"), .intelligence)
            ]
        }
        return roots
    }

    private static func run(_ launchPath: String, _ arguments: [String]) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launchPath)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return error.localizedDescription
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8) ?? ""
    }
}

public enum SnapshotError: Error, LocalizedError {
    case protectedSnapshot(String)
    case fixtureDeleteBlocked
    case deleteFailed(String)

    public var errorDescription: String? {
        switch self {
        case .protectedSnapshot(let name):
            return "Mehr will not delete this snapshot: \(name)"
        case .fixtureDeleteBlocked:
            return "Fixture scans cannot delete snapshots."
        case .deleteFailed(let message):
            return message.isEmpty ? "The snapshot could not be deleted." : message
        }
    }
}
