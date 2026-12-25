import MacCareCore
import SwiftUI

struct PrometheusView: View {
    @ObservedObject var model: PrometheusModel

    var body: some View {
        ZStack {
            switch model.phase {
            case .landing:
                landingView
            case .scanning:
                scanningView
            case .summary:
                summaryView
            case .manager:
                managerView
            case .cleaning:
                cleaningView
            case .finished:
                finishedView
            }
        }
        .alert("Move selected items to Trash?", isPresented: $model.showRemoveConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) {
                model.removeSelected()
            }
        } message: {
            Text(removeConfirmMessage)
        }
    }

    private var landingView: some View {
        ApolloLandingScreen(onScan: { model.startScan() }) {
            HStack(spacing: 36) {
                Spacer()
                prometheusHero
                VStack(alignment: .leading, spacing: 16) {
                    Text("Jamshid")
                        .font(.system(size: 40, weight: .semibold))
                    Text("Applications · Review every Jamshid section before anything moves to Trash.")
                        .foregroundStyle(MacCareTheme.textSecondary)
                        .frame(maxWidth: 460, alignment: .leading)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 10) {
                        featureRow("trash", "App Uninstaller")
                        featureRow("doc.on.doc", "Related Files Review")
                        featureRow("shippingbox", "App Leftovers")
                        featureRow("clock", "Unused Applications")
                        featureRow("exclamationmark.triangle", "Suspicious Applications")
                        featureRow("bag", "App Store Applications")
                        featureRow("square.grid.2x2", "Other Applications")
                        featureRow("opticaldisc", "Installation Files")
                        featureRow("arrow.triangle.2.circlepath", "App Updater")
                    }
                    .frame(maxWidth: 460, alignment: .leading)
                    if let error = model.errorMessage {
                        Text(error).foregroundStyle(.red.opacity(0.9))
                    }
                }
                Spacer()
            }
        }
    }

    private var scanningView: some View {
        VStack(spacing: 16) {
            ProgressView().controlSize(.large)
            Text("Scanning applications…")
                .font(.system(size: 24, weight: .semibold))
            Text("\(model.progress.filesVisited.formatted()) items · \(ByteFormat.string(from: model.progress.bytesSeen))")
                .foregroundStyle(MacCareTheme.textSecondary)
            Text(model.progress.currentPath)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(MacCareTheme.textSecondary)
                .lineLimit(2)
                .frame(maxWidth: 560)
            ApolloButton(title: "Cancel", kind: .secondary) { model.cancelScan() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var summaryView: some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack {
                    StartOverButton { model.startOver() }
                    Spacer()
                    Text("Jamshid")
                        .font(.system(size: 15, weight: .semibold))
                    Spacer()
                    ApolloButton(title: "Export CSV", kind: .secondary) {
                        model.exportCSV()
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)

                Text("We've found \(model.result.apps.count) apps on your Mac.")
                    .font(.system(size: 28, weight: .semibold))
                if let status = model.statusMessage {
                    Text(status)
                        .font(.system(size: 12))
                        .foregroundStyle(model.failedCount == 0 ? MacCareTheme.textSecondary : .red.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 560)
                }
                ApolloButton(title: "Manage My Applications", kind: .primary) {
                    model.openManager(.all)
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                    summaryCard(
                        title: "\(model.result.apps.count) Applications",
                        subtitle: "Review every installed app before uninstalling.",
                        action: "Review"
                    ) { model.openManager(.all) }
                    summaryCard(
                        title: "\(model.result.unusedApps.count) Unused Applications",
                        subtitle: "Apps that have not been opened in the last 60 days.",
                        action: "Review"
                    ) { model.openManager(.unused) }
                    summaryCard(
                        title: "\(model.result.suspiciousApps.count) Suspicious Applications",
                        subtitle: "Apps whose bundle identifier could not be read.",
                        action: "Review"
                    ) { model.openManager(.suspicious) }
                    summaryCard(
                        title: "\(model.appStoreCount) App Store Applications",
                        subtitle: "Apps installed from the Mac App Store.",
                        action: "Review"
                    ) { model.openManager(.appStore) }
                    summaryCard(
                        title: "\(model.otherAppCount) Other Applications",
                        subtitle: "Apps installed outside the Mac App Store.",
                        action: "Review"
                    ) { model.openManager(.other) }
                    summaryCard(
                        title: "\(model.relatedFileCount) Related Files",
                        subtitle: "Containers, agents, caches, and receipts that belong to installed apps.",
                        action: "Review"
                    ) { model.openManager(.all) }
                    summaryCard(
                        title: "\(ByteFormat.string(from: model.result.leftoverBytes)) of App Leftovers",
                        subtitle: "\(model.result.leftoverFiles.count) leftover item(s) from apps that are no longer installed.",
                        action: "Review"
                    ) { model.openManager(.leftovers) }
                    summaryCard(
                        title: "\(ByteFormat.string(from: model.result.installerBytes)) of Installation Files",
                        subtitle: "\(model.result.installers.count) DMG, PKG, or ISO file(s) in Downloads and Desktop.",
                        action: "Review"
                    ) { model.openManager(.installers) }
                    summaryCard(
                        title: "Application Versions",
                        subtitle: "Review installed versions and open App Store updates.",
                        action: "Review"
                    ) { model.openManager(.updater) }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 20)
            }
        }
    }

    private var managerView: some View {
        VStack(spacing: 0) {
            HStack {
                ApolloButton(title: "Back", systemImage: "chevron.left", kind: .secondary) {
                    model.phase = .summary
                }
                Spacer()
                Text("Applications Manager")
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(MacCareTheme.textSecondary)
                    TextField("Search", text: $model.searchText)
                        .textFieldStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(MacCareTheme.canvasAlt)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .frame(width: 180)

                Menu {
                    ForEach(PrometheusSort.allCases) { sort in
                        Button(sort.title) { model.sort = sort }
                    }
                } label: {
                    ApolloButton(title: "Sort by: \(model.sort.title)", kind: .secondary) {}
                        .allowsHitTesting(false)
                }
                ApolloButton(title: "Export CSV", kind: .secondary) {
                    model.exportCSV()
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(MacCareTheme.surface)

            Divider().overlay(MacCareTheme.hairline)

            HStack(spacing: 0) {
                managerSidebar
                    .frame(width: 280)
                Divider().overlay(MacCareTheme.hairline)
                managerList
            }

            Divider().overlay(MacCareTheme.hairline)

            HStack {
                Spacer()
                Text(model.selectedCount == 0 ? "No Applications Selected" : "\(model.selectedCount) Items Selected")
                    .foregroundStyle(MacCareTheme.textSecondary)
                Text(ByteFormat.string(from: model.selectedBytes))
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                if model.section == .updater {
                    ApolloButton(title: "Open App Store Updates", kind: .primary) {
                        model.openAppStoreUpdates()
                    }
                } else {
                    ApolloButton(title: "Remove", kind: .primary, enabled: model.selectedCount > 0) {
                        model.requestRemove()
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(MacCareTheme.canvasAlt)
        }
        .background(MacCareTheme.surface)
    }

    private var managerSidebar: some View {
        ReportCategorySidebar {
            ReportCategoryGroup(
                title: "Uninstaller",
                summary: "Review the app and each related path before anything moves to Trash."
            ) {
                ForEach([PrometheusManagerSection.all, .unused, .suspicious, .selected, .appStore, .other]) { section in
                    ReportCategoryButton(
                        title: section.title,
                        detail: "\(count(for: section))",
                        symbol: section.symbol,
                        tint: MacCareTheme.icon,
                        selected: model.section == section
                    ) {
                        model.section = section
                    }
                }
            }
            ReportCategoryGroup(
                title: "Leftovers",
                summary: "Files left behind by removed apps, plus installers waiting in Downloads and Desktop."
            ) {
                ReportCategoryButton(
                    title: PrometheusManagerSection.leftovers.title,
                    detail: ByteFormat.string(from: model.result.leftoverBytes),
                    symbol: PrometheusManagerSection.leftovers.symbol,
                    tint: MacCareTheme.accent,
                    selected: model.section == .leftovers
                ) {
                    model.section = .leftovers
                }
                ReportCategoryButton(
                    title: PrometheusManagerSection.installers.title,
                    detail: ByteFormat.string(from: model.result.installerBytes),
                    symbol: PrometheusManagerSection.installers.symbol,
                    tint: MacCareTheme.accent,
                    selected: model.section == .installers
                ) {
                    model.section = .installers
                }
            }
            ReportCategoryGroup(
                title: "Updater",
                summary: "Review installed versions and open App Store updates."
            ) {
                ReportCategoryButton(
                    title: PrometheusManagerSection.updater.title,
                    detail: "\(count(for: .updater))",
                    symbol: PrometheusManagerSection.updater.symbol,
                    tint: MacCareTheme.icon,
                    selected: model.section == .updater
                ) {
                    model.section = .updater
                }
            }
        }
    }

    @ViewBuilder
    private var managerList: some View {
        if model.section == .leftovers || model.section == .installers {
            leftoverList
        } else {
            appList
        }
    }

    private var appList: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(model.section.title)
                .font(.system(size: 22, weight: .semibold))
                .padding(.horizontal, 22)
                .padding(.top, 16)
            Text(model.section.summary)
                .font(.system(size: 12))
                .foregroundStyle(MacCareTheme.textSecondary)
                .padding(.horizontal, 22)
                .padding(.bottom, 12)
            ScrollView {
                LazyVStack(spacing: 2) {
                ForEach(model.section == .updater ? model.result.apps : model.visibleApps) { app in
                    ApolloHoverRow(selected: model.selectedAppPaths.contains(app.path)) {
                        HStack(spacing: 12) {
                            Button {
                                model.toggleApp(app)
                            } label: {
                                Image(systemName: model.selectedAppPaths.contains(app.path) ? "checkmark.square.fill" : "square")
                                    .foregroundStyle(model.selectedAppPaths.contains(app.path) ? MacCareTheme.accent : MacCareTheme.textSecondary)
                            }
                            .buttonStyle(.plain)
                            .disabled(app.isSystemProtected || model.section == .updater)
                            FileIconView(path: app.path, size: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(app.name)
                                    .font(.system(size: 13, weight: .medium))
                                Text(app.version.isEmpty ? app.vendor : "\(app.vendor) · \(app.version)")
                                    .font(.system(size: 11))
                                    .foregroundStyle(MacCareTheme.textSecondary)
                            }
                            Spacer()
                            if let lastUsed = app.lastUsed {
                                Text(lastUsed.formatted(date: .abbreviated, time: .omitted))
                                    .font(.system(size: 11))
                                    .foregroundStyle(MacCareTheme.textSecondary)
                            }
                            Text(ByteFormat.string(from: app.size))
                                .foregroundStyle(MacCareTheme.textSecondary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if model.section != .updater {
                                model.toggleApp(app)
                            }
                        }
                        .help(app.path)
                        .filePathMenu(app.path)
                    }
                    if model.expandedAppPath == app.path, !app.relatedPaths.isEmpty {
                        relatedPathList(app)
                    }
                    if !app.relatedPaths.isEmpty {
                        HStack {
                            Spacer()
                            ApolloButton(
                                title: model.expandedAppPath == app.path ? "Hide Related Files" : "Review Related Files",
                                kind: .secondary
                            ) {
                                model.toggleExpanded(app)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.bottom, 6)
                    }
                }
                }
                .padding(12)
            }
        }
    }

    private func relatedPathList(_ app: InstalledApp) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(app.relatedPaths.count) related file(s). Uncheck any path you want to keep.")
                .font(.system(size: 11))
                .foregroundStyle(MacCareTheme.textSecondary)
            ForEach(app.relatedPaths, id: \.self) { path in
                HStack(spacing: 8) {
                    Button {
                        model.toggleRelated(path)
                    } label: {
                        Image(systemName: model.selectedRelatedPaths.contains(path) ? "checkmark.square.fill" : "square")
                            .foregroundStyle(MacCareTheme.accent)
                    }
                    .buttonStyle(.plain)
                    .apolloPointer()
                    Text(path)
                        .font(.system(size: 11, design: .monospaced))
                        .lineLimit(1)
                    Spacer()
                }
                .padding(.horizontal, 18)
                .filePathMenu(path)
            }
        }
        .padding(.bottom, 8)
    }

    private var leftoverList: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(model.section.title)
                .font(.system(size: 22, weight: .semibold))
                .padding(.horizontal, 22)
                .padding(.top, 16)
            Text(model.section.summary)
                .font(.system(size: 12))
                .foregroundStyle(MacCareTheme.textSecondary)
                .padding(.horizontal, 22)
                .padding(.bottom, 12)
            ScrollView {
            LazyVStack(spacing: 2) {
                ForEach(model.visibleLeftovers) { item in
                    ApolloHoverRow(selected: model.selectedLeftoverPaths.contains(item.path)) {
                        HStack(spacing: 12) {
                            Button {
                                model.toggleLeftover(item)
                            } label: {
                                Image(systemName: model.selectedLeftoverPaths.contains(item.path) ? "checkmark.square.fill" : "square")
                                    .foregroundStyle(model.selectedLeftoverPaths.contains(item.path) ? MacCareTheme.accent : MacCareTheme.textSecondary)
                            }
                            .buttonStyle(.plain)
                            FileIconView(path: item.path, size: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name)
                                    .font(.system(size: 13, weight: .medium))
                                Text(item.path)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(MacCareTheme.textSecondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Text(ByteFormat.string(from: item.size))
                                .foregroundStyle(MacCareTheme.textSecondary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                        .onTapGesture { model.toggleLeftover(item) }
                        .help(item.path)
                        .filePathMenu(item.path)
                    }
                }
            }
            .padding(12)
            }
        }
    }

    private var cleaningView: some View {
        VStack(spacing: 16) {
            ProgressView().controlSize(.large)
            Text("Moving selected items to Trash…")
                .font(.system(size: 24, weight: .semibold))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var finishedView: some View {
        VStack(spacing: 16) {
            Text(model.failedCount == 0 ? "Removal complete" : "Removal finished with issues")
                .font(.system(size: 28, weight: .semibold))
            Text("\(ByteFormat.string(from: model.cleanedBytes)) moved to Trash")
                .foregroundStyle(MacCareTheme.textSecondary)
            ApolloButton(title: "Done", kind: .primary) { model.returnToReport() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func count(for section: PrometheusManagerSection) -> Int {
        switch section {
        case .all: return model.result.apps.count
        case .unused: return model.result.unusedApps.count
        case .suspicious: return model.result.suspiciousApps.count
        case .selected: return model.selectedAppPaths.count
        case .appStore: return model.result.apps.filter { $0.store == .appStore }.count
        case .other: return model.result.apps.filter { $0.store == .other }.count
        case .leftovers: return model.result.leftoverFiles.count
        case .installers: return model.result.installers.count
        case .updater: return model.result.apps.count
        }
    }

    private func summaryCard(title: String, subtitle: String, action: String, handler: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 18, weight: .semibold))
            Text(subtitle)
                .font(.system(size: 12))
                .foregroundStyle(MacCareTheme.textSecondary)
            Spacer()
            HStack {
                Spacer()
                ApolloButton(title: action, kind: .secondary, action: handler)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 140, alignment: .topLeading)
        .background(MacCareTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(MacCareTheme.hairline)
        )
    }

    private var prometheusHero: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 42, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.78, green: 0.86, blue: 0.95), Color(red: 0.55, green: 0.70, blue: 0.88)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 220, height: 220)
            Image(systemName: "wrench.and.screwdriver.fill")
                .font(.system(size: 64))
                .foregroundStyle(.white)
        }
    }

    private var removeConfirmMessage: String {
        let preview = model.selectedRelatedPreview.prefix(6).joined(separator: "\n")
        let extra = model.selectedRelatedPaths.count > 6 ? "\n…" : ""
        let related = model.selectedRelatedPaths.isEmpty
            ? "No related files are selected."
            : "Related files selected for review:\n\(preview)\(extra)"
        return "\(model.selectedCount) item(s), \(ByteFormat.string(from: model.selectedBytes)). \(related) You can restore them from Trash."
    }

    private func featureRow(_ symbol: String, _ title: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(MacCareTheme.accent)
                .frame(width: 18)
            Text(title)
        }
    }
}
