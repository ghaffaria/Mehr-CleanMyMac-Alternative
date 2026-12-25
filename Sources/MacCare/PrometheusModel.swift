import AppKit
import Foundation
import MacCareCore
import SwiftUI

enum PrometheusPhase {
    case landing
    case scanning
    case summary
    case manager
    case cleaning
    case finished
}

enum PrometheusManagerSection: String, CaseIterable, Identifiable {
    case all
    case unused
    case suspicious
    case selected
    case appStore
    case other
    case leftovers
    case installers
    case updater

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "All Applications"
        case .unused: return "Unused"
        case .suspicious: return "Suspicious"
        case .selected: return "Selected"
        case .appStore: return "App Store"
        case .other: return "Other"
        case .leftovers: return "Leftover Files"
        case .installers: return "Installers"
        case .updater: return "Updater"
        }
    }

    var summary: String {
        switch self {
        case .all: return "Review every installed app and its related files before uninstalling."
        case .unused: return "Apps that have not been opened in the last 60 days."
        case .suspicious: return "Apps whose bundle identifier could not be read."
        case .selected: return "Apps currently marked for review."
        case .appStore: return "Apps installed from the Mac App Store."
        case .other: return "Apps installed outside the Mac App Store."
        case .leftovers: return "Leftover files from apps that are no longer installed."
        case .installers: return "DMG, PKG, and ISO files in Downloads and Desktop."
        case .updater: return "Installed versions and App Store updates."
        }
    }

    var symbol: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .unused: return "clock"
        case .suspicious: return "exclamationmark.triangle"
        case .selected: return "checkmark.circle"
        case .appStore: return "bag"
        case .other: return "app"
        case .leftovers: return "shippingbox"
        case .installers: return "opticaldisc"
        case .updater: return "arrow.triangle.2.circlepath"
        }
    }
}

enum PrometheusSort: String, CaseIterable, Identifiable {
    case name
    case size
    case lastOpened

    var id: String { rawValue }

    var title: String {
        switch self {
        case .name: return "Name"
        case .size: return "Size"
        case .lastOpened: return "Last Opened"
        }
    }
}

@MainActor
final class PrometheusModel: ObservableObject {
    @Published var phase: PrometheusPhase = .landing
    @Published var progress = ScanProgress()
    @Published var result = AppScanResult()
    @Published var section: PrometheusManagerSection = .all
    @Published var sort: PrometheusSort = .name
    @Published var searchText = ""
    @Published var selectedAppPaths: Set<String> = []
    @Published var selectedLeftoverPaths: Set<String> = []
    @Published var selectedRelatedPaths: Set<String> = []
    @Published var expandedAppPath: String?
    @Published var errorMessage: String?
    @Published var showRemoveConfirm = false
    @Published var cleanedBytes: Int64 = 0
    @Published var failedCount = 0
    @Published var statusMessage: String?

    let home: URL
    private let options: AppScanOptions
    private var scanner: AppScanner?
    private var scanTask: Task<Void, Never>?
    private var cleanTask: Task<Void, Never>?

    init(home: URL = URL(fileURLWithPath: NSHomeDirectory())) {
        self.home = home
        if home.path == NSHomeDirectory() {
            options = AppScanOptions(home: home)
        } else {
            options = AppScanOptions(
                home: home,
                applicationRoots: [home.appendingPathComponent("Applications")],
                installerRoots: [
                    home.appendingPathComponent("Downloads"),
                    home.appendingPathComponent("Desktop")
                ]
            )
        }
    }

    var visibleApps: [InstalledApp] {
        var apps = result.apps
        switch section {
        case .all: break
        case .unused: apps = result.unusedApps
        case .suspicious: apps = result.suspiciousApps
        case .selected: apps = apps.filter { selectedAppPaths.contains($0.path) }
        case .appStore: apps = apps.filter { $0.store == .appStore }
        case .other: apps = apps.filter { $0.store == .other }
        case .leftovers, .installers, .updater: break
        }
        if !searchText.isEmpty {
            apps = apps.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
        }
        switch sort {
        case .name:
            apps.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .size:
            apps.sort { $0.size > $1.size }
        case .lastOpened:
            apps.sort { ($0.lastUsed ?? .distantPast) > ($1.lastUsed ?? .distantPast) }
        }
        return apps
    }

    var visibleLeftovers: [AppLeftover] {
        let source = section == .installers ? result.installers : result.leftoverFiles
        var filtered = searchText.isEmpty ? source : source.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
        switch sort {
        case .name, .lastOpened:
            filtered.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .size:
            filtered.sort { $0.size > $1.size }
        }
        return filtered
    }

