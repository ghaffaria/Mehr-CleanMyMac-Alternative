import CoreGraphics
import Foundation

public struct BubbleHitTarget: Equatable, Sendable {
    public var path: String
    public var center: CGPoint
    public var radius: CGFloat

    public init(path: String, center: CGPoint, radius: CGFloat) {
        self.path = path
        self.center = center
        self.radius = radius
    }
}

public enum BubbleHitTesting {
    public static func target(at point: CGPoint, in targets: [BubbleHitTarget]) -> BubbleHitTarget? {
        targets
            .filter { target in
                hypot(point.x - target.center.x, point.y - target.center.y) <= target.radius
            }
            .min { lhs, rhs in
                if lhs.radius == rhs.radius {
                    return lhs.path < rhs.path
                }
                return lhs.radius < rhs.radius
            }
    }
}
