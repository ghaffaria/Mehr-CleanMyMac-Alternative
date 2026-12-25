import MacCareCore
import SwiftUI

struct VayuView: View {
    @ObservedObject var model: VayuModel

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
            case .tasks:
                tasksView
            }
        }
        .alert("Remove selected startup items?", isPresented: $model.showRemoveConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) {
                model.removeSelected()
            }
        } message: {
            Text("\(model.removableSelectedItems.count) item(s). Login items stop opening at login. User background plists move to Trash. Shared background items stay in place.")
        }
        .alert("Run selected maintenance tasks?", isPresented: $model.showTaskConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Run", role: .destructive) {
                model.runSelectedTasks()
            }
        } message: {
            Text("These tasks change caches on this Mac. They do not delete your documents.")
        }
    }

    private var landingView: some View {
        ApolloLandingScreen(onScan: { model.startScan() }) {
            HStack(spacing: 36) {
                Spacer()
                vayuHero
                VStack(alignment: .leading, spacing: 16) {
                    Text("Vayu")
                        .font(.system(size: 40, weight: .semibold))
                    Text("Performance · Keep your Mac in top shape with recommended maintenance.")
                        .foregroundStyle(MacCareTheme.textSecondary)
                        .frame(maxWidth: 440, alignment: .leading)
                    featureRow("person.crop.circle", "Login and Background Items")
                    featureRow("cpu", "Running Processes")
                    featureRow("safari", "Browser Care")
                    featureRow("exclamationmark.triangle", "High Usage Alerts")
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
            Text("Scanning performance items…")
                .font(.system(size: 24, weight: .semibold))
            ApolloButton(title: "Cancel", kind: .secondary) { model.cancelScan() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var summaryView: some View {
        ScrollView {
            summaryContent
        }
    }

    private var summaryContent: some View {
        VStack(spacing: 18) {
            HStack {
                StartOverButton { model.startOver() }
                Spacer()
                Text("Vayu")
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                ApolloButton(title: "Export CSV", kind: .secondary) {
                    model.exportCSV()
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)

            vayuHero
                .scaleEffect(0.55)
                .frame(height: 130)

            Text("Review login items and background items, or run maintenance tasks.")
                .font(.system(size: 26, weight: .semibold))
                .multilineTextAlignment(.center)
                .frame(maxWidth: 560)
            if let status = model.statusMessage {
                Text(status)
                    .font(.system(size: 12))
                    .foregroundStyle(model.failedCount == 0 ? MacCareTheme.textSecondary : .red.opacity(0.9))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 560)
            }
            ApolloButton(title: "View All Tasks", kind: .secondary) {
                model.phase = .tasks
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                summaryCard(
                    .loginItem,
                    title: "\(model.count(for: .loginItem)) Login Items",
                    subtitle: "Applications that open automatically when you start up your Mac."
                )
                summaryCard(
                    .backgroundItem,
                    title: "\(model.count(for: .backgroundItem)) Background Items",
                    subtitle: "Processes and helpers that run in the background."
                )
                summaryCard(
                    .shared,
                    title: "\(model.count(for: .shared)) Shared Items",
                    subtitle: "Background items shared by every user on this Mac. These stay read-only."
                )
                summaryCard(
                    .missing,
                    title: "\(model.count(for: .missing)) Missing Programs",
                    subtitle: "Items whose program is no longer on this Mac."
                )
                summaryCard(
                    .processes,
                    title: "\(model.count(for: .processes)) Processes",
                    subtitle: "CPU and memory used by each running process."
                )
                summaryCard(
                    .browsers,
                    title: "\(model.count(for: .browsers)) Browsers",
                    subtitle: "Browser resource use and tab counts when macOS allows it."
                )
                summaryCard(
                    .alerts,
                    title: "\(model.count(for: .alerts)) High Usage Alerts",
                    subtitle: "Warnings when CPU or memory stays high during the scan."
                )
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
        }
    }

    private var managerView: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                HStack {
                    ApolloButton(title: "Back", systemImage: "chevron.left", kind: .secondary) {
                        model.phase = .summary
                    }
                    Spacer()
                    Text("Performance Manager")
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
                        Button("Name") { model.sortByName = true }
                        Button("Path") { model.sortByName = false }
                    } label: {
                        ApolloButton(title: "Sort by: \(model.sortByName ? "Name" : "Path")", kind: .secondary) {}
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
                    Text(model.removableSelectedItems.isEmpty ? "No Items Selected" : "\(model.removableSelectedItems.count) Items Selected")
                        .foregroundStyle(MacCareTheme.textSecondary)
                    Spacer()
                    ApolloButton(title: "Remove", kind: .primary, enabled: !model.removableSelectedItems.isEmpty) {
                        model.requestRemove()
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(MacCareTheme.canvasAlt)
            }

            if model.insightItem != nil {
                insightPanel
                    .frame(width: 280)
            }
        }
        .background(MacCareTheme.surface)
    }

    private var categorySidebar: some View {
        ReportCategorySidebar {
            ReportCategoryGroup(
                title: "Startup Items",
                summary: "Applications and helpers that open with your Mac or keep running in the background."
            ) {
                categoryButton(.loginItem)
                categoryButton(.backgroundItem)
                categoryButton(.shared)
            }
            ReportCategoryGroup(
                title: "Missing Programs",
                summary: "Items whose program is no longer on this Mac."
            ) {
                categoryButton(.missing, tint: MacCareTheme.accent)
            }
            ReportCategoryGroup(
                title: "Live Usage",
                summary: "Running processes, browser resource use, and sustained high usage."
            ) {
                categoryButton(.processes)
                categoryButton(.browsers, tint: MacCareTheme.accent)
                categoryButton(.alerts, tint: MacCareTheme.accent)
            }
        }
    }

    private func categoryButton(_ section: VayuListSection, tint: Color = MacCareTheme.icon) -> some View {
        ReportCategoryButton(
            title: section.title,
            detail: "\(model.count(for: section))",
            symbol: section.symbol,
            tint: tint,
            selected: model.section == section
        ) {
            model.section = section
            model.insightItem = nil
        }
    }

    private var itemList: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(model.section.title)
                .font(.system(size: 22, weight: .semibold))
                .padding(.horizontal, 22)
                .padding(.top, 18)
            Text(sectionDescription)
                .font(.system(size: 13))
                .foregroundStyle(MacCareTheme.textSecondary)
                .padding(.horizontal, 22)
                .padding(.top, 6)
                .padding(.bottom, 12)

            if model.section.isStartupSection {
                HStack {
                    Text("Select:")
                        .foregroundStyle(MacCareTheme.textSecondary)
                    Menu {
                        Button("All") { model.selectAllVisible() }
                        Button("None") { model.selectNoneVisible() }
                    } label: {
                        ApolloButton(title: model.selectedPaths.isEmpty ? "None" : "Custom", kind: .secondary) {}
                            .allowsHitTesting(false)
                    }
                    Spacer()
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 8)
            }

            ScrollView {
                LazyVStack(spacing: 2) {
                    if model.section == .processes {
                        ForEach(model.visibleProcesses) { process in
                            processRow(process)
                        }
                    } else if model.section == .browsers {
                        ForEach(model.visibleBrowsers) { browser in
                            browserRow(browser)
                        }
                    } else if model.section == .alerts {
                        ForEach(model.visibleAlerts) { alert in
                            alertRow(alert)
                        }
                    } else {
                    ForEach(model.visibleItems) { item in
                        let removable = PerformanceTrashService.canRemove(item, home: model.home, systemHome: model.systemHome)
                        ApolloHoverRow(selected: model.selectedPaths.contains(item.path)) {
                            HStack(spacing: 12) {
                                Button {
                                    model.toggle(item)
                                } label: {
                                    Image(systemName: model.selectedPaths.contains(item.path) ? "checkmark.square.fill" : "square")
                                        .font(.system(size: 16))
                                        .foregroundStyle(removable ? (model.selectedPaths.contains(item.path) ? MacCareTheme.accent : MacCareTheme.textSecondary.opacity(0.7)) : MacCareTheme.textSecondary.opacity(0.28))
                                }
                                .buttonStyle(.plain)
                                .disabled(!removable)

                                FileIconView(path: item.iconPath, size: 28)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name)
                                        .font(.system(size: 13, weight: .medium))
                                    Text(itemDetail(item))
                                        .font(.system(size: 11))
                                        .foregroundStyle(MacCareTheme.textSecondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Text(itemStatus(item))
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(item.programExists ? MacCareTheme.textSecondary : MacCareTheme.accent)
                                Button {
                                    model.showInsight(for: item)
                                } label: {
                                    Image(systemName: "sparkles")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(MacCareTheme.accent)
                                        .frame(width: 28, height: 28)
                                        .background(MacCareTheme.accentSoft)
                                        .clipShape(Circle())
                                }
                                .buttonStyle(.plain)
                                .apolloPointer()
                                .help("Smart Insights")
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                        }
                        .filePathMenu(item.path)
                    }
                    }
                }
                .padding(.vertical, 8)
            }
        }
    }

    private func processRow(_ process: ProcessUsage) -> some View {
        ApolloHoverRow(selected: false) {
            HStack(spacing: 12) {
                Image(systemName: "cpu")
                    .foregroundStyle(MacCareTheme.icon)
                    .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(process.name)
                        .font(.system(size: 13, weight: .medium))
                    Text(process.path.isEmpty ? "pid \(process.pid)" : process.path)
                        .font(.system(size: 11))
                        .foregroundStyle(MacCareTheme.textSecondary)
                        .lineLimit(1)
                }
                Spacer()
                Text(String(format: "%.1f%% CPU", process.cpuPercent))
                    .foregroundStyle(MacCareTheme.textSecondary)
                Text(ByteFormat.string(from: process.memoryBytes))
                    .foregroundStyle(MacCareTheme.textSecondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .filePathMenu(process.path)
    }

    private func browserRow(_ browser: BrowserUsage) -> some View {
        ApolloHoverRow(selected: false) {
            HStack(spacing: 12) {
                Image(systemName: "safari")
                    .foregroundStyle(MacCareTheme.accent)
                    .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(browser.name)
                        .font(.system(size: 13, weight: .medium))
                    Text(browser.tabCount.map { "\($0) tabs · \(browser.processCount) processes" } ?? "\(browser.processCount) processes · tab count unavailable")
                        .font(.system(size: 11))
                        .foregroundStyle(MacCareTheme.textSecondary)
                }
                Spacer()
                Text(String(format: "%.1f%% CPU", browser.cpuPercent))
                    .foregroundStyle(MacCareTheme.textSecondary)
                Text(ByteFormat.string(from: browser.memoryBytes))
                    .foregroundStyle(MacCareTheme.textSecondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
    }

    private func alertRow(_ alert: UsageAlert) -> some View {
        ApolloHoverRow(selected: false) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(MacCareTheme.accent)
                    .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(alert.title)
                        .font(.system(size: 13, weight: .semibold))
                    Text(alert.detail)
                        .font(.system(size: 11))
                        .foregroundStyle(MacCareTheme.textSecondary)
                }
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
    }

    private var insightPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "sparkles")
                    .foregroundStyle(MacCareTheme.accent)
                Text("Smart Insights")
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Button {
                    model.insightItem = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(MacCareTheme.textSecondary)
                        .frame(width: 24, height: 24)
                        .background(MacCareTheme.canvasAlt)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .apolloPointer()
            }
            if model.insightLoading {
                ProgressView()
                Text("Looking up this item…")
                    .foregroundStyle(MacCareTheme.textSecondary)
            } else {
                Text(model.insightText)
                    .font(.system(size: 13))
                    .foregroundStyle(MacCareTheme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Text(model.insightUsesAppleIntelligence ? "Powered by Apple Intelligence" : "Description from this Mac")
                .font(.system(size: 11))
                .foregroundStyle(MacCareTheme.textSecondary)
        }
        .padding(16)
        .background(MacCareTheme.canvas)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(MacCareTheme.hairline)
                .frame(width: 1)
        }
    }

    private var tasksView: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                ApolloButton(title: "Back", systemImage: "chevron.left", kind: .secondary) {
                    model.phase = .summary
                }
                Spacer()
                Text("Maintenance Tasks")
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)

            Text("Choose the maintenance tasks you want to run.")
                .font(.system(size: 24, weight: .semibold))
                .padding(.horizontal, 24)

            ForEach(MaintenanceTask.allCases) { task in
                Button {
                    if model.selectedTasks.contains(task) {
                        model.selectedTasks.remove(task)
                    } else {
                        model.selectedTasks.insert(task)
                    }
                } label: {
                    ApolloHoverRow(selected: model.selectedTasks.contains(task)) {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: model.selectedTasks.contains(task) ? "checkmark.square.fill" : "square")
                                .foregroundStyle(MacCareTheme.accent)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(task.title)
                                    .font(.system(size: 15, weight: .semibold))
                                Text(task.detail)
                                    .font(.system(size: 12))
                                    .foregroundStyle(MacCareTheme.textSecondary)
                            }
                            Spacer()
                        }
                        .padding(14)
                    }
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 24)
            }

            Spacer()
            HStack {
                Spacer()
                ApolloButton(title: "Run", kind: .primary, enabled: !model.selectedTasks.isEmpty) {
                    model.requestTasks()
                }
            }
            .padding(20)
        }
    }

    private var sectionDescription: String {
        switch model.section {
        case .loginItem:
            return "Manage the list of applications that automatically open every time you log in."
        case .backgroundItem:
            return "Manage the list of processes and applications that run in the background."
        case .shared:
            return "Shared background items belong to every user on this Mac. They stay read-only."
        case .missing:
            return "These items point to a program that is no longer on this Mac."
        case .processes:
            return "CPU and memory for each running process. Mehr does not quit processes."
        case .browsers:
            return "Browser CPU, memory, and tab counts. Tab counts appear only when macOS allows Mehr to read them."
        case .alerts:
            return "These warnings appear only when CPU or memory stays high across the scan samples."
        }
    }

    private func itemDetail(_ item: PerformanceItem) -> String {
        var parts: [String] = []
        if item.label != item.name {
            parts.append(item.label)
        }
        parts.append(item.program.isEmpty ? item.path : item.program)
        if item.runAtLoad {
            parts.append("Run at load")
        }
        return parts.joined(separator: " · ")
    }

    private func itemStatus(_ item: PerformanceItem) -> String {
        if !item.programExists { return "Missing Program" }
        if item.isShared { return "Shared" }
        return item.kind.title
    }

    private func summaryCard(_ section: VayuListSection, title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 18, weight: .semibold))
            Text(subtitle)
                .font(.system(size: 12))
                .foregroundStyle(MacCareTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            HStack {
                Spacer()
                ApolloButton(title: "Review", kind: .secondary) {
                    model.openManager(section)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 128, alignment: .leading)
        .background(MacCareTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(MacCareTheme.hairline)
        )
    }

    private var vayuHero: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 42, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.98, green: 0.86, blue: 0.62), Color(red: 0.90, green: 0.62, blue: 0.28)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 220, height: 220)
            Image(systemName: "bolt.fill")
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
