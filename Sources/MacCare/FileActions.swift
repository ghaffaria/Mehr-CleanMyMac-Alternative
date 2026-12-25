import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
enum FileActions {
    static func copyPath(_ path: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(path, forType: .string)
    }

    static func revealInFinder(_ path: String) {
        let url = URL(fileURLWithPath: path)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    static func exportCSV(suggestedName: String, rows: [[String]]) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = suggestedName
        panel.title = "Export CSV"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let csv = rows.map { row in
            row.map(escape).joined(separator: ",")
        }.joined(separator: "\n") + "\n"
        try? csv.write(to: url, atomically: true, encoding: .utf8)
    }

    private static func escape(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") || value.contains("\n") {
            return "\"\(value.replacingOccurrences(of: "\"", with: "\"\""))\""
        }
        return value
    }
}

struct FilePathMenu: ViewModifier {
    let path: String

    func body(content: Content) -> some View {
        content.contextMenu {
            Button("Copy Path") {
                FileActions.copyPath(path)
            }
            Button("Reveal in Finder") {
                FileActions.revealInFinder(path)
            }
            Button("Always Ignore") {
                for category in IgnoreCategory.allCases {
                    AppSettings.shared.addIgnorePath(path, category: category)
                }
            }
        }
    }
}

extension View {
    func filePathMenu(_ path: String) -> some View {
        modifier(FilePathMenu(path: path))
    }
}
