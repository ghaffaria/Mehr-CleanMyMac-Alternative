import Foundation

public enum ProtectionCategory: String, Codable, Sendable, CaseIterable, Identifiable {
    case privacy
    case permissions
    case systemSecurity
    case accessSharing
    case downloads
    case xprotect

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .privacy: return "Privacy"
        case .permissions: return "Application Permissions"
        case .systemSecurity: return "System Security"
        case .accessSharing: return "Access & Sharing"
        case .downloads: return "Quarantined Downloads"
        case .xprotect: return "XProtect"
        }
    }

    public var summary: String {
        switch self {
        case .privacy: return "Recent lists and browser traces stored on this Mac."
        case .permissions: return "Apps allowed to use the camera, microphone, screen, or files."
        case .systemSecurity: return "FileVault, firewall, Gatekeeper, login, and guest access."
        case .accessSharing: return "Sharing services, listening ports, and SSH keys."
        case .downloads: return "Downloaded files that still carry a quarantine flag."
        case .xprotect: return "Apple security definition version and update status. Mehr does not scan for malware."
        }
    }

    public var symbol: String {
        switch self {
        case .privacy: return "hand.raised.fill"
        case .permissions: return "lock.shield"
        case .systemSecurity: return "checkmark.shield"
        case .accessSharing: return "network"
        case .downloads: return "arrow.down.circle"
        case .xprotect: return "shield.lefthalf.filled"
        }
    }
}

public enum ProtectionSeverity: String, Codable, Sendable {
    case ok
    case info
    case warning
    case critical
}

public struct ProtectionItem: Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var detail: String
    public var path: String
    public var category: ProtectionCategory
    public var group: String
    public var severity: ProtectionSeverity
    public var itemCount: Int
    public var removable: Bool
    public var settingsURL: String?

    public init(
        id: String,
        name: String,
        detail: String,
        path: String,
        category: ProtectionCategory,
        group: String,
        severity: ProtectionSeverity,
        itemCount: Int = 1,
        removable: Bool = false,
        settingsURL: String? = nil
    ) {
        self.id = id
        self.name = name
        self.detail = detail
        self.path = path
        self.category = category
        self.group = group
        self.severity = severity
        self.itemCount = itemCount
        self.removable = removable
        self.settingsURL = settingsURL
    }
}

public struct ProtectionScanOptions: Sendable {
    public var includePrivacy: Bool
    public var includePermissions: Bool
    public var includeSystemSecurity: Bool
    public var includeAccessSharing: Bool
    public var includeDownloads: Bool
    public var includeXProtect: Bool
    public var includeBrowsers: Bool

    public init(
        includePrivacy: Bool = true,
        includePermissions: Bool = true,
        includeSystemSecurity: Bool = true,
        includeAccessSharing: Bool = true,
        includeDownloads: Bool = true,
        includeXProtect: Bool = true,
        includeBrowsers: Bool = true
    ) {
        self.includePrivacy = includePrivacy
        self.includePermissions = includePermissions
        self.includeSystemSecurity = includeSystemSecurity
        self.includeAccessSharing = includeAccessSharing
        self.includeDownloads = includeDownloads
        self.includeXProtect = includeXProtect
        self.includeBrowsers = includeBrowsers
    }
}

public struct ProtectionScanResult: Sendable {
    public var items: [ProtectionItem]

    public init(items: [ProtectionItem] = []) {
        self.items = items
    }

    public func items(of category: ProtectionCategory) -> [ProtectionItem] {
        items.filter { $0.category == category }
    }

    public var warningCount: Int {
        items.filter { $0.severity == .warning || $0.severity == .critical }.count
    }

    public var removableItems: [ProtectionItem] {
        items.filter(\.removable)
    }
}
