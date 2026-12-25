import Foundation

public struct JunkScanOptions: Sendable {
    public var includeUserCache: Bool
    public var includeUserLogs: Bool
    public var includeAIJunk: Bool
    public var includeLocalModels: Bool
    public var includeXcodeJunk: Bool
    public var includeHomebrewCache: Bool
    public var includeNodeCache: Bool
    public var includeDevToolCaches: Bool
    public var includeDockerCache: Bool
    public var includeTrashBins: Bool
    public var includeMailAttachments: Bool
    public var includeProjectArtifacts: Bool
    public var ignoreList: [String]
    public var maxConcurrency: Int

    public init(
        includeUserCache: Bool = true,
        includeUserLogs: Bool = true,
        includeAIJunk: Bool = true,
        includeLocalModels: Bool = true,
        includeXcodeJunk: Bool = true,
        includeHomebrewCache: Bool = true,
        includeNodeCache: Bool = true,
        includeDevToolCaches: Bool = true,
        includeDockerCache: Bool = true,
        includeTrashBins: Bool = true,
        includeMailAttachments: Bool = true,
        includeProjectArtifacts: Bool = true,
        ignoreList: [String] = [],
        maxConcurrency: Int = max(4, ProcessInfo.processInfo.activeProcessorCount)
    ) {
        self.includeUserCache = includeUserCache
        self.includeUserLogs = includeUserLogs
        self.includeAIJunk = includeAIJunk
        self.includeLocalModels = includeLocalModels
        self.includeXcodeJunk = includeXcodeJunk
        self.includeHomebrewCache = includeHomebrewCache
        self.includeNodeCache = includeNodeCache
        self.includeDevToolCaches = includeDevToolCaches
        self.includeDockerCache = includeDockerCache
        self.includeTrashBins = includeTrashBins
        self.includeMailAttachments = includeMailAttachments
        self.includeProjectArtifacts = includeProjectArtifacts
        self.ignoreList = ignoreList
        self.maxConcurrency = maxConcurrency
    }
}

public actor JunkScanner {
    private var cancelFlag = ScanCancelFlag()
    private let options: JunkScanOptions

    public init(options: JunkScanOptions = JunkScanOptions()) {
        self.options = options
    }

    public func cancel() {
        cancelFlag.cancel()
    }

    public func scan(
        home: URL,
        progress: (@Sendable (ScanProgress) -> Void)? = nil
    ) async throws -> JunkScanResult {
        cancelFlag = ScanCancelFlag()
        let options = self.options
        let flag = cancelFlag
        return try await Task.detached(priority: .userInitiated) {
            try await JunkWalker(home: home, options: options, cancelFlag: flag, progress: progress).scan()
        }.value
    }
}

private struct JunkWalker: Sendable {
    let home: URL
    let options: JunkScanOptions
    let cancelFlag: ScanCancelFlag
    let progressBox: ScanProgressBox

    init(
        home: URL,
        options: JunkScanOptions,
        cancelFlag: ScanCancelFlag,
        progress: (@Sendable (ScanProgress) -> Void)?
    ) {
        self.home = home
        self.options = options
        self.cancelFlag = cancelFlag
        self.progressBox = ScanProgressBox(progress: progress, reportEvery: 200)
    }

    func scan() async throws -> JunkScanResult {
        var items: [JunkItem] = []

        if options.includeUserCache {
            items += try await scanChildren(
                of: home.appendingPathComponent("Library/Caches"),
                category: .userCache
            )
        }
        if options.includeUserLogs {
            items += try await scanChildren(
                of: home.appendingPathComponent("Library/Logs"),
                category: .userLogs
            )
        }
        if options.includeAIJunk {
            items += try await scanAIJunk()
        }
        if options.includeLocalModels {
            items += try await scanLocalModels()
        }
        if options.includeXcodeJunk {
            items += try await scanNamedRoots(Self.xcodeRoots, category: .xcodeJunk)
        }
        if options.includeHomebrewCache {
            items += try await scanNamedRoots(Self.homebrewRoots, category: .homebrewCache)
        }
        if options.includeNodeCache {
            items += try await scanNamedRoots(Self.nodeRoots, category: .nodeCache)
        }
        if options.includeDevToolCaches {
            items += try await scanDevToolCaches()
        }
        if options.includeDockerCache {
            items += try await scanNamedRoots(Self.dockerRoots, category: .dockerCache)
        }
        if options.includeTrashBins {
            items += try await scanTrash()
        }
        if options.includeMailAttachments {
            items += try await scanMailAttachments()
        }
        if options.includeProjectArtifacts {
            items += try scanProjectArtifacts()
        }

        if cancelFlag.isCancelled || Task.isCancelled {
            throw ScanError.cancelled
        }

        return JunkScanResult(
            items: items.filter { $0.size > 0 }.sorted { $0.size > $1.size },
            skippedCount: progressBox.skipped
        )
    }