    var selectedBytes: Int64 {
        let apps = result.apps.filter { selectedAppPaths.contains($0.path) }.reduce(Int64(0)) { $0 + $1.size }
        let leftovers = result.leftovers.filter { selectedLeftoverPaths.contains($0.path) }.reduce(Int64(0)) { $0 + $1.size }
        let related = selectedRelatedPaths.reduce(Int64(0)) { partial, path in
            partial + ScanSupportSize.bytes(at: path)
        }
        return apps + leftovers + related
    }

    var selectedCount: Int {
        selectedAppPaths.count + selectedLeftoverPaths.count + selectedRelatedPaths.count
    }

    var appStoreCount: Int {
        result.apps.filter { $0.store == .appStore }.count
    }

    var otherAppCount: Int {
        result.apps.filter { $0.store == .other }.count
    }

    var relatedFileCount: Int {
        result.apps.reduce(0) { $0 + $1.relatedPaths.count }
    }

    var selectedRelatedPreview: [String] {
        Array(selectedRelatedPaths).sorted()
    }

    func startScan() {
        scanTask?.cancel()
        scanner = AppScanner()
        phase = .scanning
        errorMessage = nil
        progress = ScanProgress()
        selectedAppPaths = []
        selectedLeftoverPaths = []
        selectedRelatedPaths = []
        expandedAppPath = nil
        result = AppScanResult()

        let scanner = self.scanner
        let options = self.options
        scanTask = Task { [weak self] in
            guard let self, let scanner else { return }
            do {
                let scanned = try await scanner.scan(options: options) { progress in
                    Task { @MainActor in
                        self.progress = progress
                    }
                }
                if Task.isCancelled { return }
                self.result = scanned
                ActivityStore.shared.record(
                    ActivityEvent(
                        module: .jamshid,
                        kind: .scan,
                        category: .applications,
                        title: "Applications scan",
                        itemCount: scanned.apps.count + scanned.leftovers.count,
                        bytes: scanned.apps.reduce(0) { $0 + $1.size },
                        savedSeconds: ActivityTimeEstimate.seconds(kind: .scan, itemCount: 1),
                        detail: "Found applications and leftovers"
                    )
                )
                self.phase = .summary
            } catch {
                self.phase = .landing
                self.errorMessage = error.localizedDescription
            }
        }
    }

    func cancelScan() {
        scanTask?.cancel()
        Task { await scanner?.cancel() }
        phase = .landing
    }

    func startOver() {
        cancelScan()
        cleanTask?.cancel()
        phase = .landing
        result = AppScanResult()
        selectedAppPaths = []
        selectedLeftoverPaths = []
        selectedRelatedPaths = []
        expandedAppPath = nil
        cleanedBytes = 0
        failedCount = 0
    }

    func openManager(_ section: PrometheusManagerSection = .all) {
        self.section = section
        phase = .manager
    }

    func toggleApp(_ app: InstalledApp) {
        guard !app.isSystemProtected else { return }
        if selectedAppPaths.contains(app.path) {
            selectedAppPaths.remove(app.path)
            selectedRelatedPaths.subtract(app.relatedPaths)
        } else {
            selectedAppPaths.insert(app.path)
            selectedRelatedPaths.formUnion(app.relatedPaths)
            expandedAppPath = app.path
        }
    }

    func toggleRelated(_ path: String) {
        if selectedRelatedPaths.contains(path) {
            selectedRelatedPaths.remove(path)
        } else {
            selectedRelatedPaths.insert(path)
        }
    }

    func toggleExpanded(_ app: InstalledApp) {
        expandedAppPath = expandedAppPath == app.path ? nil : app.path
    }

    func toggleLeftover(_ item: AppLeftover) {
        if selectedLeftoverPaths.contains(item.path) {
            selectedLeftoverPaths.remove(item.path)
        } else {
            selectedLeftoverPaths.insert(item.path)
        }
    }

    func requestRemove() {
        guard selectedCount > 0 else { return }
        showRemoveConfirm = true
    }

