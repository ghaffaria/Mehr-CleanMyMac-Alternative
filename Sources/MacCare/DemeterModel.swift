import Foundation
import MacCareCore
import SwiftUI

enum DemeterPhase {
    case landing
    case scanning
    case summary
    case manager
    case cleaning
}

enum DemeterSection: String, CaseIterable, Identifiable {
    case large
    case old
    case duplicates
    case downloads
    case similar
    case backups

    var id: String { rawValue }

    var title: String {
        switch self {
        case .large: return "Large Files"
        case .old: return "Old Files"
        case .duplicates: return "Duplicates"
        case .downloads: return "Downloads"
        case .similar: return "Similar Images"
        case .backups: return "Device Backups"
        }
    }

    var summary: String {
        switch self {
        case .large: return "Files larger than the scan threshold."
        case .old: return "Files that have not been used recently."
        case .duplicates: return "Files with the same content."
        case .downloads: return "Installers, archives, and incomplete downloads."
        case .similar: return "Photos that look alike. Nothing is removed automatically."
        case .backups: return "Local iPhone and iPad backups for manual review."
        }
    }

    var symbol: String {
        switch self {
        case .large: return "externaldrive.fill"
        case .old: return "clock.fill"
        case .duplicates: return "plus.square.on.square"
        case .downloads: return "arrow.down.circle.fill"
        case .similar: return "photo.on.rectangle"
        case .backups: return "iphone"
        }
    }

    var kind: ClutterKind {
        switch self {
        case .large: return .large
        case .old: return .old
        case .duplicates: return .duplicate
        case .downloads: return .downloads
        case .similar: return .similar
        case .backups: return .backups
        }
    }
}

@MainActor
final class DemeterModel: ObservableObject {
    @Published var phase: DemeterPhase = .landing
    @Published var progress = ScanProgress()
    @Published var result = ClutterScanResult()
    @Published var section: DemeterSection = .large
    @Published var selectedPaths: Set<String> = []
    @Published var searchText = ""
    @Published var sortBySize = true
    @Published var errorMessage: String?
    @Published var statusMessage: String?
    @Published var showRemoveConfirm = false
    @Published var failedCount = 0

    let home: URL
    private let options: ClutterScanOptions
    private var scanner: ClutterScanner?
    private var scanTask: Task<Void, Never>?
    private var cleanTask: Task<Void, Never>?

    init(home: URL = URL(fileURLWithPath: NSHomeDirectory())) {
        self.home = home
        if home.path == NSHomeDirectory() {
            options = ClutterScanOptions(home: home)
        } else {
            options = ClutterScanOptions(
                home: home,
                roots: [
                    home.appendingPathComponent("Downloads"),
                    home.appendingPathComponent("Desktop"),
                    home.appendingPathComponent("Documents")
                ],
                pictureRoots: [home.appendingPathComponent("Pictures")],
                backupRoot: home.appendingPathComponent("Library/Application Support/MobileSync/Backup"),
                largeFileMinimum: 4_000,
                oldFileMinimum: 1_000,
                oldFileAge: 60 * 60 * 24 * 30,
                duplicateMinimum: 1_000,
                similarImageMinimum: 200
            )
        }
    }

