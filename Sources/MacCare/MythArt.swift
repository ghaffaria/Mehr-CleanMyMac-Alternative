import AppKit
import SwiftUI

enum MythArt {
    static func image(named name: String) -> NSImage? {
        if let url = Bundle.main.url(forResource: name, withExtension: "png"),
           let image = NSImage(contentsOf: url) {
            return image
        }
        return nil
    }

    static var appLogo: NSImage {
        image(named: "mehr-logo") ?? NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)
    }
}
