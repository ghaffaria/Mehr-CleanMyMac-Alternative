import Foundation
import MacCareCore
import SwiftUI

enum HestiaPhase {
    case landing
    case scanning
    case summary
    case manager
    case cleaning
    case finished
}

@MainActor
final class HestiaModel: ObservableObject {
    @Published var phase: HestiaPhase = .landing
    @Published var progress = ScanProgress()
    @Published var result = JunkScanResult()
    @Published var selectedCategory: JunkCategory = .userCache
    @Published var selectedPaths: Set<String> = []
    @Published var searchText = ""
    @Published var sortBySize = true
    @Published var errorMessage: String?
    @Published var showCleanConfirm = false
    @Published var showModelWarning = false
    @Published var showTrashWarning = false
    @Published var cleanedBytes: Int64 = 0
    @Published var log: [CleanupLogEntry] = []
    @Published var showLog = false
    @Published var cleaningLabel = ""

    let home: URL
    private var scanner: JunkScanner?
    private var scanTask: Task<Void, Never>?
    private var cleanTask: Task<Void, Never>?

    init(home: URL = URL(fileURLWithPath: NSHomeDirectory())) {
        self.home = home
    }

    var selectedItems: [JunkItem] {
        result.items.filter { selectedPaths.contains($0.id) }
    }

    var selectedBytes: Int64 {
        selectedItems.reduce(0) { $0 + $1.size }
    }

    var visibleItems: [JunkItem] {
        var items = result.items(in: selectedCategory)
        if !searchText.isEmpty {
            items = items.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
        }
        if sortBySize {
            items.sort { $0.size > $1.size }
        } else {
            items.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
        return items
    }

    var failedCount: Int {
        log.filter { !$0.succeeded }.count
    }

    func startScan() {
        scanTask?.cancel()
        scanner = JunkScanner(options: AppSettings.shared.junkScanOptions)
        phase = .scanning
        errorMessage = nil
        progress = ScanProgress()
        selectedPaths = []
        result = JunkScanResult()
        log = []
        showLog = false

        let scanner = self.scanner
        let home = self.home
        scanTask = Task { [weak self] in
            guard let self, let scanner else { return }
            do {
                let scanned = try await scanner.scan(home: home) { progress in
                    Task { @MainActor in
                        self.progress = progress
                    }
                }
                if Task.isCancelled { return }
                self.result = scanned
                ActivityStore.shared.record(
                    ActivityEvent(
                        module: .anahita,
                        kind: .scan,
                        category: .systemJunk,
                        title: "Cleanup scan",
                        itemCount: scanned.items.count,
                        bytes: scanned.totalSize,
                        savedSeconds: ActivityTimeEstimate.seconds(kind: .scan, itemCount: 1),
                        detail: "Found cleanup candidates"
                    )
                )
                self.phase = .summary
                if let first = JunkCategory.allCases.first(where: { !scanned.items(in: $0).isEmpty }) {
                    self.selectedCategory = first
                }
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
        result = JunkScanResult()
        selectedPaths = []
        log = []
        showLog = false
        cleanedBytes = 0
    }

    func openManager(category: JunkCategory? = nil, selectFound: Bool = false) {
        if let category {
            selectedCategory = category
        } else if let first = JunkCategory.allCases.first(where: { !result.items(in: $0).isEmpty }) {
            selectedCategory = first
        }
        if selectFound {
            selectedPaths = Set(result.items.map(\.id))
        }
        phase = .manager
    }

    func toggle(_ item: JunkItem) {
        if selectedPaths.contains(item.id) {
            selectedPaths.remove(item.id)
        } else {
            selectedPaths.insert(item.id)
        }
    }

    func selectAllVisible() {
        selectedPaths.formUnion(visibleItems.filter { !$0.reviewRequired }.map(\.id))
    }

    func selectNoneVisible() {
        selectedPaths.subtract(visibleItems.map(\.id))
    }

    func requestClean() {
        guard !selectedItems.isEmpty else { return }
        if selectedItems.contains(where: { $0.category == .trashBins }) {
            showTrashWarning = true
        } else if selectedItems.contains(where: { $0.category == .localModels || $0.reviewRequired }) {
            showModelWarning = true
        } else {
            showCleanConfirm = true
        }
    }

    func confirmTrashWarning() {
        showTrashWarning = false
        showCleanConfirm = true
    }

    func confirmModelWarning() {
        showModelWarning = false
        showCleanConfirm = true
    }

    func cleanSelected() {
        let items = selectedItems
        guard !items.isEmpty else { return }
        phase = .cleaning
        cleanedBytes = 0
        log = []
        let home = self.home

        cleanTask = Task { [weak self] in
            guard let self else { return }
            var entries: [CleanupLogEntry] = []
            var cleaned: Int64 = 0
            var receiptItems: [ReceiptItem] = []
            for item in items {
                if Task.isCancelled { break }
                self.cleaningLabel = item.name
                do {
                    receiptItems.append(contentsOf: try JunkTrashService.moveToTrash(item, home: home))
                    cleaned += item.size
                    let message = item.category == .trashBins ? "Removed from Trash" : "Moved to Trash"
                    entries.append(CleanupLogEntry(name: item.name, path: item.path, size: item.size, succeeded: true, message: message))
                } catch {
                    entries.append(CleanupLogEntry(name: item.name, path: item.path, size: item.size, succeeded: false, message: error.localizedDescription))
                }
                self.cleanedBytes = cleaned
                self.log = entries
            }
            let removed = Set(entries.filter(\.succeeded).map(\.path))
            if cleaned > 0 {
                ActivityStore.shared.record(
                    ActivityEvent(
                        module: .anahita,
                        kind: .cleanup,
                        category: .systemJunk,
                        title: "Cleanup",
                        itemCount: removed.count,
                        bytes: cleaned,
                        savedSeconds: ActivityTimeEstimate.seconds(kind: .cleanup, itemCount: removed.count),
                        detail: "Moved junk files to Trash"
                    )
                )
            }
            if !receiptItems.isEmpty {
                ReceiptStore.shared.record(
                    CleanupReceipt(module: .anahita, title: "Cleanup receipt", items: receiptItems)
                )
            }
            self.result.items.removeAll { removed.contains($0.path) }
            self.selectedPaths.subtract(removed)
            self.phase = .finished
        }
    }

    func stopCleaning() {
        cleanTask?.cancel()
    }

    func exportCSV() {
        var rows = [["Name", "Group", "Category", "Size Bytes", "Size", "Path", "Detail", "Review Required"]]
        for item in result.items {
            rows.append([
                item.name,
                item.category.group.title,
                item.category.title,
                String(item.size),
                ByteFormat.string(from: item.size),
                item.path,
                item.detail.replacingOccurrences(of: "\n", with: " | "),
                item.reviewRequired ? "Yes" : "No"
            ])
        }
        FileActions.exportCSV(suggestedName: "Mehr-Anahita.csv", rows: rows)
    }
}
