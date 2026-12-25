import AppKit
import Foundation
import MacCareCore
import SwiftUI

enum SpaceLensPane: String, CaseIterable, Identifiable {
    case map
    case hidden
    case folders
    case purgeable
    case realSize
    case snapshots
    case appleSpace

    var id: String { rawValue }

    var title: String {
        switch self {
        case .map: return "Storage Map"
        case .hidden: return "Hidden Files"
        case .folders: return "Large Folders"
        case .purgeable: return "Purgeable Space"
        case .realSize: return "Real Disk Size"
        case .snapshots: return "Local Snapshots"
        case .appleSpace: return "Apple Space"
        }
    }

    var detailTitle: String {
        switch self {
        case .map: return "Visual Storage Map"
        case .hidden: return "Hidden Files Uncovered"
        case .folders: return "Large Folders Overview"
        case .purgeable: return "Purgeable Space"
        case .realSize: return "Real Disk Size"
        case .snapshots: return "Time Machine Snapshots"
        case .appleSpace: return "Apple Space"
        }
    }

    var summary: String {
        switch self {
        case .map: return "Browse folders and files on the visual storage map."
        case .hidden: return "Hidden files and folders that take disk space."
        case .folders: return "The largest folders found in this scan."
        case .purgeable: return "Space macOS can reclaim. This is shown for information only."
        case .realSize: return "Scan totals after hard links and APFS clones are counted once."
        case .snapshots: return "Local Time Machine snapshots. Deletion needs confirmation."
        case .appleSpace: return "Apple Intelligence, screen savers, GarageBand, and Apple Loops. Size only."
        }
    }

    var symbol: String {
        switch self {
        case .map: return "square.grid.3x3.fill"
        case .hidden: return "eye.fill"
        case .folders: return "folder.fill"
        case .purgeable: return "internaldrive"
        case .realSize: return "chart.bar.doc.horizontal"
        case .snapshots: return "clock.arrow.circlepath"
        case .appleSpace: return "apple.logo"
        }
    }

    var isMapPane: Bool {
        switch self {
        case .map, .hidden, .folders: return true
        case .purgeable, .realSize, .snapshots, .appleSpace: return false
        }
    }
}

@MainActor
final class SpaceLensModel: ObservableObject {
    @Published var volumes: [VolumeInfo] = []
    @Published var selectedVolumeID: String = ""
    @Published var customFolderPath: String?
    @Published var pane: SpaceLensPane = .map
    @Published var isScanning = false
    @Published var progress = ScanProgress()
    @Published var rootNode: DiskNode?
    @Published var focusPath: String = ""
    @Published var showingOtherItems = false
    @Published var history: [String] = []
    @Published var historyIndex = -1
    @Published var selectedPaths: Set<String> = []
    @Published var errorMessage: String?
    @Published var statusMessage: String?
    @Published var showTrashConfirm = false
    @Published var showSnapshotConfirm = false
    @Published var insights = SpaceLensInsights(
        accounting: VolumeAccounting(totalBytes: 0, availableBytes: 0, importantAvailableBytes: 0, purgeableBytes: 0)
    )
    @Published var selectedSnapshotIDs: Set<String> = []
    @Published var hiddenItems: [DiskNode] = []
    @Published var largeFolderItems: [DiskNode] = []

    let home: URL
    private var scanner: DiskScanner?
    private var scanTask: Task<Void, Never>?

    var systemHome: Bool {
        home.standardizedFileURL.path == URL(fileURLWithPath: NSHomeDirectory()).standardizedFileURL.path
    }

    var selectedVolume: VolumeInfo? {
        volumes.first { $0.id == selectedVolumeID } ?? volumes.first
    }

    var focusedNode: DiskNode? {
        guard let rootNode else { return nil }
        if focusPath.isEmpty {
            return rootNode
        }
        return rootNode.node(at: focusPath) ?? rootNode
    }

