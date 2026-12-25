import MacCareCore
import SwiftUI

struct KavehView: View {
    @ObservedObject var model: KavehModel
    @ObservedObject var settings: AppSettings

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                pingSection
                HStack(alignment: .top, spacing: 12) {
                    networkCard
                    lookupCard
                }
                HStack(alignment: .top, spacing: 12) {
                    accessCard
                    toolsCard
                }
            }
            .padding(24)
        }
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.42, green: 0.46, blue: 0.52),
                                Color(red: 0.28, green: 0.34, blue: 0.42)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Image(systemName: "wrench.and.screwdriver.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 52, height: 52)

            VStack(alignment: .leading, spacing: 4) {
                Text("Kaveh")
                    .font(.system(size: 32, weight: .semibold))
                Text("My Tools · Network checks and small utilities that do not belong in the other modules.")
                    .font(.system(size: 13))
                    .foregroundStyle(MacCareTheme.textSecondary)
            }
            Spacer()
            ApolloButton(title: model.isPinging ? "Pinging…" : "Ping Now", systemImage: "dot.radiowaves.left.and.right", kind: .primary, enabled: !model.isPinging) {
                model.pingNow()
            }
        }
    }

    private var pingSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Ping")
                .font(.system(size: 18, weight: .semibold))
            Text("Mehr checks both addresses while Kaveh is open. Change them in Settings → Network.")
                .font(.system(size: 12))
                .foregroundStyle(MacCareTheme.textSecondary)
            HStack(spacing: 12) {
                pingCard(title: "Internet", result: model.internetPing, configured: settings.pingInternetHost)
                pingCard(title: "Local", result: model.localPing, configured: settings.pingLocalHost)
            }
        }
    }

    private func pingCard(title: String, result: PingResult, configured: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MacCareTheme.textSecondary)
                Spacer()
                Circle()
                    .fill(result.reachable ? Color(red: 0.28, green: 0.62, blue: 0.42) : Color(red: 0.78, green: 0.32, blue: 0.36))
                    .frame(width: 9, height: 9)
            }
            Text(configured)
                .font(.system(size: 22, weight: .semibold))
            Text(result.message)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(result.reachable ? Color(red: 0.22, green: 0.48, blue: 0.34) : MacCareTheme.textSecondary)
            Text(result.reachable ? "Reachable" : "No reply")
                .font(.system(size: 12))
                .foregroundStyle(MacCareTheme.textSecondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
        .background(MacCareTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(MacCareTheme.hairline)
        )
    }

    private var networkCard: some View {
        toolCard(title: "This Mac on the Network", symbol: "network") {
            labeled("Interface", model.network.interfaceName)
            labeled("Local IP", model.network.localAddress)
            labeled("Gateway", model.network.gateway)
            ApolloButton(title: "Refresh", kind: .secondary) {
                model.refreshStatus()
            }
        }
    }

    private var lookupCard: some View {
        toolCard(title: "DNS Lookup", symbol: "magnifyingglass") {
            TextField("Host name or IP", text: $model.lookupHost)
                .textFieldStyle(.roundedBorder)
            ApolloButton(title: "Look Up", kind: .primary) {
                model.lookup()
            }
            Text(model.lookupResult.isEmpty ? "Resolve a name to its addresses." : model.lookupResult)
                .font(.system(size: 12))
                .foregroundStyle(MacCareTheme.textSecondary)
                .textSelection(.enabled)
        }
    }

    private var accessCard: some View {
        toolCard(title: "Full Disk Access", symbol: "externaldrive.badge.checkmark") {
            Text(model.fullDiskAccess ? "Granted" : "Not granted")
                .font(.system(size: 22, weight: .semibold))
            Text(model.fullDiskAccess
                 ? "Mehr can read protected folders used by the other modules."
                 : "Some scans stay incomplete until Full Disk Access is enabled for Mehr.")
                .font(.system(size: 12))
                .foregroundStyle(MacCareTheme.textSecondary)
            HStack {
                ApolloButton(title: "Check Again", kind: .secondary) {
                    model.refreshStatus()
                }
                ApolloButton(title: "Open Settings", kind: .primary) {
                    model.openFullDiskAccessSettings()
                }
            }
        }
    }

    private var toolsCard: some View {
        toolCard(title: "Utilities", symbol: "sparkles") {
            Text("Screen Cleaning covers the display so you can wipe it. Press Escape or click to leave.")
                .font(.system(size: 12))
                .foregroundStyle(MacCareTheme.textSecondary)
            ApolloButton(title: "Start Screen Cleaning", kind: .primary) {
                ScreenCleanController.shared.start()
            }
            Text(model.keepAwake ? "This Mac will stay awake until you turn this off or leave Kaveh." : "Keep Awake stops idle sleep while you need the Mac to stay on.")
                .font(.system(size: 12))
                .foregroundStyle(MacCareTheme.textSecondary)
            ApolloButton(title: model.keepAwake ? "Allow Sleep" : "Keep Awake", kind: .secondary) {
                model.setKeepAwake(!model.keepAwake)
            }
        }
    }

    private func toolCard<Content: View>(title: String, symbol: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .foregroundStyle(MacCareTheme.accent)
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
            }
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(MacCareTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(MacCareTheme.hairline)
        )
    }

    private func labeled(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(MacCareTheme.textSecondary)
            Spacer()
            Text(value)
                .fontWeight(.semibold)
                .textSelection(.enabled)
        }
        .font(.system(size: 13))
    }
}
