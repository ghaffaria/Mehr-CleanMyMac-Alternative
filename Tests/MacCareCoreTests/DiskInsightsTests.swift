import CoreGraphics
import Foundation
import MacCareCore
import XCTest

final class DiskInsightsTests: XCTestCase {
    func testHiddenItemsAndLargeFolders() {
        let hiddenFile = DiskNode(
            name: ".secret",
            path: "/tmp/root/.secret",
            size: 50,
            isDirectory: false,
            isHidden: true,
            fileCount: 1
        )
        let visible = DiskNode(
            name: "notes.txt",
            path: "/tmp/root/docs/notes.txt",
            size: 10,
            isDirectory: false,
            isHidden: false,
            fileCount: 1
        )
        let docs = DiskNode(
            name: "docs",
            path: "/tmp/root/docs",
            size: 10,
            isDirectory: true,
            isHidden: false,
            fileCount: 1,
            children: [visible]
        )
        let cache = DiskNode(
            name: ".cache",
            path: "/tmp/root/.cache",
            size: 80,
            isDirectory: true,
            isHidden: true,
            fileCount: 1,
            children: [hiddenFile]
        )
        let root = DiskNode(
            name: "root",
            path: "/tmp/root",
            size: 90,
            isDirectory: true,
            isHidden: false,
            fileCount: 2,
            children: [docs, cache]
        )

        let hidden = DiskInsights.hiddenItems(in: root)
        XCTAssertEqual(hidden.map(\.name), [".cache", ".secret"])

        let folders = DiskInsights.largeFolders(in: root)
        XCTAssertEqual(folders.map(\.name), [".cache", "docs"])
    }

    func testBubbleHitTestingPicksTheCircleUnderThePointer() {
        let users = BubbleHitTarget(path: "/Users", center: CGPoint(x: 200, y: 200), radius: 80)
        let etc = BubbleHitTarget(path: "/etc", center: CGPoint(x: 320, y: 280), radius: 28)

        XCTAssertEqual(BubbleHitTesting.target(at: CGPoint(x: 200, y: 200), in: [users, etc])?.path, "/Users")
        XCTAssertEqual(BubbleHitTesting.target(at: CGPoint(x: 320, y: 280), in: [users, etc])?.path, "/etc")
        XCTAssertNil(BubbleHitTesting.target(at: CGPoint(x: 20, y: 20), in: [users, etc]))
    }

    func testNodeLookupFindsDeepPathWithoutSearchingSiblingTrees() {
        let target = DiskNode(
            name: "file.txt",
            path: "/root/branch-2999/deep/file.txt",
            size: 10,
            isDirectory: false,
            isHidden: false,
            fileCount: 1
        )
        var children: [DiskNode] = (0..<2999).map { index in
            DiskNode(
                name: "branch-\(index)",
                path: "/root/branch-\(index)",
                size: 1,
                isDirectory: true,
                isHidden: false,
                fileCount: 1,
                children: [
                    DiskNode(
                        name: "deep",
                        path: "/root/branch-\(index)/deep",
                        size: 1,
                        isDirectory: true,
                        isHidden: false,
                        fileCount: 1,
                        children: [
                            DiskNode(
                                name: "file.txt",
                                path: "/root/branch-\(index)/deep/file.txt",
                                size: 1,
                                isDirectory: false,
                                isHidden: false,
                                fileCount: 1
                            )
                        ]
                    )
                ]
            )
        }
        children.append(
            DiskNode(
                name: "branch-2999",
                path: "/root/branch-2999",
                size: 10,
                isDirectory: true,
                isHidden: false,
                fileCount: 1,
                children: [
                    DiskNode(
                        name: "deep",
                        path: "/root/branch-2999/deep",
                        size: 10,
                        isDirectory: true,
                        isHidden: false,
                        fileCount: 1,
                        children: [target]
                    )
                ]
            )
        )
        let root = DiskNode(
            name: "root",
            path: "/root",
            size: 10,
            isDirectory: true,
            isHidden: false,
            fileCount: 3000,
            children: children
        )

        XCTAssertEqual(root.node(at: target.path)?.path, target.path)
        XCTAssertNil(root.node(at: "/root/branch-2999-extra/deep/file.txt"))
    }

    func testByteFormat() {
        XCTAssertFalse(ByteFormat.string(from: 1_048_576).isEmpty)
    }

    func testGroupedChildrenCreatesOtherItems() {
        let children = (1...12).map { index in
            DiskNode(
                name: "item-\(index)",
                path: "/tmp/root/item-\(index)",
                size: Int64(100 - index),
                isDirectory: false,
                isHidden: false,
                fileCount: 1
            )
        }
        let root = DiskNode(
            name: "root",
            path: "/tmp/root",
            size: children.reduce(0) { $0 + $1.size },
            isDirectory: true,
            isHidden: false,
            fileCount: children.count,
            children: children
        )

        let grouped = DiskDisplay.groupedChildren(of: root, showingOtherItems: false)
        XCTAssertEqual(grouped.count, 9)
        XCTAssertEqual(grouped.last?.name, "Other items")
        XCTAssertEqual(grouped.last?.children.count, 4)

        let other = DiskDisplay.groupedChildren(of: root, showingOtherItems: true)
        XCTAssertEqual(other.count, 4)
    }
}