    private func scanChildren(of directory: URL, category: JunkCategory) async throws -> [JunkItem] {
        try checkCancelled()
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        let children: [URL]
        do {
            children = try FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: ScanSupport.resourceKeys,
                options: [.skipsHiddenFiles]
            )
        } catch {
            progressBox.add(files: 0, bytes: 0, skipped: 1, path: directory.path)
            return []
        }

        let visible = children.filter { child in
            if ScanSupport.isIgnored(child.path, ignoreList: options.ignoreList) { return false }
            if category == .userCache && Self.reservedCacheNames.contains(child.lastPathComponent) { return false }
            return true
        }
        return try await sizeItems(visible, category: category) { url, size in
            JunkItem(name: url.lastPathComponent, path: url.path, size: size, category: category, detail: url.path)
        }
    }

    private func scanAIJunk() async throws -> [JunkItem] {
        let roots: [(String, String)] = [
            ("Cursor", "Library/Application Support/Cursor/Cache"),
            ("Cursor", "Library/Application Support/Cursor/CachedData"),
            ("Cursor", "Library/Application Support/Cursor/Code Cache"),
            ("Cursor", "Library/Application Support/Cursor/GPUCache"),
            ("Cursor", "Library/Application Support/Cursor/CachedExtensionVSIXs"),
            ("Claude", "Library/Application Support/Claude/Cache"),
            ("Claude", "Library/Application Support/Claude/Code Cache"),
            ("Claude", "Library/Application Support/Claude/GPUCache"),
            ("Claude", "Library/Application Support/Claude/DawnGraphiteCache"),
            ("Claude", "Library/Caches/Claude"),
            ("Codex", "Library/Application Support/Codex/Cache"),
            ("Codex", "Library/Application Support/Codex/Code Cache"),
            ("Codex", "Library/Application Support/Codex/GPUCache"),
            ("Codex", ".codex/cache"),
            ("Gemini", ".gemini/cache"),
            ("Gemini", "Library/Caches/Gemini"),
            ("Antigravity", "Library/Application Support/Antigravity/Cache"),
            ("Antigravity", "Library/Application Support/Antigravity/Code Cache"),
            ("Antigravity", "Library/Application Support/Antigravity/GPUCache"),
            ("LM Studio", "Library/Application Support/LM Studio/Cache"),
            ("LM Studio", "Library/Application Support/LM Studio/Code Cache"),
            ("LM Studio", "Library/Application Support/LM Studio/GPUCache"),
            ("OpenCode", ".opencode/cache"),
            ("OpenCode", "Library/Caches/OpenCode")
        ]

        let existing = roots.compactMap { name, relative -> (String, URL)? in
            let url = home.appendingPathComponent(relative)
            guard FileManager.default.fileExists(atPath: url.path) else { return nil }
            guard !ScanSupport.isIgnored(url.path, ignoreList: options.ignoreList) else { return nil }
            return (name, url)
        }

        let sized = try await withThrowingTaskGroup(of: (String, String, Int64).self) { group in
            var iterator = existing.makeIterator()
            var inFlight = 0
            var results: [(String, String, Int64)] = []

            func enqueueNext() {
                guard inFlight < options.maxConcurrency, let next = iterator.next() else { return }
                inFlight += 1
                group.addTask {
                    try self.checkCancelled()
                    let measured = ScanSupport.directorySize(of: next.1, cancelFlag: self.cancelFlag, progress: self.progressBox)
                    if measured.skipped > 0 {
                        self.progressBox.add(files: 0, bytes: 0, skipped: measured.skipped, path: next.1.path)
                    }
                    return (next.0, next.1.path, measured.size)
                }
            }

            for _ in 0..<min(options.maxConcurrency, existing.count) {
                enqueueNext()
            }
            while let item = try await group.next() {
                inFlight -= 1
                results.append(item)
                enqueueNext()
            }
            return results
        }

        var grouped: [String: Int64] = [:]
        var paths: [String: [String]] = [:]
        for (name, path, size) in sized {
            grouped[name, default: 0] += size
            paths[name, default: []].append(path)
        }

        return grouped.compactMap { name, size in
            guard size > 0 else { return nil }
            return JunkItem(
                name: name,
                path: paths[name]?.first ?? home.appendingPathComponent(name).path,
                size: size,
                category: .aiJunk,
                detail: paths[name]?.joined(separator: "\n") ?? ""
            )
        }
    }

    private func scanLocalModels() async throws -> [JunkItem] {
        var items: [JunkItem] = []
        items += try scanOllamaModels()
        items += try await scanLMStudioModels()
        return items
    }

    private func scanOllamaModels() throws -> [JunkItem] {
        let manifests = home.appendingPathComponent(".ollama/models/manifests")
        guard FileManager.default.fileExists(atPath: manifests.path) else { return [] }
        guard let enumerator = FileManager.default.enumerator(
            at: manifests,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            progressBox.add(files: 0, bytes: 0, skipped: 1, path: manifests.path)
            return []
        }

        var items: [JunkItem] = []
        for case let file as URL in enumerator {
            try checkCancelled()
            let values = try? file.resourceValues(forKeys: [.isRegularFileKey])
            guard values?.isRegularFile == true else { continue }
            if ScanSupport.isIgnored(file.path, ignoreList: options.ignoreList) { continue }
            let relative = file.path.replacingOccurrences(of: manifests.path + "/", with: "")
            let name = relative
                .replacingOccurrences(of: "registry.ollama.ai/library/", with: "")
                .replacingOccurrences(of: "/", with: ":")
            let size = ollamaManifestSize(file)
            progressBox.add(files: 1, bytes: size, path: file.path)
            items.append(
                JunkItem(
                    name: name,
                    path: file.path,
                    size: size,
                    category: .localModels,
                    detail: "Ollama · \(relative)"
                )
            )
        }
        return items
    }

    private func ollamaManifestSize(_ manifest: URL) -> Int64 {
        guard let data = try? Data(contentsOf: manifest),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            progressBox.add(files: 0, bytes: 0, skipped: 1, path: manifest.path)
            return 0
        }

        var size: Int64 = 0
        var parts: [[String: Any]] = []
        if let config = json["config"] as? [String: Any] {
            parts.append(config)
        }
        parts += json["layers"] as? [[String: Any]] ?? []

        let blobs = home.appendingPathComponent(".ollama/models/blobs")
        for part in parts {
            if let value = part["size"] as? Int64 {
                size += value
            } else if let value = part["size"] as? Int {
                size += Int64(value)
            } else if let digest = part["digest"] as? String {
                let blob = blobs.appendingPathComponent(digest.replacingOccurrences(of: ":", with: "-"))
                size += ScanSupport.directorySize(of: blob, cancelFlag: cancelFlag, progress: progressBox).size
            }
        }
        return size
    }

    private func scanLMStudioModels() async throws -> [JunkItem] {
        let candidates = [
            home.appendingPathComponent(".lmstudio/models"),
            home.appendingPathComponent(".cache/lm-studio/models"),
            home.appendingPathComponent("Library/Application Support/LM Studio/models")
        ]
        var items: [JunkItem] = []
        for root in candidates where FileManager.default.fileExists(atPath: root.path) {
            let found = try await scanChildren(of: root, category: .localModels)
            items += found.map { item in
                var copy = item
                copy.detail = "LM Studio · \(item.path)"
                return copy
            }
        }
        return items
    }

    private func sizeItems(
        _ urls: [URL],
        category: JunkCategory,
        makeItem: @escaping @Sendable (URL, Int64) -> JunkItem
    ) async throws -> [JunkItem] {
        try await withThrowingTaskGroup(of: JunkItem.self) { group in
            var iterator = urls.makeIterator()
            var inFlight = 0
            var items: [JunkItem] = []

            func enqueueNext() {
                guard inFlight < options.maxConcurrency, let url = iterator.next() else { return }
                inFlight += 1
                group.addTask {
                    try self.checkCancelled()
                    let measured = ScanSupport.directorySize(of: url, cancelFlag: self.cancelFlag, progress: self.progressBox)
                    if measured.skipped > 0 {
                        self.progressBox.add(files: 0, bytes: 0, skipped: measured.skipped, path: url.path)
                    }
                    return makeItem(url, measured.size)
                }
            }

            for _ in 0..<min(options.maxConcurrency, urls.count) {
                enqueueNext()
            }
            while let item = try await group.next() {
                inFlight -= 1
                items.append(item)
                enqueueNext()
            }
            return items
        }
    }

    private func checkCancelled() throws {
        if cancelFlag.isCancelled || Task.isCancelled {
            throw ScanError.cancelled
        }
    }

    private static let reservedCacheNames: Set<String> = [
        "Homebrew", "go-build", "pip", "uv", "pypoetry", "CocoaPods", "org.swift.swiftpm",
        "deno", "ms-playwright", "node-gyp", "electron", "electron-builder", "Yarn", "pnpm"
    ]

    private static let xcodeRoots: [(String, String)] = [
        ("Derived Data", "Library/Developer/Xcode/DerivedData"),
        ("Archives", "Library/Developer/Xcode/Archives"),
        ("iOS Device Support", "Library/Developer/Xcode/iOS DeviceSupport"),
        ("watchOS Device Support", "Library/Developer/Xcode/watchOS DeviceSupport"),
        ("tvOS Device Support", "Library/Developer/Xcode/tvOS DeviceSupport"),
        ("Xcode Caches", "Library/Caches/com.apple.dt.Xcode"),
        ("Xcode Previews", "Library/Developer/Xcode/UserData/Previews"),
        ("Simulator Caches", "Library/Developer/CoreSimulator/Caches")
    ]

    private static let homebrewRoots: [(String, String)] = [
        ("Homebrew Cache", "Library/Caches/Homebrew")
    ]

    private static let nodeRoots: [(String, String)] = [
        ("npm Cache", ".npm"),
        ("Yarn Cache", "Library/Caches/Yarn"),
        ("Yarn Cache", ".cache/yarn"),
        ("pnpm Store", "Library/pnpm/store"),
        ("pnpm Store", ".local/share/pnpm/store")
    ]

    private static let dockerRoots: [(String, String)] = [
        ("Docker Data", "Library/Containers/com.docker.docker"),
        ("Docker Config", ".docker")
    ]

    private static let devToolRoots: [(String, String, Bool)] = [
        ("Bun Cache", ".bun/install/cache", false),
        ("uv Cache", ".cache/uv", false),
        ("uv Cache", "Library/Caches/uv", false),
        ("pip Cache", "Library/Caches/pip", false),
        ("pip Cache", ".cache/pip", false),
        ("Poetry Cache", "Library/Caches/pypoetry", false),
        ("Poetry Cache", ".cache/pypoetry", false),
        ("CocoaPods Cache", "Library/Caches/CocoaPods", false),
        ("Swift Package Manager Cache", "Library/Caches/org.swift.swiftpm", false),
        ("Gradle Caches", ".gradle/caches", false),
        ("Gradle Wrapper", ".gradle/wrapper/dists", false),
        ("Cargo Registry Cache", ".cargo/registry/cache", false),
        ("Cargo Registry Index", ".cargo/registry/index", false),
        ("Cargo Git Database", ".cargo/git/db", false),
        ("Cargo Git Checkouts", ".cargo/git/checkouts", false),
        ("Go Build Cache", "Library/Caches/go-build", false),
        ("Go Module Cache", "go/pkg/mod", false),
        ("Deno Cache", "Library/Caches/deno", false),
        ("Deno Cache", ".cache/deno", false),
        ("Dart Pub Packages", ".pub-cache/hosted", false),
        ("Dart Pub Git Packages", ".pub-cache/git", false),
        ("Playwright Browsers", "Library/Caches/ms-playwright", false),
        ("Playwright Browsers", ".cache/ms-playwright", false),
        ("Puppeteer Browsers", ".cache/puppeteer", false),
        ("node-gyp Headers", "Library/Caches/node-gyp", false),
        ("node-gyp Headers", ".cache/node-gyp", false),
        ("Electron Cache", "Library/Caches/electron", false),
        ("Electron Builder Cache", "Library/Caches/electron-builder", false),
        ("Maven Repository", ".m2/repository", true),
        ("NuGet Packages", ".nuget/packages", true),
        ("NuGet HTTP Cache", ".local/share/NuGet/http-cache", true)
    ]

    private func scanNamedRoots(_ roots: [(String, String)], category: JunkCategory) async throws -> [JunkItem] {
        var items: [JunkItem] = []
        for (name, relative) in roots {
            try checkCancelled()
            let url = home.appendingPathComponent(relative)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            guard !ScanSupport.isIgnored(url.path, ignoreList: options.ignoreList) else { continue }
            let size = ScanSupport.directorySize(of: url, cancelFlag: cancelFlag, progress: progressBox).size
            guard size > 0 else { continue }
            items.append(JunkItem(name: name, path: url.path, size: size, category: category, detail: url.path))
        }
        return items
    }

    private func scanDevToolCaches() async throws -> [JunkItem] {
        var items: [JunkItem] = []
        for (name, relative, review) in Self.devToolRoots {
            try checkCancelled()
            let url = home.appendingPathComponent(relative)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            guard !ScanSupport.isIgnored(url.path, ignoreList: options.ignoreList) else { continue }
            let size = ScanSupport.directorySize(of: url, cancelFlag: cancelFlag, progress: progressBox).size
            guard size > 0 else { continue }
            items.append(
                JunkItem(
                    name: name,
                    path: url.path,
                    size: size,
                    category: .devToolCaches,
                    detail: review ? "May contain packages that cannot be downloaded again." : url.path,
                    reviewRequired: review
                )
            )
        }
        return items
    }

    private func scanTrash() async throws -> [JunkItem] {
        try await scanChildren(of: home.appendingPathComponent(".Trash"), category: .trashBins)
    }

    private func scanMailAttachments() async throws -> [JunkItem] {
        let roots = [
            home.appendingPathComponent("Library/Containers/com.apple.mail/Data/Library/Mail Downloads"),
            home.appendingPathComponent("Library/Mail Downloads")
        ]
        var items: [JunkItem] = []
        for root in roots where FileManager.default.fileExists(atPath: root.path) {
            items += try await scanChildren(of: root, category: .mailAttachments)
        }
        return items
    }

    private func scanProjectArtifacts() throws -> [JunkItem] {
        let roots = [
            home.appendingPathComponent("Documents"),
            home.appendingPathComponent("Desktop"),
            home.appendingPathComponent("Projects"),
            home.appendingPathComponent("Developer")
        ] + topLevelProjectRoots()
        var items: [JunkItem] = []
        var seen = Set<String>()
        for root in roots where FileManager.default.fileExists(atPath: root.path) {
            try collectArtifacts(in: root, depth: 0, items: &items, seen: &seen)
        }
        return items
    }

    private func topLevelProjectRoots() -> [URL] {
        guard let children = try? FileManager.default.contentsOfDirectory(
            at: home,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }
        let skip: Set<String> = ["Library", "Applications", "Documents", "Desktop", "Downloads", "Movies", "Music", "Pictures", "Public"]
        return children.filter { url in
            let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            return isDirectory && !skip.contains(url.lastPathComponent)
        }
    }

    private func collectArtifacts(in directory: URL, depth: Int, items: inout [JunkItem], seen: inout Set<String>) throws {
        try checkCancelled()
        guard depth <= 4 else { return }
        guard let children = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return }
        for child in children {
            let isDirectory = (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            guard isDirectory else { continue }
            let name = child.lastPathComponent
            if name == "node_modules" || name == "target" {
                let category: JunkCategory = name == "node_modules" ? .nodeModules : .rustTargets
                if name == "target" {
                    let cargo = directory.appendingPathComponent("Cargo.toml")
                    guard FileManager.default.fileExists(atPath: cargo.path) else {
                        try collectArtifacts(in: child, depth: depth + 1, items: &items, seen: &seen)
                        continue
                    }
                }
                let path = child.standardizedFileURL.path
                guard seen.insert(path).inserted else { continue }
                guard !ScanSupport.isIgnored(path, ignoreList: options.ignoreList) else { continue }
                let size = ScanSupport.directorySize(of: child, cancelFlag: cancelFlag, progress: progressBox).size
                guard size > 0 else { continue }
                items.append(JunkItem(name: directory.lastPathComponent + "/" + name, path: path, size: size, category: category, detail: path))
                continue
            }
            if name == "Library" || name == ".Trash" { continue }
            try collectArtifacts(in: child, depth: depth + 1, items: &items, seen: &seen)
        }
    }
}