    var selectedNodes: [DiskNode] {
        guard let rootNode else { return [] }
        return selectedPaths.compactMap { rootNode.node(at: $0) }
    }

    var selectedBytes: Int64 {
        selectedNodes.reduce(0) { $0 + $1.size }
    }

    var canGoBack: Bool {
        showingOtherItems || historyIndex > 0
    }

    var canGoForward: Bool {
        historyIndex >= 0 && historyIndex < history.count - 1
    }

    var displayedChildren: [DiskNode] {
        guard let focusedNode else { return [] }
        switch pane {
        case .map:
            return DiskDisplay.groupedChildren(of: focusedNode, showingOtherItems: showingOtherItems)
        case .hidden:
            return hiddenItems
        case .folders:
            return largeFolderItems
        case .purgeable, .realSize, .snapshots, .appleSpace:
            return []
        }
    }

    var breadcrumbNodes: [DiskNode] {
        guard let rootNode else { return [] }
        var nodes: [DiskNode] = [rootNode]
        guard let focusedNode, focusedNode.path != rootNode.path else {
            return nodes
        }

        var current = focusedNode.path
        var stack: [DiskNode] = []
        while current != rootNode.path && current != "/" {
            if let node = rootNode.node(at: current) {
                stack.append(node)
            }
            current = URL(fileURLWithPath: current).deletingLastPathComponent().path
        }
        nodes.append(contentsOf: stack.reversed())
        return nodes
    }

    init(home: URL = URL(fileURLWithPath: NSHomeDirectory())) {
        self.home = home
        refreshVolumes()
    }

    func refreshVolumes() {
        volumes = VolumeService.mountedVolumes()
        if selectedVolumeID.isEmpty || !volumes.contains(where: { $0.id == selectedVolumeID }) {
            selectedVolumeID = volumes.first?.id ?? ""
        }
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Scan Folder"
        if panel.runModal() == .OK, let url = panel.url {
            customFolderPath = url.path
        }
    }

    func clearCustomFolder() {
        customFolderPath = nil
    }

    func startScan(pathOverride: String? = nil) {
        if let pathOverride {
            customFolderPath = pathOverride
        }

        let roots: [URL]
        let displayName: String
        let displayPath: String

        if let customFolderPath {
            roots = [URL(fileURLWithPath: customFolderPath)]
            displayName = URL(fileURLWithPath: customFolderPath).lastPathComponent
            displayPath = customFolderPath
        } else if let volume = selectedVolume {
            roots = volume.scanRoots.map { URL(fileURLWithPath: $0) }
            displayName = volume.name
            displayPath = volume.path
        } else {
            return
        }

        scanTask?.cancel()
        scanner = DiskScanner(options: AppSettings.shared.diskScanOptions)
        isScanning = true
        errorMessage = nil
        statusMessage = nil
        progress = ScanProgress()
        selectedPaths = []
        rootNode = nil
        focusPath = ""
        showingOtherItems = false
        history = []
        historyIndex = -1
        pane = .map

        let scanner = self.scanner
        scanTask = Task { [weak self] in
            guard let self, let scanner else { return }
            do {
                let result = try await scanner.scan(
                    roots: roots,
                    displayName: displayName,
                    displayPath: displayPath
                ) { progress in
                    Task { @MainActor in
                        self.progress = progress
                    }
                }
                if Task.isCancelled { return }
                self.rootNode = result
                ActivityStore.shared.record(
                    ActivityEvent(
                        module: .khorshid,
                        kind: .scan,
                        category: .spaceLens,
                        title: "Space Lens scan",
                        itemCount: result.fileCount,
                        bytes: result.size,
                        savedSeconds: ActivityTimeEstimate.seconds(kind: .scan, itemCount: 1),
                        detail: result.path
                    )
                )
                self.focusPath = result.path
                self.history = [result.path]
                self.historyIndex = 0
                self.showingOtherItems = false
                self.refreshInsights(for: result)
                await self.refreshReportLists(for: result)
                self.isScanning = false
                if result.skippedCount > 0 {
                    self.statusMessage = "Scan finished. \(result.skippedCount) locations were skipped because macOS denied access. Grant Full Disk Access for a complete map."
                }
            } catch is CancellationError {
                self.isScanning = false
            } catch ScanError.cancelled {
                self.isScanning = false
            } catch {
                self.isScanning = false
                self.errorMessage = error.localizedDescription
            }
        }
    }

