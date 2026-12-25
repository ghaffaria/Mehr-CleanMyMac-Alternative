import Foundation
import MacCareCore
import SwiftUI

enum VayuPhase {
    case landing
    case scanning
    case summary
    case manager
    case tasks
}

enum VayuListSection: String, CaseIterable, Identifiable {
    case loginItem
    case backgroundItem
    case shared
    case missing
    case processes
    case browsers
    case alerts

    var id: String { rawValue }

    var title: String {
        switch self {
        case .loginItem: return "Login Items"
        case .backgroundItem: return "Background Items"
        case .shared: return "Shared Items"
        case .missing: return "Missing Programs"
        case .processes: return "Processes"
        case .browsers: return "Browser Care"
        case .alerts: return "High Usage"
        }
    }

    var summary: String {
        switch self {
        case .loginItem: return "Applications that open automatically when you start up your Mac."
        case .backgroundItem: return "Processes and helpers that run in the background."
        case .shared: return "Background items shared by every user on this Mac. These stay read-only."
        case .missing: return "Items whose program is no longer on this Mac."
        case .processes: return "CPU and memory used by each running process."
        case .browsers: return "Browser processes, memory, CPU, and tab counts when macOS allows it."
        case .alerts: return "Warnings when CPU or memory stays high during the scan."
        }
    }

    var symbol: String {
        switch self {
        case .loginItem: return "person.crop.circle"
        case .backgroundItem: return "gearshape.2"
        case .shared: return "person.2"
        case .missing: return "questionmark.app"
        case .processes: return "cpu"
        case .browsers: return "safari"
        case .alerts: return "exclamationmark.triangle"
        }
    }

    var isStartupSection: Bool {
        switch self {
        case .loginItem, .backgroundItem, .shared, .missing: return true
        case .processes, .browsers, .alerts: return false
        }
    }
}

@MainActor
final class VayuModel: ObservableObject {
    @Published var phase: VayuPhase = .landing
    @Published var result = PerformanceScanResult()
    @Published var section: VayuListSection = .loginItem
    @Published var selectedPaths: Set<String> = []
    @Published var searchText = ""
    @Published var sortByName = true
    @Published var errorMessage: String?
    @Published var statusMessage: String?
    @Published var showRemoveConfirm = false
    @Published var showTaskConfirm = false
    @Published var failedCount = 0
    @Published var insightItem: PerformanceItem?
    @Published var insightText = ""
    @Published var insightLoading = false
    @Published var insightUsesAppleIntelligence = false
    @Published var selectedTasks: Set<MaintenanceTask> = []
    @Published var monitor = PerformanceMonitorSnapshot()

    let home: URL
    private var scanner: PerformanceScanner?
    private var scanTask: Task<Void, Never>?
    private var insightTask: Task<Void, Never>?

    init(home: URL = URL(fileURLWithPath: NSHomeDirectory())) {
        self.home = home
    }

    var systemHome: Bool {
        home.standardizedFileURL.path == URL(fileURLWithPath: NSHomeDirectory()).standardizedFileURL.path
    }