    func removeSelected() {
        let apps = result.apps.filter { selectedAppPaths.contains($0.path) }
        let leftovers = result.leftovers.filter { selectedLeftoverPaths.contains($0.path) }
        let related = selectedRelatedPaths
        phase = .cleaning
        cleanedBytes = 0
        failedCount = 0
        let home = self.home

        cleanTask = Task { [weak self] in
            guard let self else { return }
            var cleaned: Int64 = 0
            var failed = 0
            var removedApps: Set<String> = []
            var removedLeftovers: Set<String> = []
            var errors: [String] = []
            var receiptItems: [ReceiptItem] = []
            for app in apps {
                do {
                    let relatedForApp = app.relatedPaths.filter { related.contains($0) }
                    receiptItems.append(contentsOf: try AppTrashService.moveAppToTrash(app, home: home, relatedPaths: relatedForApp))
                    cleaned += app.size
                    removedApps.insert(app.path)
                } catch {
                    failed += 1
                    errors.append("\(app.name): \(error.localizedDescription)")
                }
            }
            for item in leftovers {
                do {
                    receiptItems.append(try AppTrashService.moveLeftoverToTrash(item, home: home))
                    cleaned += item.size
                    removedLeftovers.insert(item.path)
                } catch {
                    failed += 1
                    errors.append("\(item.name): \(error.localizedDescription)")
                }
            }
            let leftoverRelated = related.filter { path in
                !apps.contains { $0.relatedPaths.contains(path) }
            }
            for path in leftoverRelated where FileManager.default.fileExists(atPath: path) {
                let item = AppLeftover(
                    name: URL(fileURLWithPath: path).lastPathComponent,
                    path: path,
                    size: 0,
                    kind: .leftoverFile
                )
                do {
                    receiptItems.append(try AppTrashService.moveLeftoverToTrash(item, home: home))
                    removedLeftovers.insert(path)
                } catch {
                    failed += 1
                    errors.append("\(item.name): \(error.localizedDescription)")
                }
            }
            if cleaned > 0 {
                ActivityStore.shared.record(
                    ActivityEvent(
                        module: .jamshid,
                        kind: .cleanup,
                        category: .applications,
                        title: "Applications cleanup",
                        itemCount: removedApps.count + removedLeftovers.count,
                        bytes: cleaned,
                        savedSeconds: ActivityTimeEstimate.seconds(kind: .cleanup, itemCount: removedApps.count + removedLeftovers.count),
                        detail: "Moved apps or leftovers to Trash"
                    )
                )
            }
            if !receiptItems.isEmpty {
                ReceiptStore.shared.record(
                    CleanupReceipt(module: .jamshid, title: "Applications receipt", items: receiptItems)
                )
            }
            self.result.apps.removeAll { removedApps.contains($0.path) }
            self.result.leftovers.removeAll { removedLeftovers.contains($0.path) }
            self.selectedAppPaths.subtract(removedApps)
            self.selectedLeftoverPaths.subtract(removedLeftovers)
            self.selectedRelatedPaths = self.selectedRelatedPaths.filter { path in
                FileManager.default.fileExists(atPath: path)
            }
            self.cleanedBytes = cleaned
            self.failedCount = failed
            if failed == 0 {
                self.statusMessage = "\(ByteFormat.string(from: cleaned)) moved to Trash."
            } else {
                self.statusMessage = errors.prefix(3).joined(separator: "\n")
            }
            self.phase = .summary
        }
    }

    func returnToReport() {
        phase = result.apps.isEmpty && result.leftovers.isEmpty ? .landing : .summary
    }

    func openAppStoreUpdates() {
        if let url = URL(string: "macappstore://showUpdatesPage") {
            NSWorkspace.shared.open(url)
        }
    }

    func exportCSV() {
        var rows = [[
            "Type", "Name", "Path", "Size Bytes", "Size", "Version", "Bundle ID", "Vendor", "Store",
            "Last Used", "Unused", "Suspicious", "Related Count", "Related Size", "Parent App"
        ]]
        for app in result.apps {
            rows.append([
                "Application",
                app.name,
                app.path,
                String(app.size),
                ByteFormat.string(from: app.size),
                app.version,
                app.bundleIdentifier,
                app.vendor,
                app.store.rawValue,
                app.lastUsed?.formatted(date: .abbreviated, time: .omitted) ?? "",
                app.isUnused ? "Yes" : "No",
                app.isSuspicious ? "Yes" : "No",
                String(app.relatedPaths.count),
                ByteFormat.string(from: app.relatedSize),
                ""
            ])
            for path in app.relatedPaths {
                let size = ScanSupportSize.bytes(at: path)
                rows.append([
                    "Related File",
                    URL(fileURLWithPath: path).lastPathComponent,
                    path,
                    String(size),
                    ByteFormat.string(from: size),
                    app.version,
                    app.bundleIdentifier,
                    app.vendor,
                    app.store.rawValue,
                    "",
                    "",
                    "",
                    "",
                    "",
                    app.name
                ])
            }
        }
        for item in result.leftovers {
            rows.append([
                item.kind == .installer ? "Installer" : "Leftover",
                item.name,
                item.path,
                String(item.size),
                ByteFormat.string(from: item.size),
                "",
                "",
                "",
                "",
                "",
                "",
                "",
                "",
                "",
                ""
            ])
        }
        FileActions.exportCSV(suggestedName: "Mehr-Jamshid.csv", rows: rows)
    }
}

private enum ScanSupportSize {
    static func bytes(at path: String) -> Int64 {
        let url = URL(fileURLWithPath: path)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) else { return 0 }
        if isDirectory.boolValue {
            return ScanSupport.directorySize(of: url, cancelFlag: ScanCancelFlag()).size
        }
        return ScanSupport.allocatedSize(of: url)
    }
}