    func cancelScan() {
        scanTask?.cancel()
        Task {
            await scanner?.cancel()
        }
        isScanning = false
    }

    func startOver() {
        cancelScan()
        rootNode = nil
        focusPath = ""
        showingOtherItems = false
        history = []
        historyIndex = -1
        selectedPaths = []
        selectedSnapshotIDs = []
        hiddenItems = []
        largeFolderItems = []
        statusMessage = nil
        errorMessage = nil
        pane = .map
    }

    func focus(_ node: DiskNode) {
        if DiskDisplay.isSynthetic(node) {
            showingOtherItems = true
            pane = .map
            return
        }
        guard node.isDirectory else { return }
        showingOtherItems = false
        pane = .map
        if historyIndex < history.count - 1 {
            history = Array(history.prefix(historyIndex + 1))
        }
        if history.last != node.path {
            history.append(node.path)
        }
        historyIndex = history.count - 1
        focusPath = node.path
    }

    func goBack() {
        if showingOtherItems {
            showingOtherItems = false
            return
        }
        guard canGoBack else { return }
        historyIndex -= 1
        focusPath = history[historyIndex]
        showingOtherItems = false
    }

    func goForward() {
        guard canGoForward else { return }
        historyIndex += 1
        focusPath = history[historyIndex]
        showingOtherItems = false
    }

    func focusParent() {
        goBack()
    }

    func selectNone() {
        selectedPaths = []
    }

    func selectAllVisible() {
        selectedPaths = Set(displayedChildren.filter { !DiskDisplay.isSynthetic($0) && TrashService.canTrash($0) }.map(\.path))
    }

    func selectVisibleFolders() {
        selectedPaths = Set(displayedChildren.filter { $0.isDirectory && !DiskDisplay.isSynthetic($0) && TrashService.canTrash($0) }.map(\.path))
    }

    func selectVisibleFiles() {
        selectedPaths = Set(displayedChildren.filter { !$0.isDirectory && TrashService.canTrash($0) }.map(\.path))
    }

    func toggleSelection(_ node: DiskNode) {
        if selectedPaths.contains(node.path) {
            selectedPaths.remove(node.path)
        } else {
            selectedPaths.insert(node.path)
        }
    }

    func reveal(_ node: DiskNode) {
        FileActions.revealInFinder(node.path)
    }

    func exportCSV() {
        guard let rootNode else { return }
        var rows = [["Name", "Path", "Type", "Size Bytes", "Size", "Hidden", "Apparent Bytes", "Shared Storage"]]
        for node in rootNode.flattened() where !DiskDisplay.isSynthetic(node) && node.path != rootNode.path {
            rows.append([
                node.name,
                node.path,
                node.isDirectory ? "Folder" : "File",
                String(node.size),
                ByteFormat.string(from: node.size),
                node.isHidden ? "Yes" : "No",
                String(node.apparentSize),
                node.sharedStorage ? "Yes" : "No"
            ])
        }
        for snapshot in insights.snapshots {
            rows.append([snapshot.name, snapshot.name, "Snapshot", "0", "0", "No", "0", "No"])
        }
        for item in insights.appleSpace {
            rows.append([item.name, item.path, item.kind.title, String(item.size), ByteFormat.string(from: item.size), "No", String(item.size), "No"])
        }
        FileActions.exportCSV(suggestedName: "Mehr-Khorshid.csv", rows: rows)
    }

