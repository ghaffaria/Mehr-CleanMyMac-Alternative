import MacCareCore
import SwiftUI

struct HestiaView: View {
    @ObservedObject var model: HestiaModel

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
        .alert("Move selected items to Trash?", isPresented: $model.showCleanConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Clean Up", role: .destructive) {
                model.cleanSelected()
            }
        } message: {
            Text("\(model.selectedItems.count) item(s), \(ByteFormat.string(from: model.selectedBytes)). You can restore them from Trash.")
        }
        .alert("Remove local models?", isPresented: $model.showModelWarning) {
            Button("Cancel", role: .cancel) {}
            Button("Continue", role: .destructive) {
                model.confirmModelWarning()
            }
        } message: {
            Text("Some selected items need a manual review, such as local models, Docker data, mail attachments, or project build folders.")
        }
        .alert("Empty selected Trash items?", isPresented: $model.showTrashWarning) {
            Button("Cancel", role: .cancel) {}
            Button("Continue", role: .destructive) {
                model.confirmTrashWarning()
            }
        } message: {
            Text("Items already in Trash will be removed permanently. This cannot be undone.")
        }
    }

    private var landingView: some View {
        ApolloLandingScreen(onScan: { model.startScan() }) {
            HStack(spacing: 36) {
                Spacer()
                hestiaHero
                VStack(alignment: .leading, spacing: 16) {
                    Text("Anahita")
                        .font(.system(size: 40, weight: .semibold))
                    Text("Cleanup · Find caches, developer junk, and review-only leftovers before anything moves to Trash.")
                        .foregroundStyle(MacCareTheme.textSecondary)
                        .frame(maxWidth: 460, alignment: .leading)
                    featureRow("folder.fill", "System Junk")
                    featureRow("sparkles", "AI Clutter")
                    featureRow("hammer.fill", "Xcode and Developer Caches")
                    featureRow("trash", "Trash and Review Items")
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
            Text("Scanning for junk…")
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
                    Text("Anahita")
                        .font(.system(size: 15, weight: .semibold))
                    Spacer()
                    ApolloButton(title: "Export CSV", kind: .secondary) {
                        model.exportCSV()
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)

                hestiaOrb
                Text("There are \(ByteFormat.string(from: model.result.totalSize)) of junk files on your Mac.")
                    .font(.system(size: 28, weight: .semibold))
                Text("\(model.result.items.count) items found · Review everything before anything moves to Trash.")
                    .foregroundStyle(MacCareTheme.textSecondary)
                ApolloButton(title: "Review All Junk", kind: .primary) {
                    model.openManager(selectFound: false)
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                    ForEach(JunkCategory.allCases) { category in
                        summaryCard(category: category)
                    }
                }
                .padding(.horizontal, 28)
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
                Text("Cleanup Manager")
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
                Text(model.selectedItems.isEmpty ? "No Items Selected" : "\(model.selectedItems.count) Items Selected")
                    .foregroundStyle(MacCareTheme.textSecondary)
                Text(ByteFormat.string(from: model.selectedBytes))
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                ApolloButton(title: "Clean Up", kind: .primary, enabled: !model.selectedItems.isEmpty) {
                    model.requestClean()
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
            ForEach(JunkGroup.allCases) { group in
                ReportCategoryGroup(title: group.title, summary: group.summary) {
                    ForEach(JunkCategory.allCases.filter { $0.group == group }) { category in
                        ReportCategoryButton(
                            title: category.title,
                            detail: ByteFormat.string(from: model.result.size(in: category)),
                            symbol: iconName(category),
                            tint: category.group == .aiClutter ? MacCareTheme.accent : MacCareTheme.icon,
                            selected: model.selectedCategory == category
                        ) {
                            model.selectedCategory = category
                        }
                    }
                }
            }
        }
    }

    private var itemList: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(model.selectedCategory.title)
                .font(.system(size: 22, weight: .semibold))
                .padding(.horizontal, 22)
                .padding(.top, 16)
            Text(model.selectedCategory.summary)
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
                } label: {
                    ApolloButton(
                        title: model.visibleItems.allSatisfy { model.selectedPaths.contains($0.id) } && !model.visibleItems.isEmpty ? "All" : "None",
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
                        ApolloHoverRow(selected: model.selectedPaths.contains(item.id)) {
                            HStack(spacing: 12) {
                                Button {
                                    model.toggle(item)
                                } label: {
                                    Image(systemName: model.selectedPaths.contains(item.id) ? "checkmark.square.fill" : "square")
                                        .font(.system(size: 16))
                                        .foregroundStyle(model.selectedPaths.contains(item.id) ? MacCareTheme.accent : MacCareTheme.textSecondary.opacity(0.7))
                                }
                                .buttonStyle(.plain)
                                FileIconView(path: item.path, size: 28)
                                Text(item.name)
                                    .font(.system(size: 13, weight: .medium))
                                Spacer()
                                Text(ByteFormat.string(from: item.size))
                                    .foregroundStyle(MacCareTheme.textSecondary)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                            .onTapGesture { model.toggle(item) }
                            .help(item.detail.isEmpty ? item.path : item.detail)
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

    private var cleaningView: some View {
        VStack(spacing: 16) {
            hestiaOrb
            Text("Cleaning \(model.cleaningLabel)…")
                .font(.system(size: 28, weight: .semibold))
            Text(ByteFormat.string(from: model.cleanedBytes))
                .foregroundStyle(MacCareTheme.textSecondary)
            ApolloButton(title: "Stop", kind: .secondary) { model.stopCleaning() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var finishedView: some View {
        VStack(spacing: 16) {
            hestiaOrb
            if model.failedCount == 0 {
                Text("Cleanup complete!")
                    .font(.system(size: 32, weight: .semibold))
                Text("\(ByteFormat.string(from: model.cleanedBytes)) of junk moved to Trash")
                    .foregroundStyle(MacCareTheme.textSecondary)
            } else {
                Text("Cleanup finished with issues")
                    .font(.system(size: 32, weight: .semibold))
                Text("Some items were not removed. Quit related apps and try again.")
                    .foregroundStyle(MacCareTheme.textSecondary)
            }

            if model.showLog {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(model.log) { entry in
                            HStack {
                                Text(entry.name)
                                Spacer()
                                Text(entry.succeeded ? "Moved to Trash" : "Failed")
                                    .foregroundStyle(entry.succeeded ? MacCareTheme.icon : .orange)
                            }
                            .font(.system(size: 12))
                        }
                    }
                    .padding()
                }
                .frame(maxWidth: 520, maxHeight: 180)
                .background(MacCareTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(MacCareTheme.hairline)
                )
            }

            HStack {
                ApolloButton(title: model.showLog ? "Hide Log" : "View Log", kind: .secondary) {
                    model.showLog.toggle()
                }
                Spacer()
                ApolloButton(title: "Done", kind: .primary) { model.startOver() }
            }
            .frame(width: 520)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func summaryCard(category: JunkCategory) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                categoryIcon(category)
                Text(category.title)
                    .font(.system(size: 16, weight: .semibold))
                Spacer()
                Text(ByteFormat.string(from: model.result.size(in: category)))
                    .font(.system(size: 13, weight: .semibold))
            }
            Text(category.summary)
                .font(.system(size: 12))
                .foregroundStyle(MacCareTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(model.result.items(in: category).count) item(s)")
                .font(.system(size: 12))
                .foregroundStyle(MacCareTheme.textSecondary)
            HStack {
                Spacer()
                ApolloButton(title: "Review", kind: .secondary) {
                    model.openManager(category: category)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
        .background(MacCareTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(MacCareTheme.hairline)
        )
    }

    private func categoryIcon(_ category: JunkCategory) -> some View {
        Image(systemName: iconName(category))
            .font(.system(size: 16))
            .foregroundStyle(.white)
            .frame(width: 28, height: 28)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(category.group == .aiClutter ? MacCareTheme.accent : MacCareTheme.icon)
            )
    }

    private func iconName(_ category: JunkCategory) -> String {
        switch category {
        case .userCache: return "folder.fill"
        case .userLogs: return "doc.text.fill"
        case .aiJunk: return "sparkles"
        case .localModels: return "shippingbox.fill"
        case .xcodeJunk: return "hammer.fill"
        case .homebrewCache: return "mug.fill"
        case .nodeCache: return "leaf.fill"
        case .devToolCaches: return "wrench.and.screwdriver.fill"
        case .dockerCache: return "shippingbox.fill"
        case .trashBins: return "trash.fill"
        case .mailAttachments: return "paperclip"
        case .nodeModules: return "square.stack.3d.up.fill"
        case .rustTargets: return "gearshape.2.fill"
        }
    }

    private var hestiaOrb: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color(red: 0.42, green: 0.72, blue: 0.58), Color(red: 0.18, green: 0.46, blue: 0.40)],
                        center: .center,
                        startRadius: 8,
                        endRadius: 70
                    )
                )
                .frame(width: 112, height: 112)
            Image(systemName: "flame.fill")
                .font(.system(size: 34))
                .foregroundStyle(.white)
        }
    }

    private var hestiaHero: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 42, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.42, green: 0.72, blue: 0.58), Color(red: 0.18, green: 0.46, blue: 0.40)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 220, height: 220)
            Image(systemName: "flame.fill")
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
