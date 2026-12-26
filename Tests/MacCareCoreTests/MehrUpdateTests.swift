import Foundation
import XCTest
@testable import MacCareCore

final class MehrUpdateTests: XCTestCase {
    private func release(tag: String = "v0.17.10", host: String = "github.com",
                         digest: String = "sha256:" + String(repeating: "a", count: 64)) -> Data {
        Data("""
        {"tag_name":"\(tag)","draft":false,"prerelease":false,"assets":[{
          "name":"Mehr.dmg","size":12,"digest":"\(digest)",
          "browser_download_url":"https://\(host)/ghaffaria/Mehr-CleanMyMac-Alternative/releases/download/\(tag)/Mehr.dmg"
        }]}
        """.utf8)
    }

    func testComparesVersionComponentsAndPreventsDowngrades() throws {
        XCTAssertEqual(try MehrUpdate.parse(release(), after: "0.17.9")?.version, "0.17.10")
        XCTAssertNil(try MehrUpdate.parse(release(), after: "0.17.10"))
        XCTAssertNil(try MehrUpdate.parse(release(), after: "0.18.0"))
    }

    func testRejectsUntrustedOrIncompleteReleaseMetadata() {
        XCTAssertThrowsError(try MehrUpdate.parse(release(host: "example.com"), after: "0.17.9"))
        XCTAssertThrowsError(try MehrUpdate.parse(release(digest: ""), after: "0.17.9"))
        XCTAssertThrowsError(try MehrUpdate.parse(release(tag: "v0.18.0-beta"), after: "0.17.9"))
    }

    func testRejectsTamperedImageBeforeInstallation() async throws {
        let update = try XCTUnwrap(MehrUpdate.parse(release(), after: "0.17.9"))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        let image = folder.appendingPathComponent("Mehr.dmg")
        try Data(repeating: 0, count: update.size).write(to: image)
        do {
            try await update.install(image: image, at: folder.appendingPathComponent("Mehr.app")) { _ in
                XCTFail("Unexpected restart")
            }
            XCTFail("Expected verification failure")
        } catch {
            XCTAssertEqual(error as? MehrUpdate.Failure, .invalidDownload)
        }
    }
}
