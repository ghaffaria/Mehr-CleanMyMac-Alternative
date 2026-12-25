import AppKit
import MacCareCore
import SwiftUI

struct PlacedBubble: Identifiable {
    var id: String { item.path }
    var item: DiskNode
    var center: CGPoint
    var radius: CGFloat
    var tint: Color
}

struct BubbleMapView: View {
    let items: [DiskNode]
    var selectedPaths: Set<String>
    var onOpen: (DiskNode) -> Void
    var onSelect: (DiskNode) -> Void

    @State private var hoverPath: String?

    var body: some View {
        GeometryReader { proxy in
            let placed = pack(items: items, in: proxy.size)
            ZStack(alignment: .topLeading) {
                ForEach(placed) { bubble in
                    bubbleView(bubble)
                        .offset(
                            x: bubble.center.x - bubble.radius,
                            y: bubble.center.y - bubble.radius
                        )
                        .allowsHitTesting(false)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .overlay(
                BubbleClickProbe(
                    placed: placed,
                    hoverPath: $hoverPath,
                    onOpen: onOpen,
                    onSelect: onSelect
                )
            )
        }
    }

    private func bubbleView(_ bubble: PlacedBubble) -> some View {
        let selected = selectedPaths.contains(bubble.item.path)
        let hovering = hoverPath == bubble.item.path
        let showLabel = bubble.radius >= 54

        return ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            bubble.tint.opacity(hovering || selected ? 0.95 : 0.78),
                            bubble.tint.opacity(0.28),
                            Color.white.opacity(0.22)
                        ],
                        center: .topLeading,
                        startRadius: 6,
                        endRadius: bubble.radius * 1.35
                    )
                )
            Circle()
                .stroke(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(selected || hovering ? 0.7 : 0.28),
                            bubble.tint.opacity(0.55)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: selected ? 2.5 : 1.2
                )
            Circle()
                .fill(Color.white.opacity(0.10))
                .frame(width: bubble.radius * 0.72, height: bubble.radius * 0.28)
                .offset(y: -bubble.radius * 0.42)
                .blur(radius: 6)

