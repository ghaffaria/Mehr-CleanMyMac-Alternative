import Foundation

public enum JunkTrashService {
    public static func allowedRoots(home: URL) -> [String] {
        [
            home.appendingPathComponent("Library/Caches").path,
            home.appendingPathComponent("Library/Logs").path,
            home.appendingPathComponent("Library/Application Support/Cursor").path,
            home.appendingPathComponent("Library/Application Support/Claude").path,
            home.appendingPathComponent("Library/Application Support/Codex").path,
            home.appendingPathComponent("Library/Application Support/Antigravity").path,
            home.appendingPathComponent("Library/Application Support/LM Studio").path,
            home.appendingPathComponent("Library/Developer/Xcode").path,
            home.appendingPathComponent("Library/Developer/CoreSimulator/Caches").path,
            home.appendingPathComponent("Library/Containers/com.docker.docker").path,
            home.appendingPathComponent("Library/Containers/com.apple.mail/Data/Library/Mail Downloads").path,
            home.appendingPathComponent("Library/Mail Downloads").path,
            home.appendingPathComponent("Library/pnpm").path,
            home.appendingPathComponent(".Trash").path,
            home.appendingPathComponent(".codex/cache").path,
            home.appendingPathComponent(".gemini").path,
            home.appendingPathComponent(".ollama/models").path,
            home.appendingPathComponent(".lmstudio/models").path,
            home.appendingPathComponent(".cache").path,
            home.appendingPathComponent(".opencode").path,
            home.appendingPathComponent(".npm").path,
            home.appendingPathComponent(".bun/install/cache").path,
            home.appendingPathComponent(".gradle/caches").path,
            home.appendingPathComponent(".gradle/wrapper/dists").path,
            home.appendingPathComponent(".cargo/registry").path,
            home.appendingPathComponent(".cargo/git").path,
            home.appendingPathComponent("go/pkg/mod").path,
            home.appendingPathComponent(".pub-cache/hosted").path,
            home.appendingPathComponent(".pub-cache/git").path,
            home.appendingPathComponent(".m2/repository").path,
            home.appendingPathComponent(".nuget/packages").path,
            home.appendingPathComponent(".local/share/NuGet/http-cache").path,
            home.appendingPathComponent(".local/share/pnpm/store").path,
            home.appendingPathComponent(".docker").path
        ]
    }

    public static func canTrash(_ item: JunkItem, home: URL) -> Bool {
        let path = URL(fileURLWithPath: item.path).standardizedFileURL.path
        let homePath = home.standardizedFileURL.path
        if path == homePath { return false }
        if item.category == .nodeModules || item.category == .rustTargets {
            let name = URL(fileURLWithPath: path).lastPathComponent
            let expected = item.category == .nodeModules ? "node_modules" : "target"
            guard name == expected else { return false }
            guard path.hasPrefix(homePath + "/") else { return false }
            if path.contains("/Library/") { return false }
            return true
        }
        return allowedRoots(home: home).contains { root in
            let standardized = URL(fileURLWithPath: root).standardizedFileURL.path
            return path == standardized || path.hasPrefix(standardized + "/")
        }
    }

    @discardableResult
    public static func moveToTrash(_ item: JunkItem, home: URL) throws -> [ReceiptItem] {
        guard canTrash(item, home: home) else {
            throw TrashError.protectedPath(item.path)
        }

        if item.category == .aiJunk {
            let paths = item.detail.split(separator: "\n").map(String.init)
            let targets = paths.isEmpty ? [item.path] : paths
            var receipts: [ReceiptItem] = []
            for path in targets {
                let child = JunkItem(name: item.name, path: path, size: item.size, category: item.category, detail: path)
                guard canTrash(child, home: home) else {
                    throw TrashError.protectedPath(path)
                }
                if FileManager.default.fileExists(atPath: path) {
                    let trashURL = try TrashMover.move(URL(fileURLWithPath: path))
                    receipts.append(.trashed(name: URL(fileURLWithPath: path).lastPathComponent, originalPath: path, trashURL: trashURL, bytes: item.size))
                }
            }
            return receipts
        }

        if item.category == .trashBins {
            try FileManager.default.removeItem(at: item.url)
            return [.permanent(name: item.name, originalPath: item.path, bytes: item.size)]
        }

        let trashURL = try TrashMover.move(item.url)
        return [.trashed(name: item.name, originalPath: item.path, trashURL: trashURL, bytes: item.size)]
    }
}