    var visibleItems: [ClutterItem] {
        var items = result.items(of: section.kind)
        if !searchText.isEmpty {
            items = items.filter {
                $0.name.localizedCaseInsensitiveContains(searchText)
                    || $0.detail.localizedCaseInsensitiveContains(searchText)
            }
        }
        if sortBySize {
            items.sort { $0.size > $1.size }
        } else {
            items.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
        return items
    }

    var selectedItems: [ClutterItem] {
        result.items.filter { selectedPaths.contains($0.path) }
    }

    var selectedBytes: Int64 {
        Dictionary(grouping: selectedItems, by: \.path).values.compactMap(\.first).reduce(0) { $0 + $1.size }
    }

    var selectedCount: Int {
        Set(selectedItems.map(\.path)).count
    }

    var removeConfirmMessage: String {
        var parts = [
            "\(selectedCount) item(s), \(ByteFormat.string(from: selectedBytes)). You can restore them from Trash."
        ]
        if selectedItems.contains(where: { $0.kind == .backups }) {
            parts.append("Device backups can be restored only while they stay in Trash or on this Mac.")
        }
        if selectedItems.contains(where: { $0.kind == .similar }) {
            parts.append("Similar images are personal photos. Review each one before moving it to Trash.")
        }
        if selectedItems.contains(where: \.isHardLink) {
            parts.append("Some selected files are hard links. Removing one name may not free disk space.")
        }
        if selectedItems.contains(where: \.isCloud) {
            parts.append("Some selected files are stored in the cloud.")
        }
        return parts.joined(separator: " ")
    }

    func startScan() {
        scanTask?.cancel()
        scanner = ClutterScanner()
        phase = .scanning
        errorMessage = nil
        statusMessage = nil
        progress = ScanProgress()
        selectedPaths = []
        result = ClutterScanResult()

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
                        module: .zamyad,
                        kind: .scan,
                        category: .personalFiles,
                        title: "Clutter scan",
                        itemCount: scanned.items.count,
                        bytes: scanned.items.reduce(0) { $0 + $1.size },
                        savedSeconds: ActivityTimeEstimate.seconds(kind: .scan, itemCount: 1),
                        detail: "Found large, old, duplicate, download, similar image, and backup items"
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
        result = ClutterScanResult()
        selectedPaths = []
        statusMessage = nil
        failedCount = 0
    }

    func openManager(_ section: DemeterSection = .large) {
        self.section = section
        phase = .manager
    }

    func toggle(_ item: ClutterItem) {
        if selectedPaths.contains(item.path) {
            selectedPaths.remove(item.path)
        } else {
            selectedPaths.insert(item.path)
        }
    }

    func selectAllVisible() {
        selectedPaths.formUnion(visibleItems.map(\.path))
    }

    func selectNoneVisible() {
        selectedPaths.subtract(visibleItems.map(\.path))
    }

    func selectDuplicateExtras() {
        selectExtras(of: .duplicate)
    }

    func selectSimilarExtras() {
        selectExtras(of: .similar)
    }

    func requestRemove() {
        guard selectedCount > 0 else { return }
        showRemoveConfirm = true
    }

    func removeSelected() {
        let items = Dictionary(grouping: selectedItems, by: \.path).values.compactMap(\.first)
        phase = .cleaning
        failedCount = 0
        let home = self.home

        cleanTask = Task { [weak self] in
            guard let self else { return }
            var cleaned: Int64 = 0
            var failed = 0
            var removed: Set<String> = []
            var errors: [String] = []
            var receiptItems: [ReceiptItem] = []
            for item in items {
                do {
                    receiptItems.append(try ClutterTrashService.moveToTrash(item, home: home))
                    cleaned += item.size
                    removed.insert(item.path)
                } catch {
                    failed += 1
                    errors.append("\(item.name): \(error.localizedDescription)")
                }
            }
            if cleaned > 0 {
                let duplicateBytes = items.filter { removed.contains($0.path) && $0.kind == .duplicate }.reduce(Int64(0)) { $0 + $1.size }
                ActivityStore.shared.record(
                    ActivityEvent(
                        module: .zamyad,
                        kind: .cleanup,
                        category: duplicateBytes > 0 && duplicateBytes == cleaned ? .duplicates : .personalFiles,
                        title: "Clutter cleanup",
                        itemCount: removed.count,
                        bytes: cleaned,
                        savedSeconds: ActivityTimeEstimate.seconds(kind: .cleanup, itemCount: removed.count),
                        detail: "Moved clutter files to Trash"
                    )
                )
            }
            if !receiptItems.isEmpty {
                ReceiptStore.shared.record(
                    CleanupReceipt(module: .zamyad, title: "Clutter receipt", items: receiptItems)
                )
            }
            self.result.items.removeAll { removed.contains($0.path) }
            self.selectedPaths.subtract(removed)
            self.failedCount = failed
            self.statusMessage = failed == 0
                ? "\(ByteFormat.string(from: cleaned)) moved to Trash."
                : errors.prefix(3).joined(separator: "\n")
            self.phase = .summary
        }
    }

    func exportCSV() {
        var rows = [[
            "Name", "Kind", "Size Bytes", "Size", "Path", "Last Used", "Group",
            "Detail", "Keep Recommended", "Hard Link", "Cloud"
        ]]
        for item in result.items {
            rows.append([
                item.name,
                item.kind.rawValue,
                String(item.size),
                ByteFormat.string(from: item.size),
                item.path,
                item.modified?.formatted(date: .abbreviated, time: .omitted) ?? "",
                item.groupID,
                item.detail,
                item.keepRecommended ? "yes" : "no",
                item.isHardLink ? "yes" : "no",
                item.isCloud ? "yes" : "no"
            ])
        }
        FileActions.exportCSV(suggestedName: "Mehr-Zamyad.csv", rows: rows)
    }

    private func selectExtras(of kind: ClutterKind) {
        let groups = Dictionary(grouping: result.items(of: kind), by: \.groupID)
        for (_, files) in groups {
            let keeper = files.first(where: \.keepRecommended)
                ?? files.sorted { ($0.modified ?? .distantPast) > ($1.modified ?? .distantPast) }.first
            for extra in files where extra.path != keeper?.path {
                selectedPaths.insert(extra.path)
            }
        }
    }
}
