import MacCareCore
import SwiftUI

struct DemeterView: View {
    @ObservedObject var model: DemeterModel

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
            }
        }
        .alert("Move selected items to Trash?", isPresented: $model.showRemoveConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) {
                model.removeSelected()
            }
        } message: {
            Text(model.removeConfirmMessage)
        }
    }

    private var landingView: some View {
        ApolloLandingScreen(onScan: { model.startScan() }) {
            HStack(spacing: 36) {
                Spacer()
                demeterHero
                VStack(alignment: .leading, spacing: 16) {
                    Text("Zamyad")
                        .font(.system(size: 40, weight: .semibold))
                    Text("My Clutter · Find large, old, duplicate, and leftover files before anything moves to Trash.")
                        .foregroundStyle(MacCareTheme.textSecondary)
                        .frame(maxWidth: 460, alignment: .leading)
                    featureRow("externaldrive", "Large and Old Files")
                    featureRow("plus.square.on.square", "Duplicates and Similar Images")
                    featureRow("arrow.down.circle", "Downloads")
                    featureRow("iphone", "Device Backups")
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
            Text("Scanning for clutter…")
                .font(.system(size: 24, weight: .semibold))
            Text("\(model.progress.filesVisited.formatted()) files · \(ByteFormat.string(from: model.progress.bytesSeen))")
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
                    Text("Zamyad")
                        .font(.system(size: 15, weight: .semibold))
                    Spacer()
                    ApolloButton(title: "Export CSV", kind: .secondary) {
                        model.exportCSV()
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)

                Text("Review clutter before anything moves to Trash.")
                    .font(.system(size: 28, weight: .semibold))
                if let status = model.statusMessage {
                    Text(status)
                        .font(.system(size: 12))
                        .foregroundStyle(model.failedCount == 0 ? MacCareTheme.textSecondary : .red.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 560)
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                    ForEach(DemeterSection.allCases) { section in
                        summaryCard(section, subtitle: section.summary)
                    }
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
                Text("Clutter Manager")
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
                    Button("Size") { model.sortBySize = true }
                    Button("Name") { model.sortBySize = false }
                } label: {
                    ApolloButton(title: "Sort by: \(model.sortBySize ? "Size" : "Name")", kind: .secondary) {}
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
                categorySidebar
                    .frame(width: 280)
                Divider().overlay(MacCareTheme.hairline)
                itemList
            }

            Divider().overlay(MacCareTheme.hairline)

            HStack {
                Spacer()
                Text(model.selectedCount == 0 ? "No Items Selected" : "\(model.selectedCount) Items Selected")
                    .foregroundStyle(MacCareTheme.textSecondary)
                Text(ByteFormat.string(from: model.selectedBytes))
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                ApolloButton(title: "Remove", kind: .primary, enabled: model.selectedCount > 0) {
                    model.requestRemove()
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(MacCareTheme.canvasAlt)
        }
        .background(MacCareTheme.surface)
    }

    private var categorySidebar: some View {
        ReportCategorySidebar {
            ReportCategoryGroup(
                title: "Large and Old Files",
                summary: "Large files and files that have not been used recently."
            ) {
                categoryButton(.large)
                categoryButton(.old)
            }
            ReportCategoryGroup(
                title: "Duplicates",
                summary: "Files with the same content. Keep one copy and review the extras."
            ) {
                categoryButton(.duplicates, tint: MacCareTheme.accent)
                categoryButton(.similar, tint: MacCareTheme.accent)
            }
            ReportCategoryGroup(
                title: "Downloads",
                summary: "Installers, archives, and incomplete downloads left in Downloads."
            ) {
                categoryButton(.downloads)
            }
            ReportCategoryGroup(
                title: "Device Backups",
                summary: "Local iPhone and iPad backups. Review each backup before moving it to Trash."
            ) {
                categoryButton(.backups, tint: MacCareTheme.accent)
            }
        }
    }

    private func categoryButton(_ section: DemeterSection, tint: Color = MacCareTheme.icon) -> some View {
        ReportCategoryButton(
            title: section.title,
            detail: ByteFormat.string(from: model.result.size(of: section.kind)),
            symbol: section.symbol,
            tint: tint,
            selected: model.section == section
        ) {
            model.section = section
        }
    }

    private var itemList: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(model.section.title)
                .font(.system(size: 22, weight: .semibold))
                .padding(.horizontal, 22)
                .padding(.top, 16)
            Text(sectionSummary)
                .font(.system(size: 12))
                .foregroundStyle(MacCareTheme.textSecondary)
                .padding(.horizontal, 22)
                .padding(.bottom, 12)

            HStack(spacing: 6) {
                Text("Select:")
                    .foregroundStyle(MacCareTheme.textSecondary)
                Menu {
                    Button("All") { model.selectAllVisible() }
                    Button("None") { model.selectNoneVisible() }
                    if model.section == .duplicates {
                        Button("Extra Copies") { model.selectDuplicateExtras() }
                    }
                    if model.section == .similar {
                        Button("Similar Extras") { model.selectSimilarExtras() }
                    }
                } label: {
                    ApolloButton(
                        title: model.visibleItems.allSatisfy { model.selectedPaths.contains($0.path) } && !model.visibleItems.isEmpty ? "All" : "None",
                        kind: .secondary
                    ) {}
                    .allowsHitTesting(false)
                }
                Spacer()
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 8)

            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(model.visibleItems) { item in
                        ApolloHoverRow(selected: model.selectedPaths.contains(item.path)) {
                            HStack(spacing: 12) {
                                Button {
                                    model.toggle(item)
                                } label: {
                                    Image(systemName: model.selectedPaths.contains(item.path) ? "checkmark.square.fill" : "square")
                                        .font(.system(size: 16))
                                        .foregroundStyle(model.selectedPaths.contains(item.path) ? MacCareTheme.accent : MacCareTheme.textSecondary.opacity(0.7))
                                }
                                .buttonStyle(.plain)
                                FileIconView(path: item.path, size: 28)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(item.name)
                                            .font(.system(size: 13, weight: .medium))
                                        if item.keepRecommended {
                                            Text("Keep")
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundStyle(MacCareTheme.accent)
                                        }
                                    }
                                    if !item.detail.isEmpty {
                                        Text(item.detail)
                                            .font(.system(size: 11))
                                            .foregroundStyle(MacCareTheme.textSecondary)
                                    } else if let modified = item.modified {
                                        Text(modified.formatted(date: .abbreviated, time: .omitted))
                                            .font(.system(size: 11))
                                            .foregroundStyle(MacCareTheme.textSecondary)
                                    }
                                }
                                Spacer()
                                Text(ByteFormat.string(from: item.size))
                                    .foregroundStyle(MacCareTheme.textSecondary)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                            .onTapGesture { model.toggle(item) }
                            .help(item.path)
                            .filePathMenu(item.path)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            }
        }
        .background(MacCareTheme.surface)
    }

    private var sectionSummary: String {
        switch model.section {
        case .large:
            return "Files that take a large amount of space in Downloads, Desktop, and Documents."
        case .old:
            return "Files that have not been used recently and may no longer be needed."
        case .duplicates:
            return "Files with the same content. Keep one copy and review the extras before removing them."
        case .downloads:
            return "Installers, archives, and incomplete downloads. Nothing is selected until you review it."
        case .similar:
            return "Photos that look alike. Mehr shows the groups and does not remove anything automatically."
        case .backups:
            return "Local iPhone and iPad backups. Review each backup before moving it to Trash."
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

    private func summaryCard(_ section: DemeterSection, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(ByteFormat.string(from: model.result.size(of: section.kind))) of \(section.title)")
                .font(.system(size: 18, weight: .semibold))
            Text(subtitle)
                .font(.system(size: 12))
                .foregroundStyle(MacCareTheme.textSecondary)
            Spacer()
            HStack {
                Spacer()
                ApolloButton(title: "Review", kind: .secondary) {
                    model.openManager(section)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
        .background(MacCareTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(MacCareTheme.hairline)
        )
    }

    private var demeterHero: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 42, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.78, green: 0.88, blue: 0.72), Color(red: 0.52, green: 0.70, blue: 0.46)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 220, height: 220)
            Image(systemName: "leaf.fill")
                .font(.system(size: 64))
                .foregroundStyle(.white)
        }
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
