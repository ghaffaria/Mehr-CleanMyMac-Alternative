import AppKit
import MacCareCore
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @State private var tab: SettingsTab = .general
    @State private var ignoreCategory: IgnoreCategory = .systemJunk
    @State private var selectedIgnorePaths: Set<String> = []
    @State private var pingInternetDraft = ""
    @State private var pingLocalDraft = ""
    @State private var pingSettingsMessage = ""

    var body: some View {
        VStack(spacing: 0) {
            tabBar
            Divider().overlay(MacCareTheme.hairline)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .background(MacCareTheme.canvas)
    }

    private var tabBar: some View {
        HStack(spacing: 18) {
            ForEach(SettingsTab.allCases) { item in
                SettingsTabButton(item: item, selected: tab == item) {
                    tab = item
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var content: some View {
        switch tab {
        case .general:
            generalTab
        case .scanning:
            scanningTab
        case .notifications:
            notificationsTab
        case .menu:
            menuTab
        case .protection:
            protectionTab
        case .network:
            networkTab
        case .ignoreList:
            ignoreTab
        }
    }

    private var generalTab: some View {
        settingsForm {
            sectionTitle("General")
            Toggle("Play sounds for main Mehr actions", isOn: $settings.playSounds)
            Toggle("Show Assistant recommendations", isOn: $settings.showAssistantRecommendations)
            Toggle("Enable custom themes on special occasions", isOn: $settings.enableCustomThemes)
            Toggle("Enable Smart Insights", isOn: $settings.enableSmartInsights)
            Picker("Reduce Motion", selection: $settings.reduceMotion) {
                Text("System").tag("System")
                Text("On").tag("On")
                Text("Off").tag("Off")
            }
            .frame(width: 220)

            sectionTitle("Software Update")
            MehrUpdateView()

            sectionTitle("Analytics")
            Toggle("Enable Analytics", isOn: $settings.enableAnalytics)
            Text("Mehr keeps scan history on this Mac. Analytics stay off unless you turn them on.")
                .font(.system(size: 12))
                .foregroundStyle(MacCareTheme.textSecondary)
        }
    }

    private var scanningTab: some View {
        settingsForm {
            Text("Specify the items you would like to include in your scans:")
                .font(.system(size: 16, weight: .semibold))
            sectionTitle("Anahita · Cleanup")
            Toggle("User Cache Files", isOn: $settings.scanUserCache)
            Toggle("User Log Files", isOn: $settings.scanUserLogs)
            Toggle("AI Junk Files", isOn: $settings.scanAIJunk)
            Toggle("Local Models", isOn: $settings.scanLocalModels)
            Toggle("Xcode Junk", isOn: $settings.scanXcodeJunk)
            Toggle("Homebrew Cache", isOn: $settings.scanHomebrewCache)
            Toggle("Node Cache", isOn: $settings.scanNodeCache)
            Toggle("Dev Tool Caches", isOn: $settings.scanDevToolCaches)
            Toggle("Docker Cache", isOn: $settings.scanDockerCache)
            Toggle("Trash Bins", isOn: $settings.scanTrashBins)
            Toggle("Mail Attachments", isOn: $settings.scanMailAttachments)
            Toggle("node_modules and Rust Targets", isOn: $settings.scanProjectArtifacts)
            sectionTitle("Soroush · Smart Care")
            Toggle("Include Cleanup status on the Soroush dashboard", isOn: $settings.scanCleanupInSmartCare)
            Text("Email Cleanup and Cloud Cleanup are not part of this app.")
                .font(.system(size: 12))
                .foregroundStyle(MacCareTheme.textSecondary)
        }
    }

    private var protectionTab: some View {
        settingsForm {
            Text("Choose what Bahram includes in a Protection scan:")
                .font(.system(size: 16, weight: .semibold))
            sectionTitle("Bahram · Protection")
            Toggle("Privacy traces and recent lists", isOn: $settings.scanProtectionPrivacy)
            Toggle("Browser history and cookies", isOn: $settings.scanProtectionBrowsers)
            Toggle("Application permissions", isOn: $settings.scanProtectionPermissions)
            Toggle("System security status", isOn: $settings.scanProtectionSystem)
            Toggle("Sharing, ports, and SSH access", isOn: $settings.scanProtectionAccess)
            Toggle("Quarantined downloads", isOn: $settings.scanProtectionDownloads)
            Toggle("XProtect status", isOn: $settings.scanProtectionXProtect)
            Text("These checks stay on this Mac. Bahram does not scan for malware and does not contact outside services.")
                .font(.system(size: 12))
                .foregroundStyle(MacCareTheme.textSecondary)
        }
    }

    private var notificationsTab: some View {
        settingsForm {
            sectionTitle("General")
            HStack {
                Toggle("Remind to run regular Smart Care", isOn: $settings.remindSmartCare)
                Picker("", selection: $settings.smartCareInterval) {
                    Text("Daily").tag("Daily")
                    Text("Weekly").tag("Weekly")
                    Text("Monthly").tag("Monthly")
                }
                .frame(width: 120)
            }
            HStack {
                Toggle("Notify if Trash size exceeds", isOn: $settings.notifyTrashSize)
                Picker("", selection: $settings.trashSizeLimitGB) {
                    Text("1 GB").tag(1)
                    Text("2 GB").tag(2)
                    Text("5 GB").tag(5)
                    Text("10 GB").tag(10)
                }
                .frame(width: 110)
            }

            sectionTitle("Disk Space")
            HStack {
                Toggle("Warn when free space is less than", isOn: $settings.warnLowDisk)
                Picker("", selection: $settings.lowDiskLimitGB) {
                    Text("20 GB").tag(20)
                    Text("50 GB").tag(50)
                    Text("100 GB").tag(100)
                    Text("200 GB").tag(200)
                }
                .frame(width: 110)
            }
            Toggle("Notify when a drive is connected to the Mac", isOn: $settings.notifyDriveConnected)
        }
    }

    private var menuTab: some View {
        settingsForm {
            sectionTitle("Mehr Menu")
            Text("Quick access to disk status and the modules that are ready now.")
                .foregroundStyle(MacCareTheme.textSecondary)
            Toggle("Open at Login", isOn: $settings.openAtLogin)
            Toggle("Enable recommendations", isOn: $settings.enableMenuRecommendations)
            Toggle("Show live CPU, memory, disk, and network in the menu bar", isOn: $settings.showMenuBarMonitor)
            Text("The menu bar monitor keeps updating after the Mehr window is closed. Quit Mehr from the menu bar item.")
                .foregroundStyle(MacCareTheme.textSecondary)
            sectionTitle("External Drives")
            Toggle("Show external drives in Khorshid", isOn: $settings.showExternalDrives)
        }
    }

    private var networkTab: some View {
        settingsForm {
            sectionTitle("Kaveh Ping Targets")
            Text("Kaveh pings these two addresses while it is open. The first is the internet check. The second is the local or office check.")
                .foregroundStyle(MacCareTheme.textSecondary)
            Text("Internet address")
                .font(.system(size: 13, weight: .semibold))
            TextField("8.8.8.8", text: $pingInternetDraft)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 320)
            Text("Local address")
                .font(.system(size: 13, weight: .semibold))
            TextField("192.168.1.1", text: $pingLocalDraft)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 320)
            HStack {
                ApolloButton(title: "Save", kind: .primary) {
                    savePingHosts()
                }
                ApolloButton(title: "Reset Defaults", kind: .secondary) {
                    pingInternetDraft = PingHost.defaultInternet
                    pingLocalDraft = PingHost.defaultLocal
                    savePingHosts()
                }
            }
            if !pingSettingsMessage.isEmpty {
                Text(pingSettingsMessage)
                    .foregroundStyle(MacCareTheme.textSecondary)
            }
        }
        .onAppear {
            pingInternetDraft = settings.pingInternetHost
            pingLocalDraft = settings.pingLocalHost
        }
    }

    private func savePingHosts() {
        let internet = PingHost.normalized(pingInternetDraft)
        let local = PingHost.normalized(pingLocalDraft)
        guard PingHost.isValid(internet), PingHost.isValid(local) else {
            pingSettingsMessage = "Use an IP address or host name with letters, numbers, dots, or hyphens."
            return
        }
        settings.pingInternetHost = internet
        settings.pingLocalHost = local
        pingInternetDraft = internet
        pingLocalDraft = local
        pingSettingsMessage = "Saved. Kaveh will use these addresses on the next ping."
    }

    private var ignoreTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("View and manage the items that were earlier excluded from scan results:")
                .font(.system(size: 14, weight: .semibold))
            HStack(spacing: 12) {
                List(IgnoreCategory.allCases, selection: $ignoreCategory) { category in
                    Text(category.title).tag(category)
                }
                .frame(width: 180)
                .scrollContentBackground(.hidden)

                VStack(spacing: 0) {
                    List(settings.ignoreItems[ignoreCategory] ?? [], id: \.self, selection: $selectedIgnorePaths) { path in
                        Text(path)
                            .font(.system(size: 12, design: .monospaced))
                    }
                    .scrollContentBackground(.hidden)
                    HStack {
                        Spacer()
                        ApolloButton(title: "+", kind: .secondary) { addIgnorePath() }
                        ApolloButton(title: "-", kind: .secondary, enabled: !selectedIgnorePaths.isEmpty) {
                            settings.removeIgnorePaths(Array(selectedIgnorePaths), category: ignoreCategory)
                            selectedIgnorePaths = []
                        }
                    }
                    .padding(8)
                }
                .background(MacCareTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            Text("All changes take effect after a new scan.")
                .font(.system(size: 12))
                .foregroundStyle(.orange.opacity(0.9))
        }
        .padding(22)
    }

    private func settingsForm<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                content()
            }
            .toggleStyle(.checkbox)
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 15, weight: .semibold))
            .padding(.top, 8)
    }

}

private struct SettingsTabButton: View {
    let item: SettingsTab
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: item.symbol)
                    .font(.system(size: 18, weight: .semibold))
                Text(item.title)
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(selected || hovering ? MacCareTheme.accent : MacCareTheme.textSecondary)
            .frame(width: 78)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? MacCareTheme.accentSoft : (hovering ? MacCareTheme.canvasAlt : Color.white.opacity(0.7)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(MacCareTheme.hairline)
            )
        }
        .buttonStyle(.plain)
        .apolloPointer()
        .onHover { hovering = $0 }
    }
}

extension SettingsView {
    private func addIgnorePath() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = "Ignore"
        if panel.runModal() == .OK {
            for url in panel.urls {
                settings.addIgnorePath(url.path, category: ignoreCategory)
            }
        }
    }
}
