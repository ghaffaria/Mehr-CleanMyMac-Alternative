import Foundation

public enum AppStoreKind: String, Sendable {
    case appStore
    case other
}

public struct InstalledApp: Identifiable, Hashable, Sendable {
    public var id: String { path }
    public var name: String
    public var path: String
    public var bundleIdentifier: String
    public var version: String
    public var size: Int64
    public var lastUsed: Date?
    public var store: AppStoreKind
    public var vendor: String
    public var isSystemProtected: Bool
    public var relatedPaths: [String]
    public var relatedSize: Int64

    public init(
        name: String,
        path: String,
        bundleIdentifier: String,
        version: String,
        size: Int64,
        lastUsed: Date?,
        store: AppStoreKind,
        vendor: String,
        isSystemProtected: Bool,
        relatedPaths: [String] = [],
        relatedSize: Int64 = 0
    ) {
        self.name = name
        self.path = path
        self.bundleIdentifier = bundleIdentifier
        self.version = version
        self.size = size
        self.lastUsed = lastUsed
        self.store = store
        self.vendor = vendor
        self.isSystemProtected = isSystemProtected
        self.relatedPaths = relatedPaths
        self.relatedSize = relatedSize
    }

    public var url: URL { URL(fileURLWithPath: path) }

    public var isUnused: Bool {
        guard let lastUsed else { return true }
        return lastUsed < Date().addingTimeInterval(-60 * 60 * 24 * 60)
    }

    public var isSuspicious: Bool {
        bundleIdentifier.isEmpty
    }
}

public enum LeftoverKind: String, Sendable {
    case installer
    case leftoverFile
}

public struct AppLeftover: Identifiable, Hashable, Sendable {
    public var id: String { path }
    public var name: String
    public var path: String
    public var size: Int64
    public var kind: LeftoverKind

    public init(name: String, path: String, size: Int64, kind: LeftoverKind) {
        self.name = name
        self.path = path
        self.size = size
        self.kind = kind
    }

    public var url: URL { URL(fileURLWithPath: path) }
}

public struct AppScanResult: Sendable {
    public var apps: [InstalledApp]
    public var leftovers: [AppLeftover]
    public var skippedCount: Int

    public init(apps: [InstalledApp] = [], leftovers: [AppLeftover] = [], skippedCount: Int = 0) {
        self.apps = apps
        self.leftovers = leftovers
        self.skippedCount = skippedCount
    }

    public var unusedApps: [InstalledApp] { apps.filter(\.isUnused) }
    public var suspiciousApps: [InstalledApp] { apps.filter(\.isSuspicious) }
    public var installers: [AppLeftover] { leftovers.filter { $0.kind == .installer } }
    public var leftoverFiles: [AppLeftover] { leftovers.filter { $0.kind == .leftoverFile } }

    public var leftoverBytes: Int64 { leftoverFiles.reduce(0) { $0 + $1.size } }
    public var installerBytes: Int64 { installers.reduce(0) { $0 + $1.size } }
}

public struct AppScanOptions: Sendable {
    public var home: URL
    public var applicationRoots: [URL]
    public var installerRoots: [URL]

    public init(home: URL, applicationRoots: [URL]? = nil, installerRoots: [URL]? = nil) {
        self.home = home
        self.applicationRoots = applicationRoots ?? [
            URL(fileURLWithPath: "/Applications"),
            home.appendingPathComponent("Applications")
        ]
        self.installerRoots = installerRoots ?? [
            home.appendingPathComponent("Downloads"),
            home.appendingPathComponent("Desktop")
        ]
    }
}
