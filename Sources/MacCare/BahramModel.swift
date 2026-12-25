import AppKit
import Foundation
import MacCareCore
import SwiftUI

enum BahramPhase {
    case landing
    case scanning
    case summary
    case manager
}

@MainActor
final class BahramModel: ObservableObject {
    @Published var phase: BahramPhase = .landing
    @Published var result = ProtectionScanResult()
    @Published var section: ProtectionCategory = .privacy
    @Published var selectedIDs: Set<String> = []
    @Published var searchText = ""
    @Published var errorMessage: String?
    @Published var statusMessage: String?
    @Published var showRemoveConfirm = false
    @Published var showConfigure = false
    @Published var failedCount = 0

    let home: URL
    private var scanner: ProtectionScanner?
    private var scanTask: Task<Void, Never>?

    init(home: URL = URL(fileURLWithPath: NSHomeDirectory())) {
        self.home = home
    }

    var visibleItems: [ProtectionItem] {
        var items = result.items(of: section)
        if !searchText.isEmpty {
            items = items.filter {
                $0.name.localizedCaseInsensitiveContains(searchText)
                    || $0.detail.localizedCaseInsensitiveContains(searchText)
                    || $0.path.localizedCaseInsensitiveContains(searchText)
                    || $0.group.localizedCaseInsensitiveContains(searchText)
            }
        }
        return items
    }

    var selectedItems: [ProtectionItem] {
        result.items.filter { selectedIDs.contains($0.id) && $0.removable }
    }

    func count(for category: ProtectionCategory) -> Int {
        result.items(of: category).reduce(0) { $0 + max($1.itemCount, 1) }
    }

    func warningCount(for category: ProtectionCategory) -> Int {
        result.items(of: category).filter { $0.severity == .warning || $0.severity == .critical }.count
    }

    func startScan() {
        scanTask?.cancel()
        errorMessage = nil
        statusMessage = nil
        phase = .scanning
        let scanner = ProtectionScanner()
        self.scanner = scanner
        let home = self.home
        let options = AppSettings.shared.protectionScanOptions
        scanTask = Task.detached {
            do {
                let scanned = try scanner.scan(home: home, options: options)
                await MainActor.run {
                    self.result = scanned
                    self.selectedIDs = Set(scanned.removableItems.map(\.id))
                    self.phase = .summary
                    ActivityStore.shared.record(
                        ActivityEvent(
                            module: .bahram,
                            kind: .scan,
                            category: .protection,
                            title: "Protection scan",
                            itemCount: scanned.items.count,
                            bytes: 0,
                            savedSeconds: ActivityTimeEstimate.seconds(kind: .scan, itemCount: 1),
                            detail: "Checked privacy, permissions, and local security"
                        )
                    )
                }
            } catch is CancellationError {
                await MainActor.run {
                    self.phase = .landing
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = error.localizedDescription
                    self.phase = .landing
                }
            }
        }
    }

    func cancelScan() {
        scanner?.cancel()
        scanTask?.cancel()
        phase = .landing
    }

    func startOver() {
        result = ProtectionScanResult()
        selectedIDs = []
        searchText = ""
        statusMessage = nil
        phase = .landing
    }

    func openManager(_ category: ProtectionCategory) {
        section = category
        phase = .manager
    }

    func toggle(_ item: ProtectionItem) {
        guard item.removable else { return }
        if selectedIDs.contains(item.id) {
            selectedIDs.remove(item.id)
        } else {
            selectedIDs.insert(item.id)
        }
    }

    func selectAllVisible() {
        selectedIDs.formUnion(visibleItems.filter(\.removable).map(\.id))
    }

    func selectNoneVisible() {
        selectedIDs.subtract(visibleItems.map(\.id))
    }

    func removeSelected() {
        let items = selectedItems
        guard !items.isEmpty else { return }
        let home = self.home
        Task.detached {
            let outcome = ProtectionPrivacyService.remove(items: items, home: home)
            await MainActor.run {
                let removedIDs = Set(outcome.removed.map(\.id))
                self.result.items.removeAll { removedIDs.contains($0.id) }
                self.selectedIDs.subtract(removedIDs)
                self.failedCount = outcome.failed.count
                self.statusMessage = outcome.failed.isEmpty
                    ? "Removed \(outcome.removed.count) privacy item(s)."
                    : "Removed \(outcome.removed.count) item(s). \(outcome.failed.count) could not be changed."
                if !outcome.removed.isEmpty {
                    ActivityStore.shared.record(
                        ActivityEvent(
                            module: .bahram,
                            kind: .cleanup,
                            category: .privacy,
                            title: "Privacy cleanup",
                            itemCount: outcome.removed.count,
                            bytes: 0,
                            savedSeconds: ActivityTimeEstimate.seconds(kind: .cleanup, itemCount: outcome.removed.count),
                            detail: "Cleared selected privacy traces"
                        )
                    )
                    ReceiptStore.shared.record(
                        CleanupReceipt(module: .bahram, title: "Protection receipt", items: outcome.receipts)
                    )
                }
            }
        }
    }

    func openSettings(for item: ProtectionItem) {
        guard let raw = item.settingsURL, let url = URL(string: raw) else { return }
        NSWorkspace.shared.open(url)
    }

    func exportCSV() {
        var rows = [["Name", "Category", "Group", "Severity", "Count", "Path", "Detail"]]
        for item in result.items {
            rows.append([
                item.name,
                item.category.title,
                item.group,
                item.severity.rawValue,
                "\(item.itemCount)",
                item.path,
                item.detail
            ])
        }
        FileActions.exportCSV(suggestedName: "Mehr-Bahram.csv", rows: rows)
    }
}
