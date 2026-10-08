import Foundation

/// Both hands pinching thumb to index: spreading them apart zooms in one
/// step per `step` of extra distance, bringing them together zooms out.
public struct TwoHandZoom: Equatable, Sendable {
    public private(set) var active = false
    private var anchorDistance: Double = 0

    public init() {}

    /// `pinchPoints`: both hands' pinch points while both pinch, else nil.
    public mutating func update(pinchPoints: (Vec2, Vec2)?, step: Double) -> [ZoomDirection] {
        guard let points = pinchPoints, step > 0 else {
            active = false
            return []
        }
        let distance = points.0.distance(to: points.1)
        guard active else {
            active = true
            anchorDistance = distance
            return []
        }
        var out: [ZoomDirection] = []
        while distance - anchorDistance >= step {
            anchorDistance += step
            out.append(.zoomIn)
        }
        while anchorDistance - distance >= step {
            anchorDistance -= step
            out.append(.zoomOut)
        }
        return out
    }

    public mutating func reset() {
        active = false
    }
}