    func openFullDiskAccessSettings() {
        let candidates = [
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_AllFiles",
            "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
        ]
        for candidate in candidates {
            if let url = URL(string: candidate), NSWorkspace.shared.open(url) {
                return
            }
        }
    }

    func confirmTrash() {
        showTrashConfirm = true
    }

    func moveSelectedToTrash() {
        guard var rootNode else { return }
        var removed: Set<String> = []
        var failures: [String] = []

        var removedBytes: Int64 = 0
        var receiptItems: [ReceiptItem] = []
        for node in selectedNodes {
            do {
                receiptItems.append(try TrashService.moveToTrash(node))
                removed.insert(node.path)
                removedBytes += node.size
            } catch {
                failures.append(error.localizedDescription)
            }
        }
        if !removed.isEmpty {
            ActivityStore.shared.record(
                ActivityEvent(
                    module: .khorshid,
                    kind: .cleanup,
                    category: .personalFiles,
                    title: "Space Lens cleanup",
                    itemCount: removed.count,
                    bytes: removedBytes,
                    savedSeconds: ActivityTimeEstimate.seconds(kind: .cleanup, itemCount: removed.count),
                    detail: "Moved selected Space Lens items to Trash"
                )
            )
            ReceiptStore.shared.record(
                CleanupReceipt(module: .khorshid, title: "Space Lens receipt", items: receiptItems)
            )
        }

        if !removed.isEmpty {
            rootNode = rootNode.removing(paths: removed)
            self.rootNode = rootNode
            selectedPaths.subtract(removed)
            Task { await self.refreshReportLists(for: rootNode) }
            if rootNode.node(at: focusPath) == nil {
                focusPath = rootNode.path
            }
        }

        if failures.isEmpty {
            statusMessage = "Moved \(removed.count) item(s) to Trash."
        } else {
            errorMessage = failures.joined(separator: "\n")
        }
    }

    func toggleSnapshot(_ snapshot: LocalSnapshot) {
        if selectedSnapshotIDs.contains(snapshot.id) {
            selectedSnapshotIDs.remove(snapshot.id)
        } else {
            selectedSnapshotIDs.insert(snapshot.id)
        }
    }

    func confirmSnapshotDelete() {
        guard !selectedSnapshotIDs.isEmpty else { return }
        showSnapshotConfirm = true
    }

    func deleteSelectedSnapshots() {
        let selected = insights.snapshots.filter { selectedSnapshotIDs.contains($0.id) }
        var failures: [String] = []
        var deleted = 0
        for snapshot in selected {
            do {
                try SpaceInsightsService.deleteLocalSnapshot(snapshot, home: home, systemHome: systemHome)
                deleted += 1
            } catch {
                failures.append(error.localizedDescription)
            }
        }
        if let rootNode {
            refreshInsights(for: rootNode)
        }
        selectedSnapshotIDs = []
        if failures.isEmpty {
            statusMessage = "Deleted \(deleted) local snapshot(s)."
        } else {
            errorMessage = failures.joined(separator: "\n")
        }
    }

    private func refreshInsights(for root: DiskNode) {
        let volumePath = customFolderPath ?? selectedVolume?.path ?? home.path
        insights = SpaceLensInsights(
            accounting: SpaceInsightsService.volumeAccounting(for: volumePath == "/" ? "/System/Volumes/Data" : volumePath),
            snapshots: SpaceInsightsService.listLocalSnapshots(home: home, systemHome: systemHome),
            appleSpace: SpaceInsightsService.appleSpace(home: home, systemHome: systemHome),
            apparentScanBytes: root.apparentSize,
            uniqueScanBytes: root.size
        )
    }

    private func refreshReportLists(for root: DiskNode) async {
        let lists = await Task.detached(priority: .userInitiated) {
            (DiskInsights.hiddenItems(in: root), DiskInsights.largeFolders(in: root))
        }.value
        hiddenItems = lists.0
        largeFolderItems = lists.1
    }
}
