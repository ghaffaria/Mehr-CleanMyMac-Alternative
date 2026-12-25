import AppKit
import MacCareCore

@MainActor
final class MenuBarMonitor: NSObject {
    static let shared = MenuBarMonitor()

    private var item: NSStatusItem?
    private var timer: Timer?
    private let sampler = SystemMetricsSampler()

    func start() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(settingChanged),
            name: .mehrMenuBarMonitorChanged,
            object: nil
        )
        refreshVisibility()
    }

    @objc private func settingChanged() {
        refreshVisibility()
    }

    private func refreshVisibility() {
        if AppSettings.shared.showMenuBarMonitor {
            show()
        } else {
            hide()
        }
    }

    private func show() {
        guard item == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        item.button?.title = "Mehr"
        let menu = NSMenu()
        menu.addItem(withTitle: "Open Mehr", action: #selector(openMehr), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Mehr", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        self.item = item
        update()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.update()
            }
        }
    }

    private func hide() {
        timer?.invalidate()
        timer = nil
        if let item {
            NSStatusBar.system.removeStatusItem(item)
        }
        item = nil
    }

    private func update() {
        let snapshot = sampler.sample()
        let cpu = Int((snapshot.cpuUsage * 100).rounded())
        let memory = Int((snapshot.memoryRatio * 100).rounded())
        let disk = Int((snapshot.diskRatio * 100).rounded())
        let down = SoroushFormat.rate(snapshot.networkInBps)
        let up = SoroushFormat.rate(snapshot.networkOutBps)
        item?.button?.title = "CPU \(cpu)%  MEM \(memory)%  DISK \(disk)%  ↓ \(down)  ↑ \(up)"
    }

    @objc private func openMehr() {
        NotificationCenter.default.post(name: .mehrShowWindow, object: nil)
    }
}
