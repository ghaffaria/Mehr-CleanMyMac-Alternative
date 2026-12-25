import CoreGraphics
import Foundation
import ImageIO
import MacCareCore
import UniformTypeIdentifiers
import XCTest

final class ClutterScannerTests: XCTestCase {
    func testScanFindsLargeOldAndDuplicateFixtureFiles() async throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("DemeterHome-\(UUID().uuidString)", isDirectory: true)
        let downloads = home.appendingPathComponent("Downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)

        let large = downloads.appendingPathComponent("large.bin")
        let old = downloads.appendingPathComponent("old.bin")
        let dupA = downloads.appendingPathComponent("dup-a.bin")
        let dupB = downloads.appendingPathComponent("dup-b.bin")
        try Data(repeating: 1, count: 8_000).write(to: large)
        try Data(repeating: 2, count: 4_000).write(to: old)
        try Data(repeating: 3, count: 3_000).write(to: dupA)
        try Data(repeating: 3, count: 3_000).write(to: dupB)
        let oldDate = Date().addingTimeInterval(-60 * 60 * 24 * 400)
        try FileManager.default.setAttributes([.modificationDate: oldDate], ofItemAtPath: old.path)
        defer { try? FileManager.default.removeItem(at: home) }

        let result = try await ClutterScanner().scan(
            options: ClutterScanOptions(
                home: home,
                roots: [downloads],
                largeFileMinimum: 7_000,
                oldFileMinimum: 1_000,
                oldFileAge: 60 * 60 * 24 * 30,
                duplicateMinimum: 1_000
            )
        )

        XCTAssertTrue(result.items(of: .large).contains { $0.name == "large.bin" })
        XCTAssertTrue(result.items(of: .old).contains { $0.name == "old.bin" })
        XCTAssertEqual(result.items(of: .duplicate).filter { $0.name.hasPrefix("dup-") }.count, 2)
    }

    func testTrashRefusesOutsideRootsAndMovesOnlyFixtureFile() throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("DemeterTrash-\(UUID().uuidString)", isDirectory: true)
        let downloads = home.appendingPathComponent("Downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        let file = downloads.appendingPathComponent("remove-me.bin")
        try Data("demo".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: home) }

        let outside = ClutterItem(name: "home", path: home.path, size: 1, modified: nil, kind: .large)
        let item = ClutterItem(name: "remove-me.bin", path: file.path, size: 4, modified: nil, kind: .large)
        XCTAssertFalse(ClutterTrashService.canTrash(outside, home: home))
        XCTAssertTrue(ClutterTrashService.canTrash(item, home: home))
        try ClutterTrashService.moveToTrash(item, home: home)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testScanFindsDownloadsSimilarImagesHardLinksAndBackups() async throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("ZamyadHome-\(UUID().uuidString)", isDirectory: true)
        let downloads = home.appendingPathComponent("Downloads", isDirectory: true)
        let documents = home.appendingPathComponent("Documents", isDirectory: true)
        let pictures = home.appendingPathComponent("Pictures", isDirectory: true)
        let backup = home.appendingPathComponent("Library/Application Support/MobileSync/Backup/device-1", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: pictures, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: backup, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }

        try Data(repeating: 9, count: 2_000).write(to: downloads.appendingPathComponent("Setup.dmg"))
        try Data(repeating: 8, count: 2_000).write(to: downloads.appendingPathComponent("movie.mp4.crdownload"))

        let original = documents.appendingPathComponent("keep.bin")
        let linked = downloads.appendingPathComponent("linked.bin")
        try Data(repeating: 4, count: 2_000).write(to: original)
        try FileManager.default.linkItem(at: original, to: linked)
        try Data("cloud".utf8).write(to: downloads.appendingPathComponent("photo.jpg.icloud"))

        try writeSolidPNG(to: pictures.appendingPathComponent("shot-a.png"), gray: 40)
        try writeSolidPNG(to: pictures.appendingPathComponent("shot-b.png"), gray: 42)

        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <plist version="1.0"><dict>
        <key>Device Name</key><string>Test iPhone</string>
        <key>Product Type</key><string>iPhone15,2</string>
        <key>Product Version</key><string>18.0</string>
        </dict></plist>
        """
        try plist.write(to: backup.appendingPathComponent("Info.plist"), atomically: true, encoding: .utf8)
        try Data(repeating: 7, count: 3_000).write(to: backup.appendingPathComponent("payload.bin"))

        let result = try await ClutterScanner().scan(
            options: ClutterScanOptions(
                home: home,
                roots: [downloads, documents],
                pictureRoots: [pictures],
                backupRoot: home.appendingPathComponent("Library/Application Support/MobileSync/Backup"),
                largeFileMinimum: 50_000,
                oldFileMinimum: 50_000,
                duplicateMinimum: 1_000,
                similarImageMinimum: 50
            )
        )

        XCTAssertTrue(result.items(of: .downloads).contains { $0.name == "Setup.dmg" })
        XCTAssertTrue(result.items(of: .downloads).contains { $0.name == "movie.mp4.crdownload" })
        XCTAssertEqual(result.items(of: .duplicate).filter { $0.name == "keep.bin" || $0.name == "linked.bin" }.count, 2)
        XCTAssertTrue(result.items(of: .duplicate).contains { $0.name == "keep.bin" && $0.keepRecommended })
        XCTAssertTrue(result.items(of: .duplicate).contains { $0.isHardLink })
        XCTAssertEqual(result.items(of: .similar).count, 2)
        XCTAssertEqual(result.items(of: .similar).filter(\.keepRecommended).count, 1)
        XCTAssertTrue(result.items(of: .backups).contains { $0.name == "Test iPhone" })

        let picture = ClutterItem(
            name: "shot-a.png",
            path: pictures.appendingPathComponent("shot-a.png").path,
            size: 1,
            modified: nil,
            kind: .similar
        )
        let backupItem = ClutterItem(name: "Test iPhone", path: backup.path, size: 1, modified: nil, kind: .backups)
        let backupRoot = ClutterItem(
            name: "Backup",
            path: home.appendingPathComponent("Library/Application Support/MobileSync/Backup").path,
            size: 1,
            modified: nil,
            kind: .backups
        )
        XCTAssertTrue(ClutterTrashService.canTrash(picture, home: home))
        XCTAssertTrue(ClutterTrashService.canTrash(backupItem, home: home))
        XCTAssertFalse(ClutterTrashService.canTrash(backupRoot, home: home))
    }

    private func writeSolidPNG(to url: URL, gray: UInt8) throws {
        let width = 32
        let height = 32
        var pixels = [UInt8](repeating: gray, count: width * height)
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ), let image = context.makeImage() else {
            throw NSError(domain: "ZamyadTest", code: 1)
        }
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw NSError(domain: "ZamyadTest", code: 2)
        }
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
    }
}
