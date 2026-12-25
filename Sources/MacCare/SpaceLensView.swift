import AppKit
import MacCareCore
import SwiftUI

struct SpaceLensView: View {
    @ObservedObject var model: SpaceLensModel

    var body: some View {
        ZStack {
            if model.isScanning {
                scanningView
            } else if model.rootNode != nil {
                resultsView
            } else {
                landingView
            }
        }
        .alert("Move selected items to Trash?", isPresented: $model.showTrashConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Move to Trash", role: .destructive) {
                model.moveSelectedToTrash()
            }
        } message: {
            Text("\(model.selectedNodes.count) item(s), \(ByteFormat.string(from: model.selectedBytes)). You can restore them from Trash.")
        }
        .alert("Delete selected local snapshots?", isPresented: $model.showSnapshotConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                model.deleteSelectedSnapshots()
            }
        } message: {
            Text("\(model.selectedSnapshotIDs.count) Time Machine snapshot(s). This cannot be undone.")
        }
        .onAppear {
            model.refreshVolumes()
            if let path = CommandLine.arguments.dropFirst().first(where: { $0.hasPrefix("/") }) {
                model.startScan(pathOverride: path)
            }
        }
    }

    private var scanTargetName: String {
        if let folder = model.customFolderPath {
            return URL(fileURLWithPath: folder).lastPathComponent
        }
        return model.selectedVolume?.name ?? "disk"
    }

    private var landingView: some View {
        ApolloLandingScreen(onScan: { model.startScan() }) {
            landingContent
        }
    }

    private var landingContent: some View {
        HStack(spacing: 36) {
            Spacer()
            lensHero
            VStack(alignment: .leading, spacing: 18) {
                Text("Khorshid")
                    .font(.system(size: 42, weight: .semibold))
                Text("Space Lens · Visualize what's taking up the most disk space and clean up your storage quickly.")
                    .font(.system(size: 16))
                    .foregroundStyle(MacCareTheme.textSecondary)
                    .frame(maxWidth: 360, alignment: .leading)

                VStack(alignment: .leading, spacing: 12) {
                    featureRow("square.grid.3x3.fill", "Visual Storage Map")
                    featureRow("internaldrive", "Purgeable Space and Real Disk Size")
                    featureRow("clock.arrow.circlepath", "Local Snapshots")
                    featureRow("apple.logo", "Apple Space")
                }
                .padding(.top, 8)

                HStack(spacing: 10) {
                    Picker("Volume", selection: $model.selectedVolumeID) {
                        ForEach(model.volumes.filter { AppSettings.shared.showExternalDrives || $0.isInternal }) { volume in
                            Text(volumeLabel(volume)).tag(volume.id)
                        }
                    }
                    .pickerStyle(.menu)
                    .frame(width: 280)
                    .disabled(model.customFolderPath != nil)

                    ApolloButton(
                        title: model.customFolderPath == nil ? "Choose Folder…" : "Change Folder…",
                        kind: .secondary
                    ) {
                        model.chooseFolder()
                    }
                }
                .padding(.top, 8)

                if let folder = model.customFolderPath {
                    HStack(spacing: 10) {
                        Text(folder)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(MacCareTheme.textSecondary)
                            .lineLimit(1)
                        ApolloButton(title: "Use Volume", kind: .secondary) {
                            model.clearCustomFolder()
                        }
                    }
                }

                if let error = model.errorMessage {
                    Text(error)
                        .foregroundStyle(.red.opacity(0.9))
                        .font(.system(size: 12))
                }
            }
            Spacer()
        }
    }

    private var scanningView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .controlSize(.large)
            Text("Scanning \(scanTargetName)…")
                .font(.system(size: 24, weight: .semibold))
            Text("\(model.progress.filesVisited.formatted()) files · \(ByteFormat.string(from: model.progress.bytesSeen))")
                .foregroundStyle(MacCareTheme.textSecondary)
            Text(model.progress.currentPath)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(MacCareTheme.textSecondary)
                .lineLimit(2)
                .frame(maxWidth: 560)
            ApolloButton(title: "Cancel", kind: .secondary) {
                model.cancelScan()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var resultsView: some View {
        VStack(spacing: 0) {
            resultsHeader
            breadcrumbBar
            HStack(alignment: .top, spacing: 0) {
                categorySidebar
                    .frame(width: 280)
                Divider().overlay(MacCareTheme.hairline)
                if model.pane.isMapPane {
                    listColumn
                        .frame(width: 300)
                        .padding(.leading, 16)
                }
                if model.pane.isMapPane {
                    BubbleMapView(
                        items: model.pane == .map ? model.displayedChildren : (model.focusedNode?.sortedChildren ?? []),
                        selectedPaths: model.selectedPaths,
                        onOpen: { model.focus($0) },
                        onSelect: { model.toggleSelection($0) }
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.trailing, 16)
                } else {
                    insightColumn
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.horizontal, 16)
                }
            }
            .padding(.top, 12)
            actionBar
        }
    }

    private var resultsHeader: some View {
        HStack {
            StartOverButton { model.startOver() }
            .frame(width: 140, alignment: .leading)

            Spacer()
            Text("Khorshid")
                .font(.system(size: 15, weight: .semibold))
            Spacer()

            HStack(spacing: 8) {
                ApolloButton(title: "Export CSV", kind: .secondary) {
                    model.exportCSV()
                }
                Menu {
                    ForEach(SpaceLensPane.allCases) { pane in
                        Button(pane.title) { model.pane = pane }
                    }
                } label: {
                    ApolloButton(title: "Insights", kind: .secondary) {}
                        .allowsHitTesting(false)
                }
            }
            .frame(width: 260, alignment: .trailing)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
    }

    private var breadcrumbBar: some View {
        HStack(spacing: 10) {
            ApolloButton(title: "Back", systemImage: "chevron.left", kind: .secondary, enabled: model.canGoBack) {
                model.goBack()
            }

            ApolloButton(title: "Forward", systemImage: "chevron.right", kind: .secondary, enabled: model.canGoForward) {
                model.goForward()
            }

            Spacer()

            HStack(spacing: 6) {
                ForEach(Array(model.breadcrumbNodes.enumerated()), id: \.element.path) { index, node in
                    if index > 0 {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(MacCareTheme.textSecondary)
                    }
                    Button {
                        model.focus(node)
                    } label: {
                        ApolloHoverRow(
                            selected: index == model.breadcrumbNodes.count - 1 && !model.showingOtherItems,
                            selectedFill: MacCareTheme.accentSoft,
                            hoverFill: MacCareTheme.canvasAlt
                        ) {
                            HStack(spacing: 4) {
                                Image(systemName: index == 0 ? "internaldrive" : "folder.fill")
                                Text(node.name)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                        }
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(index == model.breadcrumbNodes.count - 1 && !model.showingOtherItems ? MacCareTheme.textPrimary : MacCareTheme.textSecondary)
                }
                if model.showingOtherItems {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(MacCareTheme.textSecondary)
                    Text("Other items")
                }
            }

            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(MacCareTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(MacCareTheme.hairline)
        )
        .padding(.horizontal, 16)
    }

    private var categorySidebar: some View {
        ReportCategorySidebar {
            ReportCategoryGroup(
                title: "Space Lens",
                summary: "Visualize disk space and review hidden files or large folders."
            ) {
                paneButton(.map)
                paneButton(.hidden)
                paneButton(.folders)
            }
            ReportCategoryGroup(
                title: "Disk Accounting",
                summary: "Purgeable space is display only. Real size counts hard links and APFS clones once."
            ) {
                paneButton(.purgeable, tint: MacCareTheme.accent)
                paneButton(.realSize, tint: MacCareTheme.accent)
            }
            ReportCategoryGroup(
                title: "Time Machine",
                summary: "Local snapshots stay listed until you confirm a deletion."
            ) {
                paneButton(.snapshots)
            }
            ReportCategoryGroup(
                title: "Apple Space",
                summary: "Apple Intelligence, screen savers, GarageBand, and Apple Loops. Size only."
            ) {
                paneButton(.appleSpace, tint: MacCareTheme.accent)
            }
        }
    }

    private func paneButton(_ pane: SpaceLensPane, tint: Color = MacCareTheme.icon) -> some View {
        ReportCategoryButton(
            title: pane.title,
            detail: paneDetail(pane),
            symbol: pane.symbol,
            tint: tint,
            selected: model.pane == pane
        ) {
            model.pane = pane
        }
    }

    private func paneDetail(_ pane: SpaceLensPane) -> String {
        switch pane {
        case .map:
            return ByteFormat.string(from: model.rootNode?.size ?? 0)
        case .hidden:
            return "\(model.hiddenItems.count) items"
        case .folders:
            return "\(model.largeFolderItems.count) folders"
        case .purgeable:
            return ByteFormat.string(from: model.insights.accounting.purgeableBytes)
        case .realSize:
            return ByteFormat.string(from: model.insights.uniqueScanBytes)
        case .snapshots:
            return "\(model.insights.snapshots.count) snapshots"
        case .appleSpace:
            return ByteFormat.string(from: model.insights.appleSpace.reduce(0) { $0 + $1.size })
        }
    }

    private var insightColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(model.pane.detailTitle)
                .font(.system(size: 22, weight: .semibold))
                .padding(.horizontal, 22)
                .padding(.top, 16)
            Text(model.pane.summary)
                .font(.system(size: 12))
                .foregroundStyle(MacCareTheme.textSecondary)
                .padding(.horizontal, 22)
                .padding(.bottom, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    switch model.pane {
                    case .purgeable:
                        insightRow("Purgeable", ByteFormat.string(from: model.insights.accounting.purgeableBytes), "macOS can reclaim this space. Mehr does not treat it as junk.")
                        insightRow("Available", ByteFormat.string(from: model.insights.accounting.availableBytes), "Space available right now.")
                        insightRow("Available for important use", ByteFormat.string(from: model.insights.accounting.importantAvailableBytes), "Includes purgeable space.")
                    case .realSize:
                        insightRow("Unique scan size", ByteFormat.string(from: model.insights.uniqueScanBytes), "Hard links and APFS clones are counted once.")
                        insightRow("Apparent scan size", ByteFormat.string(from: model.insights.apparentScanBytes), "Adds every file name, including shared copies.")
                        insightRow("Shared storage", ByteFormat.string(from: model.insights.sharedBytes), "The difference between apparent and unique size.")
                        insightRow("Volume used", ByteFormat.string(from: model.insights.accounting.usedBytes), "Used space reported by the volume.")
                    case .snapshots:
                        if model.insights.snapshots.isEmpty {
                            Text("No local Time Machine snapshots were found.")
                                .foregroundStyle(MacCareTheme.textSecondary)
                                .padding(.horizontal, 22)
                        } else {
                            ForEach(model.insights.snapshots) { snapshot in
                                Button {
                                    model.toggleSnapshot(snapshot)
                                } label: {
                                    ApolloHoverRow(selected: model.selectedSnapshotIDs.contains(snapshot.id)) {
                                        HStack {
                                            Image(systemName: model.selectedSnapshotIDs.contains(snapshot.id) ? "checkmark.square.fill" : "square")
                                                .foregroundStyle(MacCareTheme.accent)
                                            Text(snapshot.name)
                                            Spacer()
                                        }
                                        .padding(10)
                                    }
                                }
                                .buttonStyle(.plain)
                                .padding(.horizontal, 12)
                            }
                        }
                    case .appleSpace:
                        if model.insights.appleSpace.isEmpty {
                            Text("No Apple space folders were found.")
                                .foregroundStyle(MacCareTheme.textSecondary)
                                .padding(.horizontal, 22)
                        } else {
                            ForEach(model.insights.appleSpace) { item in
                                insightRow(item.name, ByteFormat.string(from: item.size), item.kind.title)
                                    .filePathMenu(item.path)
                            }
                        }
                    case .map, .hidden, .folders:
                        EmptyView()
                    }
                }
                .padding(.bottom, 12)
            }
        }
        .background(MacCareTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(MacCareTheme.hairline)
        )
    }

    private func insightRow(_ title: String, _ value: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                Text(value)
                    .foregroundStyle(MacCareTheme.textSecondary)
            }
            Text(detail)
                .font(.system(size: 12))
                .foregroundStyle(MacCareTheme.textSecondary)
        }
        .padding(12)
        .background(MacCareTheme.canvas)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .padding(.horizontal, 16)
    }

    private var listColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let focused = model.focusedNode {
                HStack(spacing: 10) {
                    itemIcon(focused, size: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.showingOtherItems ? "Other items" : focused.name)
                            .font(.system(size: 16, weight: .semibold))
                        Text("\(ByteFormat.string(from: focused.apparentSize))  ·  \(focused.fileCount.formatted()) items")
                            .font(.system(size: 11))
                            .foregroundStyle(MacCareTheme.textSecondary)
                    }
                    Spacer()
                }
                .padding(14)
            }

            HStack {
                Text("Select:")
                    .foregroundStyle(MacCareTheme.textSecondary)
                Menu {
                    Button("None") { model.selectNone() }
                    Button("All") { model.selectAllVisible() }
                    Button("Folders") { model.selectVisibleFolders() }
                    Button("Files") { model.selectVisibleFiles() }
                } label: {
                    ApolloButton(
                        title: model.selectedPaths.isEmpty ? "None" : "\(model.selectedPaths.count) selected",
                        kind: .secondary
                    ) {}
                    .allowsHitTesting(false)
                }
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 8)

            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(model.displayedChildren) { node in
                        NodeRow(
                            node: node,
                            selected: model.selectedPaths.contains(node.path),
                            onToggle: { model.toggleSelection(node) },
                            onOpen: { model.focus(node) },
                            onReveal: { model.reveal(node) }
                        )
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
            }
        }
        .background(MacCareTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(MacCareTheme.hairline)
        )
    }

    private var actionBar: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(model.customFolderPath == nil ? (model.selectedVolume?.name ?? "Disk") : (model.rootNode?.name ?? "Folder"))
                    Spacer()
                    Text(diskUsageLabel)
                        .foregroundStyle(MacCareTheme.textSecondary)
                }
                .font(.system(size: 11))
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(MacCareTheme.canvasAlt)
                        Capsule()
                            .fill(MacCareTheme.accent)
                            .frame(width: max(6, proxy.size.width * diskUsageFraction))
                    }
                }
                .frame(height: 6)
            }
            .frame(maxWidth: 280)

            if let status = model.statusMessage {
                Text(status)
                    .font(.system(size: 11))
                    .foregroundStyle(MacCareTheme.textSecondary)
                    .lineLimit(2)
                if status.contains("Full Disk Access") {
                    ApolloButton(title: "Open Settings", kind: .secondary) {
                        model.openFullDiskAccessSettings()
                    }
                }
            }
            if let error = model.errorMessage {
                Text(error)
                    .font(.system(size: 11))
                    .foregroundStyle(.red.opacity(0.9))
            }

            Spacer()

            Text(model.selectedPaths.isEmpty ? "No items selected" : "\(model.selectedPaths.count) selected")
                .foregroundStyle(MacCareTheme.textSecondary)
            Text(ByteFormat.string(from: model.selectedBytes))
                .foregroundStyle(MacCareTheme.textSecondary)

            if model.pane == .snapshots {
                ApolloButton(title: "Delete Snapshots", kind: .primary, enabled: !model.selectedSnapshotIDs.isEmpty) {
                    model.confirmSnapshotDelete()
                }
            } else {
                ApolloButton(title: "Review and Remove", kind: .primary, enabled: !model.selectedNodes.isEmpty && model.pane.isMapPane) {
                    model.confirmTrash()
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(MacCareTheme.canvasAlt)
    }

    private var diskUsageLabel: String {
        if let volume = model.selectedVolume, model.customFolderPath == nil {
            return "\(ByteFormat.string(from: volume.usedBytes)) of \(ByteFormat.string(from: volume.totalBytes)) used"
        }
        return ByteFormat.string(from: model.rootNode?.size ?? 0)
    }

    private var diskUsageFraction: CGFloat {
        if let volume = model.selectedVolume, model.customFolderPath == nil, volume.totalBytes > 0 {
            return CGFloat(volume.usedBytes) / CGFloat(volume.totalBytes)
        }
        return 0.35
    }

    @ViewBuilder
    private func itemIcon(_ node: DiskNode, size: CGFloat) -> some View {
        if node.name.hasSuffix(".app") || node.isPackage {
            Image(nsImage: NSWorkspace.shared.icon(forFile: node.path))
                .resizable()
                .frame(width: size, height: size)
        } else {
            Image(systemName: node.isDirectory ? "folder.fill" : "doc.fill")
                .font(.system(size: size * 0.7))
                .foregroundStyle(MacCareTheme.icon)
                .frame(width: size, height: size)
        }
    }

    private var lensHero: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 48, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.78, green: 0.88, blue: 0.90),
                            Color(red: 0.62, green: 0.76, blue: 0.80)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 250, height: 250)
                .shadow(color: Color.black.opacity(0.08), radius: 18)

            Circle()
                .stroke(Color.white.opacity(0.95), lineWidth: 16)
                .frame(width: 92, height: 92)
            Circle()
                .fill(Color.white.opacity(0.45))
                .frame(width: 54, height: 54)
            Circle()
                .fill(MacCareTheme.accent.opacity(0.85))
                .frame(width: 18, height: 18)
                .offset(x: 58, y: 48)
        }
    }

    private func featureRow(_ symbol: String, _ title: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(MacCareTheme.accent)
                .frame(width: 18)
            Text(title)
                .font(.system(size: 15, weight: .medium))
        }
    }

    private func volumeLabel(_ volume: VolumeInfo) -> String {
        "\(volume.name)  ·  \(ByteFormat.string(from: volume.availableBytes)) free"
    }
}

