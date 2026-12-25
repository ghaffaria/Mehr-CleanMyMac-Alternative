import AppKit
import Foundation
import MacCareCore
import SwiftUI

@MainActor
final class KavehModel: ObservableObject {
    @Published var internetPing = PingResult(host: PingHost.defaultInternet, reachable: false, milliseconds: nil, message: "Waiting")
    @Published var localPing = PingResult(host: PingHost.defaultLocal, reachable: false, milliseconds: nil, message: "Waiting")
    @Published var network = LocalNetworkSnapshot(interfaceName: "—", localAddress: "—", gateway: "—")
    @Published var fullDiskAccess = false
    @Published var lookupHost = ""
    @Published var lookupResult = ""
    @Published var keepAwake = false
    @Published var isPinging = false
    @Published var lastPing: Date?

    private var timer: Timer?
    private var awakeProcess: Process?

    func start() {
        refreshStatus()
        pingNow()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.pingNow()
            }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        setKeepAwake(false)
    }

    func refreshStatus() {
        network = LocalNetworkService.snapshot()
        fullDiskAccess = FullDiskAccessService.isGranted()
    }

    func pingNow() {
        guard !isPinging else { return }
        isPinging = true
        let internet = AppSettings.shared.pingInternetHost
        let local = AppSettings.shared.pingLocalHost
        Task.detached {
            let internetResult = PingService.ping(internet)
            let localResult = PingService.ping(local)
            let network = LocalNetworkService.snapshot()
            await MainActor.run {
                self.internetPing = internetResult
                self.localPing = localResult
                self.network = network
                self.lastPing = Date()
                self.isPinging = false
            }
        }
    }

    func lookup() {
        lookupResult = LocalNetworkService.lookup(lookupHost)
    }

    func openFullDiskAccessSettings() {
        let candidates = [
            "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles",
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_AllFiles"
        ]
        for candidate in candidates {
            if let url = URL(string: candidate), NSWorkspace.shared.open(url) {
                return
            }
        }
    }

    func setKeepAwake(_ enabled: Bool) {
        if enabled {
            guard awakeProcess == nil else {
                keepAwake = true
                return
            }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
            process.arguments = ["-dims"]
            do {
                try process.run()
                awakeProcess = process
                keepAwake = true
            } catch {
                keepAwake = false
            }
        } else {
            awakeProcess?.terminate()
            awakeProcess = nil
            keepAwake = false
        }
    }
}
