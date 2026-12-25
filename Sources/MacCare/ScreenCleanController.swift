import AppKit

@MainActor
final class ScreenCleanController {
    static let shared = ScreenCleanController()

    private var window: NSWindow?

    func start() {
        guard window == nil, let screen = NSScreen.main else { return }
        let window = ScreenCleanWindow(
            contentRect: screen.frame,
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.level = .screenSaver
        window.backgroundColor = .black
        window.isOpaque = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let view = ScreenCleanView(frame: screen.frame)
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view)
        NSCursor.hide()
        self.window = window
    }

    func stop() {
        window?.orderOut(nil)
        window = nil
        NSCursor.unhide()
    }
}

private final class ScreenCleanWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            ScreenCleanController.shared.stop()
        }
    }
}

private final class ScreenCleanView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.setFill()
        dirtyRect.fill()
        let text = "Screen cleaning\nPress Escape or click to leave"
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 28, weight: .semibold),
            .foregroundColor: NSColor.white,
            .paragraphStyle: style
        ]
        let size = text.size(withAttributes: attributes)
        let rect = NSRect(
            x: (bounds.width - size.width) / 2,
            y: (bounds.height - size.height) / 2,
            width: size.width,
            height: size.height + 8
        )
        text.draw(in: rect, withAttributes: attributes)
    }

    override func mouseDown(with event: NSEvent) {
        ScreenCleanController.shared.stop()
    }

    override var acceptsFirstResponder: Bool { true }
}
