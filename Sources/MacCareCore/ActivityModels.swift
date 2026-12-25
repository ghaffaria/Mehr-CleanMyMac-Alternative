import Foundation

public enum ActivityModule: String, Codable, Sendable, CaseIterable, Identifiable {
    case khorshid
    case anahita
    case jamshid
    case zamyad
    case vayu
    case bahram

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .khorshid: return "Khorshid"
        case .anahita: return "Anahita"
        case .jamshid: return "Jamshid"
        case .zamyad: return "Zamyad"
        case .vayu: return "Vayu"
        case .bahram: return "Bahram"
        }
    }
}

public enum ActivityKind: String, Codable, Sendable {
    case scan
    case cleanup
    case maintenance
}

public enum ActivityCategory: String, Codable, Sendable, CaseIterable, Identifiable {
    case systemJunk
    case personalFiles
    case applications
    case duplicates
    case loginItems
    case backgroundItems
    case maintenance
    case spaceLens
    case privacy
    case protection

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .systemJunk: return "System Junk Cleaned"
        case .personalFiles: return "Personal Files Removed"
        case .applications: return "Applications Removed"
        case .duplicates: return "Duplicates Removed"
        case .loginItems: return "Login Items Removed"
        case .backgroundItems: return "Background Items Removed"
        case .maintenance: return "Maintenance Tasks Run"
        case .spaceLens: return "Space Lens Used"
        case .privacy: return "Privacy Traces Cleared"
        case .protection: return "Protection Scan Used"
        }
    }
}

public struct ActivityEvent: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var date: Date
    public var module: ActivityModule
    public var kind: ActivityKind
    public var category: ActivityCategory
    public var title: String
    public var itemCount: Int
    public var bytes: Int64
    public var savedSeconds: Int
    public var detail: String

    public init(
        id: UUID = UUID(),
        date: Date = Date(),
        module: ActivityModule,
        kind: ActivityKind,
        category: ActivityCategory,
        title: String,
        itemCount: Int,
        bytes: Int64,
        savedSeconds: Int,
        detail: String
    ) {
        self.id = id
        self.date = date
        self.module = module
        self.kind = kind
        self.category = category
        self.title = title
        self.itemCount = itemCount
        self.bytes = bytes
        self.savedSeconds = savedSeconds
        self.detail = detail
    }
}

public enum ActivityTimeEstimate {
    public static func seconds(kind: ActivityKind, itemCount: Int) -> Int {
        switch kind {
        case .scan:
            return 5 * 60
        case .cleanup:
            return max(60, itemCount * 20)
        case .maintenance:
            return max(120, itemCount * 120)
        }
    }
}

public enum MacHealthLevel: String, Sendable {
    case excellent
    case good
    case fair
    case attention
    case critical

    public var title: String {
        switch self {
        case .excellent: return "Excellent"
        case .good: return "Good"
        case .fair: return "Fair"
        case .attention: return "Requires Attention"
        case .critical: return "Critical"
        }
    }

    public static func from(freeRatio: Double) -> MacHealthLevel {
        switch freeRatio {
        case 0.25...: return .excellent
        case 0.15..<0.25: return .good
        case 0.08..<0.15: return .fair
        case 0.04..<0.08: return .attention
        default: return .critical
        }
    }
}
