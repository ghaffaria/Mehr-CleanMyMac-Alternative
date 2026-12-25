import Foundation
import MacCareCore
import SwiftUI

struct ZurvanRecommendation: Identifiable {
    let id: String
    let title: String
    let detail: String
    let button: String
    let module: AppModule
}

@MainActor
final class ZurvanModel: ObservableObject {
    @Published var events: [ActivityEvent] = []
    @Published var volume: VolumeInfo?
    @Published var filter: ActivityModule?
    @Published var showAllRecommendations = false
    @Published var infoTitle: String?
    @Published var infoText: String?
    @Published var receipts: [CleanupReceipt] = []
    @Published var selectedReceiptID: UUID?
    @Published var pendingPutBack: ReceiptItem?
    @Published var receiptMessage: String?

    let home: URL

    init(home: URL = URL(fileURLWithPath: NSHomeDirectory())) {
        self.home = home
    }

    var visibleEvents: [ActivityEvent] {
        guard let filter else { return events }
        return events.filter { $0.module == filter }
    }

    var cleanedBytes: Int64 {
        events.filter { $0.kind == .cleanup }.reduce(0) { $0 + $1.bytes }
    }

    var savedSeconds: Int {
        events.reduce(0) { $0 + $1.savedSeconds }
    }

    var scanCount: Int {
        events.filter { $0.kind == .scan }.count
    }

    var cleanupCount: Int {
        events.filter { $0.kind == .cleanup }.count
    }

    var maintenanceCount: Int {
        events.filter { $0.kind == .maintenance }.count
    }

    var lastActivity: Date? {
        events.first?.date
    }

    var freeRatio: Double {
        guard let volume, volume.totalBytes > 0 else { return 0 }
        return Double(volume.availableBytes) / Double(volume.totalBytes)
    }

    var health: MacHealthLevel {
        guard let volume, volume.totalBytes > 0 else { return .fair }
        return MacHealthLevel.from(freeRatio: Double(volume.availableBytes) / Double(volume.totalBytes))
    }

    var recommendations: [ZurvanRecommendation] {
        var items: [ZurvanRecommendation] = []
        let lastCleanup = events.first { $0.kind == .cleanup }?.date
        if lastCleanup == nil || Date().timeIntervalSince(lastCleanup!) > 14 * 24 * 60 * 60 {
            items.append(
                ZurvanRecommendation(
                    id: "cleanup",
                    title: "It's time to care for your Mac",
                    detail: "No recent cleanup is recorded. Review caches and logs in Anahita before anything moves to Trash.",
                    button: "Open Anahita",
                    module: .cleanup
                )
            )
        }
        if let volume, volume.totalBytes > 0, Double(volume.availableBytes) / Double(volume.totalBytes) < 0.15 {
            items.append(
                ZurvanRecommendation(
                    id: "space",
                    title: "Disk space is getting tight",
                    detail: "Less than 15% of \(volume.name) is free. Use Khorshid to see what is taking the space.",
                    button: "Open Khorshid",
                    module: .spaceLens
                )
            )
        }
        if events.first(where: { $0.module == .zamyad }) == nil {
            items.append(
                ZurvanRecommendation(
                    id: "clutter",
                    title: "Review large and duplicate files",
                    detail: "Zamyad can find large, old, duplicate, and leftover files, plus similar images and device backups.",
                    button: "Open Zamyad",
                    module: .myClutter
                )
            )
        }
        if events.first(where: { $0.module == .jamshid }) == nil {
            items.append(
                ZurvanRecommendation(
                    id: "apps",
                    title: "Review unused applications",
                    detail: "Jamshid lists installed apps and leftovers so you can review them before removal.",
                    button: "Open Jamshid",
                    module: .applications
                )
            )
        }
        if events.first(where: { $0.module == .vayu }) == nil {
            items.append(
                ZurvanRecommendation(
                    id: "performance",
                    title: "Review login and background items",
                    detail: "Vayu shows what starts with your Mac and which programs are missing.",
                    button: "Open Vayu",
                    module: .performance
                )
            )
        }
        if events.first(where: { $0.module == .bahram }) == nil {
            items.append(
                ZurvanRecommendation(
                    id: "protection",
                    title: "Review privacy and local access",
                    detail: "Bahram checks recent traces, app permissions, sharing, and other local security settings.",
                    button: "Open Bahram",
                    module: .protection
                )
            )
        }
        return items
    }

    var selectedReceipt: CleanupReceipt? {
        receipts.first { $0.id == selectedReceiptID } ?? receipts.first
    }

    func refresh() {
        ActivityStore.shared.home = home
        ReceiptStore.shared.home = home
        events = ActivityStore.shared.load()
        ReceiptStore.shared.markMissingTrashItems()
        receipts = ReceiptStore.shared.load()
        if selectedReceiptID == nil {
            selectedReceiptID = receipts.first?.id
        }
        volume = VolumeService.mountedVolumes().first { $0.path == "/" } ?? VolumeService.mountedVolumes().first
    }

    func requestPutBack(_ item: ReceiptItem) {
        guard item.canPutBack else { return }
        pendingPutBack = item
    }

    func confirmPutBack() {
        guard let item = pendingPutBack, let receipt = selectedReceipt else { return }
        pendingPutBack = nil
        do {
            try PutBackService.restore(item)
            ReceiptStore.shared.markRestored(receiptID: receipt.id, itemID: item.id)
            receiptMessage = "Put \(item.name) back in its original location."
            refresh()
        } catch {
            receiptMessage = error.localizedDescription
        }
    }

    func bytes(for category: ActivityCategory) -> Int64 {
        events.filter { $0.category == category && $0.kind == .cleanup }.reduce(0) { $0 + $1.bytes }
    }

    func seconds(for category: ActivityCategory) -> Int {
        events.filter { $0.category == category }.reduce(0) { $0 + $1.savedSeconds }
    }

    func exportCSV() {
        var rows = [["Date", "Module", "Kind", "Category", "Title", "Items", "Bytes", "Saved Seconds", "Detail"]]
        let formatter = ISO8601DateFormatter()
        for event in events {
            rows.append([
                formatter.string(from: event.date),
                event.module.title,
                event.kind.rawValue,
                event.category.title,
                event.title,
                "\(event.itemCount)",
                "\(event.bytes)",
                "\(event.savedSeconds)",
                event.detail
            ])
        }
        for receipt in receipts {
            for item in receipt.items {
                rows.append([
                    formatter.string(from: receipt.date),
                    receipt.module.title,
                    "receipt",
                    item.disposition.title,
                    item.name,
                    "1",
                    "\(item.bytes)",
                    "0",
                    item.originalPath
                ])
            }
        }
        FileActions.exportCSV(suggestedName: "Mehr-Zurvan.csv", rows: rows)
    }
}

enum ZurvanFormat {
    static func duration(_ seconds: Int) -> String {
        let days = seconds / 86_400
        let hours = (seconds % 86_400) / 3_600
        let minutes = (seconds % 3_600) / 60
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(minutes)m" }
        return "\(minutes)m"
    }

    static func relative(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}
