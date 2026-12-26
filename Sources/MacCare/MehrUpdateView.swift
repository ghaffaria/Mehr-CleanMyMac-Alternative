import AppKit
import MacCareCore
import SwiftUI

struct MehrUpdateView: View {
    @State private var message = "Checks GitHub and restarts Mehr if an update is available."
    @State private var isUpdating = false
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                ApolloButton(title: "Update", systemImage: "arrow.triangle.2.circlepath",
                             enabled: !isUpdating) {
                    isUpdating = true
                    failed = false
                    Task { await update() }
                }
                Text(AppInfo.versionLabel)
                    .foregroundStyle(MacCareTheme.textSecondary)
                if isUpdating {
                    ProgressView().controlSize(.small)
                }
                if failed {
                    ApolloButton(title: "Open GitHub Release", systemImage: "arrow.up.right") {
                        NSWorkspace.shared.open(MehrUpdate.releasesURL)
                    }
                }
            }
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(failed ? Color.red : MacCareTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func update() async {
        defer { isUpdating = false }
        message = "Checking GitHub for updates…"
        do {
            guard let release = try await MehrUpdate.latest(after: AppInfo.version) else {
                message = "Mehr is up to date."
                return
            }
            message = "Downloading and verifying Mehr \(release.version)…"
            try await release.downloadAndInstall(at: Bundle.main.bundleURL) { url in
                message = "Restarting Mehr…"
                let configuration = NSWorkspace.OpenConfiguration()
                configuration.createsNewApplicationInstance = true
                configuration.allowsRunningApplicationSubstitution = false
                let app = try await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
                guard app.processIdentifier != ProcessInfo.processInfo.processIdentifier, !app.isTerminated else {
                    throw CocoaError(.executableLoad)
                }
            }
            NSApp.terminate(nil)
        } catch {
            failed = true
            message = error.localizedDescription
        }
    }
}
