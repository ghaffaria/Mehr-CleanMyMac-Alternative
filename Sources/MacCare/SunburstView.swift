import MacCareCore
import SwiftUI

struct SunburstSlice: Identifiable {
    var id: String { path + "-\(depth)-\(startAngle)" }
    var path: String
    var name: String
    var size: Int64
    var isDirectory: Bool
    var depth: Int
    var startAngle: Double
    var endAngle: Double
    var color: Color
}

struct SunburstView: View {
    let node: DiskNode
    var selectedPaths: Set<String>
    var onSelect: (DiskNode) -> Void
    var onOpen: (DiskNode) -> Void

    @State private var hoverPath: String?

    var body: some View {
        GeometryReader { proxy in
            let slices = makeSlices()
            let side = min(proxy.size.width, proxy.size.height)
            ZStack {
                Canvas { context, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let radius = min(size.width, size.height) / 2 - 8
                    for slice in slices {
                        let path = arcPath(center: center, radius: radius, slice: slice)
                        context.fill(path, with: .color(slice.color.opacity(selectedPaths.contains(slice.path) ? 1 : 0.92)))
                        context.stroke(path, with: .color(Color.black.opacity(0.18)), lineWidth: 1)
                    }

                    let hole = Path(ellipseIn: CGRect(
                        x: center.x - radius * 0.28,
                        y: center.y - radius * 0.28,
                        width: radius * 0.56,
                        height: radius * 0.56
                    ))
                    context.fill(hole, with: .color(Color.black.opacity(0.28)))
                }

                VStack(spacing: 4) {
                    Text(hoverName(in: slices) ?? node.name)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    Text(ByteFormat.string(from: hoverSize(in: slices) ?? node.size))
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.75))
                }
                .frame(width: side * 0.28)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onEnded { value in
                        if let slice = hitTest(point: value.location, in: proxy.size, slices: slices) {
                            if let match = node.node(at: slice.path) ?? find(slice.path, in: node) {
                                if match.isDirectory {
                                    onOpen(match)
                                } else {
                                    onSelect(match)
                                }
                            }
                        }
                    }
            )
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    hoverPath = hitTest(point: location, in: proxy.size, slices: slices)?.path
                case .ended:
                    hoverPath = nil
                }
            }
        }
    }

    private func hoverName(in slices: [SunburstSlice]) -> String? {
        slices.first { $0.path == hoverPath }?.name
    }

    private func hoverSize(in slices: [SunburstSlice]) -> Int64? {
        slices.first { $0.path == hoverPath }?.size
    }

    private func find(_ path: String, in node: DiskNode) -> DiskNode? {
        node.node(at: path)
    }

    private func makeSlices() -> [SunburstSlice] {
        var slices: [SunburstSlice] = []
        appendSlices(
            children: node.sortedChildren,
            depth: 0,
            start: -.pi / 2,
            end: 1.5 * .pi,
            into: &slices
        )
        return slices
    }

    private func appendSlices(
        children: [DiskNode],
        depth: Int,
        start: Double,
        end: Double,
        into slices: inout [SunburstSlice]
    ) {
        guard depth < 4 else { return }
        let total = max(children.reduce(Int64(0)) { $0 + $1.size }, 1)
        var cursor = start
        let span = end - start

        for (index, child) in children.enumerated() {
            let fraction = Double(child.size) / Double(total)
            let next = cursor + span * fraction
            if next - cursor > 0.012 {
                slices.append(
                    SunburstSlice(
                        path: child.path,
                        name: child.name,
                        size: child.size,
                        isDirectory: child.isDirectory,
                        depth: depth,
                        startAngle: cursor,
                        endAngle: next,
                        color: MacCareTheme.sunburstPalette[(index + depth) % MacCareTheme.sunburstPalette.count]
                    )
                )
                if child.isDirectory {
                    appendSlices(
                        children: child.sortedChildren,
                        depth: depth + 1,
                        start: cursor,
                        end: next,
                        into: &slices
                    )
                }
            }
            cursor = next
        }
    }

    private func arcPath(center: CGPoint, radius: CGFloat, slice: SunburstSlice) -> Path {
        let inner = radius * (0.30 + CGFloat(slice.depth) * 0.16)
        let outer = radius * (0.30 + CGFloat(slice.depth + 1) * 0.16)
        var path = Path()
        path.addArc(
            center: center,
            radius: outer,
            startAngle: .radians(slice.startAngle),
            endAngle: .radians(slice.endAngle),
            clockwise: false
        )
        path.addArc(
            center: center,
            radius: inner,
            startAngle: .radians(slice.endAngle),
            endAngle: .radians(slice.startAngle),
            clockwise: true
        )
        path.closeSubpath()
        return path
    }

    private func hitTest(point: CGPoint, in size: CGSize, slices: [SunburstSlice]) -> SunburstSlice? {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let dx = point.x - center.x
        let dy = point.y - center.y
        let distance = sqrt(dx * dx + dy * dy)
        let radius = min(size.width, size.height) / 2 - 8
        var angle = atan2(dy, dx)
        if angle < -.pi / 2 {
            angle += 2 * .pi
        }

        return slices.last { slice in
            let inner = radius * (0.30 + CGFloat(slice.depth) * 0.16)
            let outer = radius * (0.30 + CGFloat(slice.depth + 1) * 0.16)
            return distance >= inner && distance <= outer && angle >= slice.startAngle && angle <= slice.endAngle
        }
    }
}