    var visibleItems: [PerformanceItem] {
        var items: [PerformanceItem]
        switch section {
        case .loginItem:
            items = result.items(of: .loginItem)
        case .backgroundItem:
            items = result.items(of: .backgroundItem)
        case .shared:
            items = result.items.filter(\.isShared)
        case .missing:
            items = result.items.filter { !$0.programExists }
        case .processes, .browsers, .alerts:
            items = []
        }
        if !searchText.isEmpty {
            items = items.filter {
                $0.name.localizedCaseInsensitiveContains(searchText)
                    || $0.label.localizedCaseInsensitiveContains(searchText)
                    || $0.program.localizedCaseInsensitiveContains(searchText)
                    || $0.path.localizedCaseInsensitiveContains(searchText)
            }
        }
        if sortByName {
            items.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        } else {
            items.sort { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        }
        return items
    }

    var removableSelectedItems: [PerformanceItem] {
        result.items.filter {
            selectedPaths.contains($0.path) && PerformanceTrashService.canRemove($0, home: home, systemHome: systemHome)
        }
    }

    func startScan() {
        scanTask?.cancel()
        let scanner = PerformanceScanner()
        self.scanner = scanner
        phase = .scanning
        errorMessage = nil
        statusMessage = nil
        selectedPaths = []
        insightItem = nil
        result = PerformanceScanResult()
        monitor = PerformanceMonitorSnapshot()

        let home = self.home
        let systemHome = self.systemHome
        scanTask = Task { [weak self] in
            guard let self else { return }
            do {
                let scanned = try await Task.detached {
                    try scanner.scan(
                        home: home,
                        includeSystemLoginItems: systemHome,
                        includeSharedAgents: systemHome
                    )
                }.value
                let sampled = await Task.detached {
                    PerformanceMonitor.snapshot(home: home, systemHome: systemHome)
                }.value
                if Task.isCancelled { return }
                self.result = scanned
                self.monitor = sampled
                ActivityStore.shared.record(
                    ActivityEvent(
                        module: .vayu,
                        kind: .scan,
                        category: .backgroundItems,
                        title: "Performance scan",
                        itemCount: scanned.items.count,
                        bytes: 0,
                        savedSeconds: ActivityTimeEstimate.seconds(kind: .scan, itemCount: 1),
                        detail: "Found login items, background items, processes, and browser usage"
                    )
                )
                self.phase = .summary
            } catch is CancellationError {
                self.phase = .landing
            } catch {
                self.phase = .landing
                self.errorMessage = error.localizedDescription
            }
        }
    }

    func cancelScan() {
        scanTask?.cancel()
        scanner?.cancel()
        phase = .landing
    }

    func startOver() {
        cancelScan()
        insightTask?.cancel()
        phase = .landing
        result = PerformanceScanResult()
        monitor = PerformanceMonitorSnapshot()
        selectedPaths = []
        statusMessage = nil
        failedCount = 0
        insightItem = nil
        selectedTasks = []
    }

    func openManager(_ section: VayuListSection) {
        self.section = section
        selectedPaths = []
        insightItem = nil
        phase = .manager
    }

    func count(for section: VayuListSection) -> Int {
        switch section {
        case .loginItem: return result.items(of: .loginItem).count
        case .backgroundItem: return result.items(of: .backgroundItem).count
        case .shared: return result.items.filter(\.isShared).count
        case .missing: return result.items.filter { !$0.programExists }.count
        case .processes: return monitor.processes.count
        case .browsers: return monitor.browsers.count
        case .alerts: return monitor.alerts.count
        }
    }

    var visibleProcesses: [ProcessUsage] {
        var items = monitor.processes
        if !searchText.isEmpty {
            items = items.filter {
                $0.name.localizedCaseInsensitiveContains(searchText)
                    || $0.path.localizedCaseInsensitiveContains(searchText)
            }
        }
        if sortByName {
            items.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        } else {
            items.sort { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        }
        return items
    }

    var visibleBrowsers: [BrowserUsage] {
        var items = monitor.browsers
        if !searchText.isEmpty {
            items = items.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
        }
        return items
    }

    var visibleAlerts: [UsageAlert] {
        var items = monitor.alerts
        if !searchText.isEmpty {
            items = items.filter {
                $0.title.localizedCaseInsensitiveContains(searchText)
                    || $0.detail.localizedCaseInsensitiveContains(searchText)
            }
        }
        return items
    }

    func toggle(_ item: PerformanceItem) {
        guard PerformanceTrashService.canRemove(item, home: home, systemHome: systemHome) else { return }
        if selectedPaths.contains(item.path) {
            selectedPaths.remove(item.path)
        } else {
            selectedPaths.insert(item.path)
        }
    }

    func selectAllVisible() {
        for item in visibleItems where PerformanceTrashService.canRemove(item, home: home, systemHome: systemHome) {
            selectedPaths.insert(item.path)
        }
    }

    func selectNoneVisible() {
        let visible = Set(visibleItems.map(\.path))
        selectedPaths.subtract(visible)
    }

    func requestRemove() {
        guard !removableSelectedItems.isEmpty else { return }
        showRemoveConfirm = true
    }

    func removeSelected() {
        let items = removableSelectedItems
        var removed = 0
        var failed = 0
        var receiptItems: [ReceiptItem] = []
        for item in items {
            do {
                receiptItems.append(try PerformanceTrashService.remove(item, home: home, systemHome: systemHome))
                removed += 1
                selectedPaths.remove(item.path)
            } catch {
                failed += 1
            }
        }
        if let rescanned = try? PerformanceScanner().scan(
            home: home,
            includeSystemLoginItems: systemHome,
            includeSharedAgents: systemHome
        ) {
            result = rescanned
        }
        failedCount = failed
        if removed > 0 {
            let loginCount = items.filter { $0.kind == .loginItem }.count
            ActivityStore.shared.record(
                ActivityEvent(
                    module: .vayu,
                    kind: .cleanup,
                    category: loginCount > 0 ? .loginItems : .backgroundItems,
                    title: "Performance cleanup",
                    itemCount: removed,
                    bytes: 0,
                    savedSeconds: ActivityTimeEstimate.seconds(kind: .cleanup, itemCount: removed),
                    detail: "Removed login or background items"
                )
            )
            ReceiptStore.shared.record(
                CleanupReceipt(module: .vayu, title: "Performance receipt", items: receiptItems)
            )
        }
        if failed == 0 {
            statusMessage = "\(removed) item(s) removed. Login items stop opening at the next login. Background plists can be restored from Trash."
        } else {
            statusMessage = "\(removed) removed. \(failed) could not be removed."
        }
        phase = .summary
    }

    func showInsight(for item: PerformanceItem) {
        insightTask?.cancel()
        insightItem = item
        insightLoading = true
        insightText = ""
        insightUsesAppleIntelligence = false
        let enabled = AppSettings.shared.enableSmartInsights
        insightTask = Task { [weak self] in
            let result = await SmartInsightService.explain(item, enabled: enabled)
            guard let self, !Task.isCancelled else { return }
            self.insightText = result.text
            self.insightUsesAppleIntelligence = result.usedAppleIntelligence
            self.insightLoading = false
        }
    }

    func requestTasks() {
        guard !selectedTasks.isEmpty else { return }
        showTaskConfirm = true
    }

    func runSelectedTasks() {
        var messages: [String] = []
        for task in MaintenanceTask.allCases where selectedTasks.contains(task) {
            do {
                messages.append(try MaintenanceRunner.run(task, home: home, allowSystemChanges: systemHome))
            } catch {
                messages.append(error.localizedDescription)
            }
        }
        statusMessage = messages.joined(separator: " ")
        if !selectedTasks.isEmpty {
            ActivityStore.shared.record(
                ActivityEvent(
                    module: .vayu,
                    kind: .maintenance,
                    category: .maintenance,
                    title: "Maintenance tasks",
                    itemCount: selectedTasks.count,
                    bytes: 0,
                    savedSeconds: ActivityTimeEstimate.seconds(kind: .maintenance, itemCount: selectedTasks.count),
                    detail: selectedTasks.map(\.title).sorted().joined(separator: ", ")
                )
            )
        }
        phase = .summary
    }

    func exportCSV() {
        var rows = [["Name", "Label", "Kind", "Program", "Program Exists", "Run At Load", "Shared", "Path"]]
        for item in result.items {
            rows.append([
                item.name,
                item.label,
                item.kind.title,
                item.program,
                item.programExists ? "Yes" : "No",
                item.runAtLoad ? "Yes" : "No",
                item.isShared ? "Yes" : "No",
                item.path
            ])
        }
        for process in monitor.processes {
            rows.append([
                process.name,
                "\(process.pid)",
                "Process",
                process.path,
                "",
                String(format: "%.1f", process.cpuPercent),
                ByteFormat.string(from: process.memoryBytes),
                process.path
            ])
        }
        for browser in monitor.browsers {
            rows.append([
                browser.name,
                "\(browser.processCount)",
                "Browser",
                browser.tabCount.map(String.init) ?? "",
                "",
                String(format: "%.1f", browser.cpuPercent),
                ByteFormat.string(from: browser.memoryBytes),
                ""
            ])
        }
        for alert in monitor.alerts {
            rows.append([alert.title, alert.severity, "Alert", alert.detail, "", "", "", ""])
        }
        FileActions.exportCSV(suggestedName: "Mehr-Vayu.csv", rows: rows)
    }
}
