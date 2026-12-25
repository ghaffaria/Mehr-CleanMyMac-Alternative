import Foundation
import MacCareCore
import SwiftUI

@MainActor
final class SoroushModel: ObservableObject {
    @Published var snapshot = SystemSnapshot()
    @Published var isLive = false

    private let sampler = SystemMetricsSampler()
    private var timer: Timer?

    func start() {
        guard timer == nil else { return }
        isLive = true
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        isLive = false
    }

    func refresh() {
        snapshot = sampler.sample()
    }
}

enum SoroushFormat {
    static func percent(_ value: Double) -> String {
        "\(Int((value * 100).rounded()))%"
    }

    static func rate(_ bytesPerSecond: Double) -> String {
        let value = max(bytesPerSecond, 0)
        if value >= 1_000_000 {
            return String(format: "%.1f MB/s", value / 1_000_000)
        }
        if value >= 1_000 {
            return String(format: "%.0f KB/s", value / 1_000)
        }
        return String(format: "%.0f B/s", value)
    }

    static func uptime(_ interval: TimeInterval) -> String {
        let total = Int(interval)
        let days = total / 86_400
        let hours = (total % 86_400) / 3_600
        let minutes = (total % 3_600) / 60
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(minutes)m" }
        return "\(minutes)m"
    }
}