struct NodeRow: View {
    let node: DiskNode
    let selected: Bool
    let onToggle: () -> Void
    let onOpen: () -> Void
    let onReveal: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            if DiskDisplay.isSynthetic(node) {
                Image(systemName: "chevron.right")
                    .foregroundStyle(MacCareTheme.textSecondary)
                    .frame(width: 16)
            } else {
                Button(action: onToggle) {
                    Image(systemName: selected ? "checkmark.square.fill" : "square")
                        .foregroundStyle(selected ? MacCareTheme.accent : MacCareTheme.textSecondary)
                }
                .buttonStyle(.plain)
            }

            rowIcon
                .frame(width: 18, height: 18)

            Text(node.name)
                .lineLimit(1)
            Spacer()
            if node.sharedStorage {
                Text("Shared")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(MacCareTheme.accent)
            }
            Text(ByteFormat.string(from: node.apparentSize))
                .foregroundStyle(MacCareTheme.textSecondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(selected ? MacCareTheme.rowHover : (hovering ? MacCareTheme.canvasAlt : Color.clear))
        )
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .contentShape(Rectangle())
        .apolloPointer()
        .onHover { hovering = $0 }
        .onTapGesture {
            if node.isDirectory || DiskDisplay.isSynthetic(node) {
                onOpen()
            } else {
                onToggle()
            }
        }
        .contextMenu {
            if !DiskDisplay.isSynthetic(node) {
                Button("Copy Path") { FileActions.copyPath(node.path) }
                Button("Reveal in Finder") { onReveal() }
            }
            if node.isDirectory {
                Button("Open") { onOpen() }
            }
            if !DiskDisplay.isSynthetic(node) {
                Button(selected ? "Deselect" : "Select") { onToggle() }
            }
        }
        .help(node.path)
    }

    @ViewBuilder
    private var rowIcon: some View {
        if DiskDisplay.isSynthetic(node) {
            Image(systemName: "ellipsis.circle.fill")
                .foregroundStyle(MacCareTheme.icon)
        } else if node.name.hasSuffix(".app") || node.isPackage {
            Image(nsImage: NSWorkspace.shared.icon(forFile: node.path))
                .resizable()
        } else {
            Image(systemName: node.isDirectory ? "folder.fill" : "doc.fill")
                .foregroundStyle(MacCareTheme.icon)
        }
    }
}
