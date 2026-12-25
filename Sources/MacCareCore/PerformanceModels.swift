import Foundation

public enum PerformanceKind: String, Sendable, CaseIterable, Identifiable {
    case loginItem
    case backgroundItem

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .loginItem: return "Login Items"
        case .backgroundItem: return "Background Items"
        }
    }
}

public struct PerformanceItem: Identifiable, Hashable, Sendable {
    public var id: String { path }
    public let name: String
    public let label: String
    public let path: String
    public let program: String
    public let kind: PerformanceKind
    public let runAtLoad: Bool
    public let programExists: Bool
    public let isShared: Bool
    public let iconPath: String

    public init(
        name: String,
        label: String,
        path: String,
        program: String,
        kind: PerformanceKind,
        runAtLoad: Bool,
        programExists: Bool,
        isShared: Bool = false,
        iconPath: String = ""
    ) {
        self.name = name
        self.label = label
        self.path = path
        self.program = program
        self.kind = kind
        self.runAtLoad = runAtLoad
        self.programExists = programExists
        self.isShared = isShared
        self.iconPath = iconPath.isEmpty ? path : iconPath
    }

    public var url: URL { URL(fileURLWithPath: path) }

    public var fallbackInsight: String {
        switch kind {
        case .loginItem:
            return "\(name) is a login item. It opens automatically when you log in to this Mac."
        case .backgroundItem:
            let programText = program.isEmpty ? "a background helper" : program
            let sharedText = isShared ? " It is shared by users on this Mac." : ""
            return "\(name) is a background item. It can run \(programText) without opening a window.\(sharedText)"
        }
    }
}

public struct PerformanceScanResult: Sendable {
    public var items: [PerformanceItem]

    public init(items: [PerformanceItem] = []) {
        self.items = items
    }

    public func items(of kind: PerformanceKind) -> [PerformanceItem] {
        items.filter { $0.kind == kind }
    }
}

public enum MaintenanceTask: String, CaseIterable, Identifiable, Sendable {
    case flushDNS
    case clearQuickLookCache

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .flushDNS: return "Flush DNS Cache"
        case .clearQuickLookCache: return "Clear Quick Look Cache"
        }
    }

    public var detail: String {
        switch self {
        case .flushDNS:
            return "Clears cached DNS lookups so the Mac asks again for current addresses."
        case .clearQuickLookCache:
            return "Removes Quick Look thumbnail cache files. Your documents stay in place."
        }
    }
}
