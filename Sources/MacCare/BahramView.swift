import MacCareCore
import SwiftUI

struct BahramView: View {
    @ObservedObject var model: BahramModel
    @ObservedObject var settings: AppSettings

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
            }
        }
        .alert("Clear selected privacy items?", isPresented: $model.showRemoveConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) {
                model.removeSelected()
            }
        } message: {
            Text("\(model.selectedItems.count) item(s). Recent lists and browser traces are cleared. Original documents stay in place. Quarantined downloads move to Trash.")
        }
        .sheet(isPresented: $model.showConfigure) {
            configureSheet
        }
    }

    private var landingView: some View {
        ApolloLandingScreen(onScan: { model.startScan() }) {
            HStack(spacing: 36) {
                Spacer()
                bahramHero
                VStack(alignment: .leading, spacing: 16) {
                    Text("Bahram")
                        .font(.system(size: 40, weight: .semibold))
                    Text("Protection · Review privacy traces, app permissions, and local security without sending data off this Mac.")
                        .foregroundStyle(MacCareTheme.textSecondary)
                        .frame(maxWidth: 460, alignment: .leading)
                    featureRow("hand.raised.fill", "Privacy Check")
                    featureRow("lock.shield", "Application Permissions")
                    featureRow("checkmark.shield", "System Security")
                    featureRow("shield.lefthalf.filled", "XProtect Status")
                    featureRow("network", "Access & Sharing")
                    ApolloButton(title: "Configure Scan", kind: .secondary) {
                        model.showConfigure = true
                    }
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
            Text("Checking protection…")
                .font(.system(size: 24, weight: .semibold))
            Text("Looking at privacy traces, permissions, and local access settings.")
                .foregroundStyle(MacCareTheme.textSecondary)
            ApolloButton(title: "Stop", kind: .secondary) { model.cancelScan() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var summaryView: some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack {
                    StartOverButton { model.startOver() }
                    Spacer()
                    Text("Bahram")
                        .font(.system(size: 15, weight: .semibold))
                    Spacer()
                    ApolloButton(title: "Export CSV", kind: .secondary) {
                        model.exportCSV()
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)

                bahramHero
                    .scaleEffect(0.55)
                    .frame(height: 130)

                Text(model.result.warningCount == 0
                     ? "No urgent protection warnings were found."
                     : "\(model.result.warningCount) protection warning(s) need a review.")
                    .font(.system(size: 26, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 620)
                if let status = model.statusMessage {
                    Text(status)
                        .font(.system(size: 12))
                        .foregroundStyle(model.failedCount == 0 ? MacCareTheme.textSecondary : .red.opacity(0.9))
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                    summaryCard(.privacy, title: "\(model.count(for: .privacy)) Privacy Items", subtitle: "Recent lists and browser traces stored on this Mac.")
                    summaryCard(.permissions, title: "\(model.result.items(of: .permissions).count) Permission Records", subtitle: "Apps allowed to use the camera, microphone, screen, or files.")
                    summaryCard(.systemSecurity, title: "\(model.warningCount(for: .systemSecurity)) Security Warnings", subtitle: "FileVault, firewall, Gatekeeper, login, and guest access.")
                    summaryCard(.accessSharing, title: "\(model.warningCount(for: .accessSharing)) Access Warnings", subtitle: "Sharing services, listening ports, and SSH keys.")
                    summaryCard(.xprotect, title: "\(model.result.items(of: .xprotect).count) XProtect Checks", subtitle: "Apple security definition version and update status. No malware scan.")
                    summaryCard(.downloads, title: "\(model.result.items(of: .downloads).count) Quarantined Downloads", subtitle: "Downloaded files that still carry a quarantine flag.")
                }
                .padding(.horizontal, 24)
            }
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
                    Text("Protection Manager")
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
                    Text(model.selectedItems.isEmpty
                         ? "No removable items selected"
                         : "\(model.selectedItems.count) removable item(s) selected")
                        .foregroundStyle(MacCareTheme.textSecondary)
                    Spacer()
                    ApolloButton(title: "Select All", kind: .secondary) { model.selectAllVisible() }
                    ApolloButton(title: "Select None", kind: .secondary) { model.selectNoneVisible() }
                    ApolloButton(title: "Remove", kind: .primary, enabled: !model.selectedItems.isEmpty) {
                        model.showRemoveConfirm = true
                    }
                }
                .padding(16)
                .background(MacCareTheme.surface)
            }
        }
    }

    private var categorySidebar: some View {
        ReportCategorySidebar {
            ReportCategoryGroup(
                title: "Privacy",
                summary: "Recent lists, browser traces, and app permissions stored on this Mac."
            ) {
                categoryButton(.privacy)
                categoryButton(.permissions)
            }
            ReportCategoryGroup(
                title: "Security",
                summary: "FileVault, firewall, Gatekeeper, sharing, ports, and SSH keys."
            ) {
                categoryButton(.systemSecurity)
                categoryButton(.accessSharing)
            }
            ReportCategoryGroup(
                title: "XProtect",
                summary: "Apple security definition version and update status. Mehr does not scan for malware."
            ) {
                categoryButton(.xprotect, tint: MacCareTheme.accent)
            }
            ReportCategoryGroup(
                title: "Downloads",
                summary: "Downloaded files that still carry a quarantine flag."
            ) {
                categoryButton(.downloads, tint: MacCareTheme.accent)
            }
        }
    }

    private func categoryButton(_ category: ProtectionCategory, tint: Color = MacCareTheme.icon) -> some View {
        ReportCategoryButton(
            title: category.title,
            detail: "\(model.count(for: category))",
            symbol: category.symbol,
            tint: tint,
            selected: model.section == category
        ) {
            model.section = category
        }
    }

    private var itemList: some View {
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
                LazyVStack(spacing: 8) {
                    ForEach(model.visibleItems) { item in
                        itemRow(item)
                    }
                }
                .padding(16)
            }
        }
        .background(MacCareTheme.canvas)
    }

    private func itemRow(_ item: ProtectionItem) -> some View {
        HStack(alignment: .top, spacing: 12) {
            if item.removable {
                Button {
                    model.toggle(item)
                } label: {
                    Image(systemName: model.selectedIDs.contains(item.id) ? "checkmark.square.fill" : "square")
                        .foregroundStyle(MacCareTheme.accent)
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .apolloPointer()
            } else {
                Image(systemName: severitySymbol(item.severity))
                    .foregroundStyle(severityColor(item.severity))
                    .frame(width: 22, height: 22)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(item.name)
                        .font(.system(size: 14, weight: .semibold))
                    Text(item.group)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(MacCareTheme.textSecondary)
                    Spacer()
                    if item.itemCount > 1 {
                        Text("\(item.itemCount)")
                            .font(.system(size: 12, weight: .semibold))
                    }
                }
                Text(item.detail)
                    .font(.system(size: 12))
                    .foregroundStyle(MacCareTheme.textSecondary)
                Text(item.path)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(MacCareTheme.textSecondary)
                    .lineLimit(1)
            }
            if item.settingsURL != nil {
                ApolloButton(title: "Open Settings", kind: .secondary) {
                    model.openSettings(for: item)
                }
            }
        }
        .padding(12)
        .background(MacCareTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .filePathMenu(item.path)
    }

    private func summaryCard(_ category: ProtectionCategory, title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 18, weight: .semibold))
            Text(subtitle)
                .font(.system(size: 13))
                .foregroundStyle(MacCareTheme.textSecondary)
            Spacer()
            ApolloButton(title: "Review", kind: .primary) {
                model.openManager(category)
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

    private var configureSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Configure Scan")
                .font(.system(size: 20, weight: .semibold))
            Toggle("Privacy traces and recent lists", isOn: $settings.scanProtectionPrivacy)
            Toggle("Browser history and cookies", isOn: $settings.scanProtectionBrowsers)
            Toggle("Application permissions", isOn: $settings.scanProtectionPermissions)
            Toggle("System security status", isOn: $settings.scanProtectionSystem)
            Toggle("Sharing, ports, and SSH access", isOn: $settings.scanProtectionAccess)
            Toggle("Quarantined downloads", isOn: $settings.scanProtectionDownloads)
            Toggle("XProtect status", isOn: $settings.scanProtectionXProtect)
            Text("Bahram stays on this Mac. It does not upload files or contact outside services.")
                .font(.system(size: 12))
                .foregroundStyle(MacCareTheme.textSecondary)
            HStack {
                Spacer()
                ApolloButton(title: "Done", kind: .primary) {
                    model.showConfigure = false
                }
            }
        }
        .toggleStyle(.checkbox)
        .padding(24)
        .frame(width: 420)
    }

    private var bahramHero: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 42, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.78, green: 0.42, blue: 0.46), Color(red: 0.62, green: 0.22, blue: 0.34)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 220, height: 220)
            Image(systemName: "hand.raised.fill")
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

    private func severitySymbol(_ severity: ProtectionSeverity) -> String {
        switch severity {
        case .ok: return "checkmark.circle.fill"
        case .info: return "info.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .critical: return "xmark.octagon.fill"
        }
    }

    private func severityColor(_ severity: ProtectionSeverity) -> Color {
        switch severity {
        case .ok: return Color(red: 0.28, green: 0.62, blue: 0.42)
        case .info: return MacCareTheme.icon
        case .warning: return Color(red: 0.82, green: 0.58, blue: 0.22)
        case .critical: return Color(red: 0.78, green: 0.28, blue: 0.32)
        }
    }
}
