import Foundation

public final class PerformanceScanner: @unchecked Sendable {
    private let cancelFlag = ScanCancelFlag()

    public init() {}

    public func cancel() {
        cancelFlag.cancel()
    }

    public func scan(home: URL, includeSystemLoginItems: Bool, includeSharedAgents: Bool) throws -> PerformanceScanResult {
        var items: [PerformanceItem] = []
        items.append(contentsOf: scanLoginItems(home: home, includeSystemLoginItems: includeSystemLoginItems))
        items.append(contentsOf: scanAgents(
            in: home.appendingPathComponent("Library/LaunchAgents", isDirectory: true),
            shared: false
        ))
        if includeSharedAgents {
            items.append(contentsOf: scanAgents(
                in: URL(fileURLWithPath: "/Library/LaunchAgents", isDirectory: true),
                shared: true
            ))
        }
        if cancelFlag.isCancelled {
            throw CancellationError()
        }
        items.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        return PerformanceScanResult(items: items)
    }

    private func scanLoginItems(home: URL, includeSystemLoginItems: Bool) -> [PerformanceItem] {
        if includeSystemLoginItems {
            return systemLoginItems()
        }
        return fixtureLoginItems(home: home)
    }

    private func fixtureLoginItems(home: URL) -> [PerformanceItem] {
        let url = home.appendingPathComponent("Library/LoginItems.plist")
        guard let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let rows = plist as? [[String: String]] else {
            return []
        }
        return rows.compactMap { row in
            guard let name = row["name"], let path = row["path"] else { return nil }
            return PerformanceItem(
                name: name,
                label: name,
                path: path,
                program: path,
                kind: .loginItem,
                runAtLoad: true,
                programExists: FileManager.default.fileExists(atPath: path),
                iconPath: path
            )
        }
    }

    private func systemLoginItems() -> [PerformanceItem] {
        let script = """
        tell application "System Events"
            set output to ""
            repeat with li in login items
                set output to output & (name of li) & tab & (path of li) & linefeed
            end repeat
            return output
        end tell
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return []
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let text = String(data: data, encoding: .utf8) ?? ""
        return text.split(whereSeparator: \.isNewline).compactMap { line in
            let parts = line.split(separator: "\t", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { return nil }
            let name = parts[0]
            let path = parts[1]
            return PerformanceItem(
                name: name.hasSuffix(".app") ? name : "\(name).app",
                label: name,
                path: path,
                program: path,
                kind: .loginItem,
                runAtLoad: true,
                programExists: FileManager.default.fileExists(atPath: path),
                iconPath: path
            )
        }
    }

    private func scanAgents(in folder: URL, shared: Bool) -> [PerformanceItem] {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []

        return files.compactMap { url in
            if cancelFlag.isCancelled { return nil }
            guard url.pathExtension == "plist" else { return nil }
            return backgroundItem(from: url, shared: shared)
        }
    }

    private func backgroundItem(from url: URL, shared: Bool) -> PerformanceItem? {
        guard let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dict = plist as? [String: Any] else {
            return nil
        }

        let label = (dict["Label"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let program = programPath(from: dict)
        let runAtLoad = dict["RunAtLoad"] as? Bool ?? false
        let fileName = url.lastPathComponent
        let exists = program.isEmpty ? false : FileManager.default.fileExists(atPath: program)

        return PerformanceItem(
            name: fileName,
            label: (label?.isEmpty == false ? label! : url.deletingPathExtension().lastPathComponent),
            path: url.path,
            program: program,
            kind: .backgroundItem,
            runAtLoad: runAtLoad,
            programExists: exists,
            isShared: shared,
            iconPath: url.path
        )
    }

    private func programPath(from dict: [String: Any]) -> String {
        if let program = dict["Program"] as? String, !program.isEmpty {
            return program
        }
        if let args = dict["ProgramArguments"] as? [String], let first = args.first {
            return first
        }
        return ""
    }
}
