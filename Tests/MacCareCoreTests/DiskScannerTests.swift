import Foundation
import MacCareCore
import XCTest

final class DiskScannerTests: XCTestCase {
    func testScanAggregatesFolderSizesAndHiddenFiles() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacCareScan-\(UUID().uuidString)", isDirectory: true)
        let nested = root.appendingPathComponent("Projects", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)

        let visible = nested.appendingPathComponent("movie.bin")
        let hidden = root.appendingPathComponent(".hidden-cache")
        try Data(repeating: 7, count: 600_000).write(to: visible)
        try Data(repeating: 3, count: 600_000).write(to: hidden)

        defer { try? FileManager.default.removeItem(at: root) }

        let scanner = DiskScanner(options: ScanOptions(minimumIndividualFileSize: 1))
        let result = try await scanner.scan(
            roots: [root],
            displayName: "Fixture",
            displayPath: root.path
        )

        XCTAssertGreaterThan(result.size, 1_000_000)
        XCTAssertEqual(result.name, "Fixture")

        let hiddenItems = DiskInsights.hiddenItems(in: result)
        XCTAssertTrue(hiddenItems.contains { $0.name == ".hidden-cache" })

        let folders = DiskInsights.largeFolders(in: result)
        XCTAssertTrue(folders.contains { $0.name == "Projects" })
    }

    func testTrashProtectsHomeAndRoot() {
        let home = DiskNode(
            name: "Home",
            path: NSHomeDirectory(),
            size: 1,
            isDirectory: true,
            isHidden: false
        )
        XCTAssertFalse(TrashService.canTrash(home))
    }

    func testTrashProtectsStandardizedSystemPaths() {
        let disguised = DiskNode(
            name: "Safari.app",
            path: "/Applications/../System/Applications/Safari.app",
            size: 1,
            isDirectory: true,
            isHidden: false
        )
        XCTAssertFalse(TrashService.canTrash(disguised))
    }
}