            VStack(spacing: 6) {
                itemIcon(bubble.item)
                    .frame(width: min(52, bubble.radius * 0.70), height: min(52, bubble.radius * 0.70))
                if showLabel {
                    Text(bubble.item.name)
                        .font(.system(size: bubble.radius > 90 ? 16 : 12, weight: .semibold))
                        .foregroundStyle(MacCareTheme.textPrimary)
                        .lineLimit(1)
                    Text(ByteFormat.string(from: bubble.item.size))
                        .font(.system(size: bubble.radius > 90 ? 14 : 11, weight: .medium))
                        .foregroundStyle(MacCareTheme.textPrimary.opacity(0.82))
                }
            }
            .padding(8)
        }
        .frame(width: bubble.radius * 2, height: bubble.radius * 2)
        .shadow(color: bubble.tint.opacity(hovering ? 0.45 : 0.22), radius: hovering ? 18 : 10, y: 6)
        .help("\(bubble.item.name) · \(ByteFormat.string(from: bubble.item.size))")
    }

    @ViewBuilder
    private func itemIcon(_ node: DiskNode) -> some View {
        if DiskDisplay.isSynthetic(node) {
            Image(systemName: "ellipsis.circle.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(MacCareTheme.icon)
        } else if node.name.hasSuffix(".app") || node.isPackage {
            Image(nsImage: NSWorkspace.shared.icon(forFile: node.path))
                .resizable()
                .scaledToFit()
        } else if node.isDirectory {
            Image(systemName: "folder.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(MacCareTheme.icon)
        } else {
            Image(systemName: "doc.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(MacCareTheme.icon)
        }
    }

    private func pack(items: [DiskNode], in size: CGSize) -> [PlacedBubble] {
        let sorted = items.sorted { $0.size > $1.size }
        guard !sorted.isEmpty, size.width > 40, size.height > 40 else { return [] }

        let maxSize = max(sorted.first?.size ?? 1, 1)
        let maxRadius = min(size.width, size.height) * (sorted.count == 1 ? 0.34 : 0.28)
        let minRadius: CGFloat = sorted.count > 10 ? 24 : 28
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        var placed: [PlacedBubble] = []

        for (index, item) in sorted.enumerated() {
            let fraction = sqrt(Double(max(item.size, 1)) / Double(maxSize))
            let radius = minRadius + (maxRadius - minRadius) * CGFloat(fraction)
            let tint = MacCareTheme.bubblePalette[index % MacCareTheme.bubblePalette.count]
            if index == 0 {
                placed.append(PlacedBubble(item: item, center: center, radius: radius, tint: tint))
                continue
            }

            var placedRadius = radius
            var point = bestPoint(for: placedRadius, around: placed, in: size, preferredCenter: center)
            while point == nil && placedRadius > 18 {
                placedRadius -= 3
                point = bestPoint(for: placedRadius, around: placed, in: size, preferredCenter: center)
            }
            if let point {
                placed.append(PlacedBubble(item: item, center: point, radius: placedRadius, tint: tint))
            }
        }
        return placed
    }

    private func bestPoint(
        for radius: CGFloat,
        around placed: [PlacedBubble],
        in size: CGSize,
        preferredCenter: CGPoint
    ) -> CGPoint? {
        var best: CGPoint?
        var bestScore = CGFloat.greatestFiniteMagnitude
        let padding: CGFloat = 10

        for ring in 1...48 {
            let distance = CGFloat(ring) * 10
            for step in 0..<36 {
                let angle = Double(step) / 36 * 2 * Double.pi
                let point = CGPoint(
                    x: preferredCenter.x + CGFloat(cos(angle)) * distance,
                    y: preferredCenter.y + CGFloat(sin(angle)) * distance
                )
                guard fits(point, radius: radius, padding: padding, in: size, placed: placed) else {
                    continue
                }
                let score = hypot(point.x - preferredCenter.x, point.y - preferredCenter.y)
                if score < bestScore {
                    bestScore = score
                    best = point
                }
            }
            if best != nil && ring > 6 {
                return best
            }
        }
        return best
    }

    private func fits(
        _ point: CGPoint,
        radius: CGFloat,
        padding: CGFloat,
        in size: CGSize,
        placed: [PlacedBubble]
    ) -> Bool {
        if point.x - radius < 8 || point.y - radius < 8 || point.x + radius > size.width - 8 || point.y + radius > size.height - 8 {
            return false
        }
        return placed.allSatisfy { other in
            hypot(point.x - other.center.x, point.y - other.center.y) >= radius + other.radius + padding
        }
    }
}

private struct BubbleClickProbe: NSViewRepresentable {
    let placed: [PlacedBubble]
    @Binding var hoverPath: String?
    var onOpen: (DiskNode) -> Void
    var onSelect: (DiskNode) -> Void

    func makeNSView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.hoverPath = $hoverPath
        return view
    }

    func updateNSView(_ nsView: ProbeView, context: Context) {
        nsView.placed = placed
        nsView.hoverPath = $hoverPath
        nsView.onOpen = onOpen
        nsView.onSelect = onSelect
    }
}

private final class ProbeView: NSView {
    var placed: [PlacedBubble] = []
    var hoverPath: Binding<String?>?
    var onOpen: ((DiskNode) -> Void)?
    var onSelect: ((DiskNode) -> Void)?
    private var tracking: NSTrackingArea?

    override var isFlipped: Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking {
            removeTrackingArea(tracking)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        tracking = area
    }

    override func mouseMoved(with event: NSEvent) {
        hoverPath?.wrappedValue = bubble(at: convert(event.locationInWindow, from: nil))?.item.path
    }

    override func mouseExited(with event: NSEvent) {
        hoverPath?.wrappedValue = nil
    }

    override func mouseDown(with event: NSEvent) {
        handleClick(at: convert(event.locationInWindow, from: nil), rightClick: false)
    }

    override func rightMouseDown(with event: NSEvent) {
        handleClick(at: convert(event.locationInWindow, from: nil), rightClick: true)
    }

    private func handleClick(at point: CGPoint, rightClick: Bool) {
        guard let bubble = bubble(at: point) else { return }
        if rightClick {
            hoverPath?.wrappedValue = bubble.item.path
            showPathMenu(for: bubble.item, event: NSApp.currentEvent)
            return
        }
        if DiskDisplay.isSynthetic(bubble.item) || bubble.item.isDirectory {
            onOpen?(bubble.item)
        } else {
            onSelect?(bubble.item)
        }
    }

    private func showPathMenu(for node: DiskNode, event: NSEvent?) {
        guard !DiskDisplay.isSynthetic(node), let event else { return }
        let menu = NSMenu()
        let copy = NSMenuItem(title: "Copy Path", action: #selector(copyBubblePath(_:)), keyEquivalent: "")
        copy.representedObject = node.path
        copy.target = self
        let reveal = NSMenuItem(title: "Reveal in Finder", action: #selector(revealBubblePath(_:)), keyEquivalent: "")
        reveal.representedObject = node.path
        reveal.target = self
        menu.addItem(copy)
        menu.addItem(reveal)
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    @objc private func copyBubblePath(_ sender: NSMenuItem) {
        guard let path = sender.representedObject as? String else { return }
        FileActions.copyPath(path)
    }

    @objc private func revealBubblePath(_ sender: NSMenuItem) {
        guard let path = sender.representedObject as? String else { return }
        FileActions.revealInFinder(path)
    }

    private func bubble(at point: CGPoint) -> PlacedBubble? {
        let targets = placed.map {
            BubbleHitTarget(path: $0.item.path, center: $0.center, radius: $0.radius)
        }
        guard let match = BubbleHitTesting.target(at: point, in: targets) else { return nil }
        return placed.first { $0.item.path == match.path }
    }
}
