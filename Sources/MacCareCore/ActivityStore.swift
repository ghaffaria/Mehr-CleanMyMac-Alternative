import Foundation

public final class ActivityStore: @unchecked Sendable {
    public static let shared = ActivityStore()

    private let lock = NSLock()
    public var home: URL

    public init(home: URL = URL(fileURLWithPath: NSHomeDirectory())) {
        self.home = home
    }

    public func load() -> [ActivityEvent] {
        lock.lock()
        defer { lock.unlock() }
        guard let data = try? Data(contentsOf: fileURL),
              let events = try? JSONDecoder().decode([ActivityEvent].self, from: data) else {
            return []
        }
        return events.sorted { $0.date > $1.date }
    }

    public func record(_ event: ActivityEvent) {
        lock.lock()
        defer { lock.unlock() }
        var events = (try? Data(contentsOf: fileURL)).flatMap { try? JSONDecoder().decode([ActivityEvent].self, from: $0) } ?? []
        events.append(event)
        if events.count > 500 {
            events = Array(events.suffix(500))
        }
        let folder = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(events) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    private var fileURL: URL {
        home.appendingPathComponent("Library/Application Support/Mehr/activity.json")
    }
}
