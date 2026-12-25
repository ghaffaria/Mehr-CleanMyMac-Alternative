import Combine
import Foundation
import MacCareCore
import ServiceManagement

enum SettingsTab: String, CaseIterable, Identifiable {
    case general
    case scanning
    case notifications
    case menu
    case protection
    case network
    case ignoreList

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "General"
        case .scanning: return "Scanning"
        case .notifications: return "Notifications"
        case .menu: return "Menu"
        case .protection: return "Protection"
        case .network: return "Network"
        case .ignoreList: return "Ignore List"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .scanning: return "internaldrive"
        case .notifications: return "bell"
        case .menu: return "menubar.rectangle"
        case .protection: return "hand.raised"
        case .network: return "network"
        case .ignoreList: return "nosign"
        }
    }
}

enum IgnoreCategory: String, CaseIterable, Identifiable {
    case systemJunk
    case aiClutter
    case spaceLens

    var id: String { rawValue }

    var title: String {
        switch self {
        case .systemJunk: return "System Junk"
        case .aiClutter: return "AI Clutter"
        case .spaceLens: return "Space Lens"
        }
    }
}

@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    @Published var playSounds: Bool { didSet { save() } }
    @Published var showAssistantRecommendations: Bool { didSet { save() } }
    @Published var enableCustomThemes: Bool { didSet { save() } }
    @Published var enableSmartInsights: Bool { didSet { save() } }
    @Published var reduceMotion: String { didSet { save() } }
    @Published var enableAnalytics: Bool { didSet { save() } }

    @Published var scanUserCache: Bool { didSet { save() } }
    @Published var scanUserLogs: Bool { didSet { save() } }
    @Published var scanAIJunk: Bool { didSet { save() } }
    @Published var scanLocalModels: Bool { didSet { save() } }
    @Published var scanXcodeJunk: Bool { didSet { save() } }
    @Published var scanHomebrewCache: Bool { didSet { save() } }
    @Published var scanNodeCache: Bool { didSet { save() } }
    @Published var scanDevToolCaches: Bool { didSet { save() } }
    @Published var scanDockerCache: Bool { didSet { save() } }
    @Published var scanTrashBins: Bool { didSet { save() } }
    @Published var scanMailAttachments: Bool { didSet { save() } }
    @Published var scanProjectArtifacts: Bool { didSet { save() } }
    @Published var scanCleanupInSmartCare: Bool { didSet { save() } }
    @Published var scanProtectionPrivacy: Bool { didSet { save() } }
    @Published var scanProtectionBrowsers: Bool { didSet { save() } }
    @Published var scanProtectionPermissions: Bool { didSet { save() } }
    @Published var scanProtectionSystem: Bool { didSet { save() } }
    @Published var scanProtectionAccess: Bool { didSet { save() } }
    @Published var scanProtectionDownloads: Bool { didSet { save() } }
    @Published var scanProtectionXProtect: Bool { didSet { save() } }

    @Published var remindSmartCare: Bool { didSet { save() } }
    @Published var smartCareInterval: String { didSet { save() } }
    @Published var notifyTrashSize: Bool { didSet { save() } }
    @Published var trashSizeLimitGB: Int { didSet { save() } }
    @Published var warnLowDisk: Bool { didSet { save() } }
    @Published var lowDiskLimitGB: Int { didSet { save() } }
    @Published var notifyDriveConnected: Bool { didSet { save() } }

    @Published var openAtLogin: Bool { didSet { save(); updateLoginItem() } }
    @Published var enableMenuRecommendations: Bool { didSet { save() } }
    @Published var showExternalDrives: Bool { didSet { save() } }
    @Published var pingInternetHost: String { didSet { save() } }
    @Published var pingLocalHost: String { didSet { save() } }

    @Published var showMenuBarMonitor: Bool {
        didSet {
            save()
            NotificationCenter.default.post(name: .mehrMenuBarMonitorChanged, object: nil)
        }
    }

    @Published var ignoreItems: [IgnoreCategory: [String]] { didSet { save() } }

    private let defaults = UserDefaults.standard
    private var isLoading = true

    private init() {
        playSounds = defaults.object(forKey: "playSounds") as? Bool ?? true
        showAssistantRecommendations = defaults.object(forKey: "showAssistantRecommendations") as? Bool ?? true
        enableCustomThemes = defaults.object(forKey: "enableCustomThemes") as? Bool ?? true
        enableSmartInsights = defaults.object(forKey: "enableSmartInsights") as? Bool ?? true
        reduceMotion = defaults.string(forKey: "reduceMotion") ?? "System"
        enableAnalytics = defaults.object(forKey: "enableAnalytics") as? Bool ?? false

        scanUserCache = defaults.object(forKey: "scanUserCache") as? Bool ?? true
        scanUserLogs = defaults.object(forKey: "scanUserLogs") as? Bool ?? true
        scanAIJunk = defaults.object(forKey: "scanAIJunk") as? Bool ?? true
        scanLocalModels = defaults.object(forKey: "scanLocalModels") as? Bool ?? true
        scanXcodeJunk = defaults.object(forKey: "scanXcodeJunk") as? Bool ?? true
        scanHomebrewCache = defaults.object(forKey: "scanHomebrewCache") as? Bool ?? true
        scanNodeCache = defaults.object(forKey: "scanNodeCache") as? Bool ?? true
        scanDevToolCaches = defaults.object(forKey: "scanDevToolCaches") as? Bool ?? true
        scanDockerCache = defaults.object(forKey: "scanDockerCache") as? Bool ?? true
        scanTrashBins = defaults.object(forKey: "scanTrashBins") as? Bool ?? true
        scanMailAttachments = defaults.object(forKey: "scanMailAttachments") as? Bool ?? true
        scanProjectArtifacts = defaults.object(forKey: "scanProjectArtifacts") as? Bool ?? true
        scanCleanupInSmartCare = defaults.object(forKey: "scanCleanupInSmartCare") as? Bool ?? true
        scanProtectionPrivacy = defaults.object(forKey: "scanProtectionPrivacy") as? Bool ?? true
        scanProtectionBrowsers = defaults.object(forKey: "scanProtectionBrowsers") as? Bool ?? true
        scanProtectionPermissions = defaults.object(forKey: "scanProtectionPermissions") as? Bool ?? true
        scanProtectionSystem = defaults.object(forKey: "scanProtectionSystem") as? Bool ?? true
        scanProtectionAccess = defaults.object(forKey: "scanProtectionAccess") as? Bool ?? true
        scanProtectionDownloads = defaults.object(forKey: "scanProtectionDownloads") as? Bool ?? true
        scanProtectionXProtect = defaults.object(forKey: "scanProtectionXProtect") as? Bool ?? true

        remindSmartCare = defaults.object(forKey: "remindSmartCare") as? Bool ?? true
        smartCareInterval = defaults.string(forKey: "smartCareInterval") ?? "Weekly"
        notifyTrashSize = defaults.object(forKey: "notifyTrashSize") as? Bool ?? true
        trashSizeLimitGB = defaults.object(forKey: "trashSizeLimitGB") as? Int ?? 2
        warnLowDisk = defaults.object(forKey: "warnLowDisk") as? Bool ?? true
        lowDiskLimitGB = defaults.object(forKey: "lowDiskLimitGB") as? Int ?? 100
        notifyDriveConnected = defaults.object(forKey: "notifyDriveConnected") as? Bool ?? true

        openAtLogin = defaults.object(forKey: "openAtLogin") as? Bool ?? false
        enableMenuRecommendations = defaults.object(forKey: "enableMenuRecommendations") as? Bool ?? true
        showExternalDrives = defaults.object(forKey: "showExternalDrives") as? Bool ?? true
        showMenuBarMonitor = defaults.object(forKey: "showMenuBarMonitor") as? Bool ?? true
        pingInternetHost = defaults.string(forKey: "pingInternetHost") ?? PingHost.defaultInternet
        pingLocalHost = defaults.string(forKey: "pingLocalHost") ?? PingHost.defaultLocal

        if let data = defaults.data(forKey: "ignoreItems"),
           let decoded = try? JSONDecoder().decode([String: [String]].self, from: data) {
            var mapped: [IgnoreCategory: [String]] = [:]
            for category in IgnoreCategory.allCases {
                mapped[category] = decoded[category.rawValue] ?? []
            }
            ignoreItems = mapped
        } else {
            ignoreItems = Dictionary(uniqueKeysWithValues: IgnoreCategory.allCases.map { ($0, []) })
        }
        isLoading = false
    }

    var junkScanOptions: JunkScanOptions {
        JunkScanOptions(
            includeUserCache: scanUserCache,
            includeUserLogs: scanUserLogs,
            includeAIJunk: scanAIJunk,
            includeLocalModels: scanLocalModels,
            includeXcodeJunk: scanXcodeJunk,
            includeHomebrewCache: scanHomebrewCache,
            includeNodeCache: scanNodeCache,
            includeDevToolCaches: scanDevToolCaches,
            includeDockerCache: scanDockerCache,
            includeTrashBins: scanTrashBins,
            includeMailAttachments: scanMailAttachments,
            includeProjectArtifacts: scanProjectArtifacts,
            ignoreList: (ignoreItems[.systemJunk] ?? []) + (ignoreItems[.aiClutter] ?? [])
        )
    }

    var diskScanOptions: ScanOptions {
        ScanOptions(ignoreList: ignoreItems[.spaceLens] ?? [])
    }

    var protectionScanOptions: ProtectionScanOptions {
        ProtectionScanOptions(
            includePrivacy: scanProtectionPrivacy,
            includePermissions: scanProtectionPermissions,
            includeSystemSecurity: scanProtectionSystem,
            includeAccessSharing: scanProtectionAccess,
            includeDownloads: scanProtectionDownloads,
            includeXProtect: scanProtectionXProtect,
            includeBrowsers: scanProtectionBrowsers
        )
    }

    func addIgnorePath(_ path: String, category: IgnoreCategory) {
        var items = ignoreItems[category] ?? []
        guard !items.contains(path) else { return }
        items.append(path)
        ignoreItems[category] = items
    }

    func removeIgnorePaths(_ paths: [String], category: IgnoreCategory) {
        ignoreItems[category] = (ignoreItems[category] ?? []).filter { !paths.contains($0) }
    }

    private func save() {
        guard !isLoading else { return }
        defaults.set(playSounds, forKey: "playSounds")
        defaults.set(showAssistantRecommendations, forKey: "showAssistantRecommendations")
        defaults.set(enableCustomThemes, forKey: "enableCustomThemes")
        defaults.set(enableSmartInsights, forKey: "enableSmartInsights")
        defaults.set(reduceMotion, forKey: "reduceMotion")
        defaults.set(enableAnalytics, forKey: "enableAnalytics")
        defaults.set(scanUserCache, forKey: "scanUserCache")
        defaults.set(scanUserLogs, forKey: "scanUserLogs")
        defaults.set(scanAIJunk, forKey: "scanAIJunk")
        defaults.set(scanLocalModels, forKey: "scanLocalModels")
        defaults.set(scanXcodeJunk, forKey: "scanXcodeJunk")
        defaults.set(scanHomebrewCache, forKey: "scanHomebrewCache")
        defaults.set(scanNodeCache, forKey: "scanNodeCache")
        defaults.set(scanDevToolCaches, forKey: "scanDevToolCaches")
        defaults.set(scanDockerCache, forKey: "scanDockerCache")
        defaults.set(scanTrashBins, forKey: "scanTrashBins")
        defaults.set(scanMailAttachments, forKey: "scanMailAttachments")
        defaults.set(scanProjectArtifacts, forKey: "scanProjectArtifacts")
        defaults.set(scanCleanupInSmartCare, forKey: "scanCleanupInSmartCare")
        defaults.set(scanProtectionPrivacy, forKey: "scanProtectionPrivacy")
        defaults.set(scanProtectionBrowsers, forKey: "scanProtectionBrowsers")
        defaults.set(scanProtectionPermissions, forKey: "scanProtectionPermissions")
        defaults.set(scanProtectionSystem, forKey: "scanProtectionSystem")
        defaults.set(scanProtectionAccess, forKey: "scanProtectionAccess")
        defaults.set(scanProtectionDownloads, forKey: "scanProtectionDownloads")
        defaults.set(scanProtectionXProtect, forKey: "scanProtectionXProtect")
        defaults.set(remindSmartCare, forKey: "remindSmartCare")
        defaults.set(smartCareInterval, forKey: "smartCareInterval")
        defaults.set(notifyTrashSize, forKey: "notifyTrashSize")
        defaults.set(trashSizeLimitGB, forKey: "trashSizeLimitGB")
        defaults.set(warnLowDisk, forKey: "warnLowDisk")
        defaults.set(lowDiskLimitGB, forKey: "lowDiskLimitGB")
        defaults.set(notifyDriveConnected, forKey: "notifyDriveConnected")
        defaults.set(openAtLogin, forKey: "openAtLogin")
        defaults.set(enableMenuRecommendations, forKey: "enableMenuRecommendations")
        defaults.set(showExternalDrives, forKey: "showExternalDrives")
        defaults.set(showMenuBarMonitor, forKey: "showMenuBarMonitor")
        defaults.set(pingInternetHost, forKey: "pingInternetHost")
        defaults.set(pingLocalHost, forKey: "pingLocalHost")
        let encoded = Dictionary(uniqueKeysWithValues: ignoreItems.map { ($0.key.rawValue, $0.value) })
        if let data = try? JSONEncoder().encode(encoded) {
            defaults.set(data, forKey: "ignoreItems")
        }
    }

    private func updateLoginItem() {
        guard !isLoading else { return }
        do {
            if openAtLogin {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // Preference is stored even if macOS refuses the login item change.
        }
    }
}
