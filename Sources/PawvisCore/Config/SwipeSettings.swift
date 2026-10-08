import Foundation

/// What each swipe slot (3 or 4 fingers × direction) does. Defaults follow
/// the Mac trackpad: the hand moving left goes "forward"/to the desktop on
/// the right, as fingers on a trackpad do.
public struct SwipeSettings: Codable, Equatable, Sendable {
    /// Keyed "3-left", "4-up", …; an explicit `nil` entry means unassigned.
    private var slots: [String: GestureAction?]

    public init() {
        slots = [:]
        for fingers in SwipeFingerCount.allCases {
            for direction in SwipeDirection.allCases {
                slots[Self.key(fingers, direction)] = Self.defaultAction(fingers, direction)
            }
        }
    }

    public func action(fingers: SwipeFingerCount, direction: SwipeDirection) -> GestureAction? {
        let key = Self.key(fingers, direction)
        guard let stored = slots[key] else { return Self.defaultAction(fingers, direction) }
        return stored
    }

    public mutating func setAction(_ action: GestureAction?, fingers: SwipeFingerCount,
                                   direction: SwipeDirection) {
        slots[Self.key(fingers, direction)] = .some(action)
    }

    private static func key(_ f: SwipeFingerCount, _ d: SwipeDirection) -> String {
        "\(f.rawValue)-\(d.rawValue)"
    }

    private static func defaultAction(_ f: SwipeFingerCount, _ d: SwipeDirection) -> GestureAction {
        switch (f, d) {
        case (.three, .left): return GestureAction(kind: .browserForward)
        case (.three, .right): return GestureAction(kind: .browserBack)
        case (.four, .left): return GestureAction(kind: .desktopRight)
        case (.four, .right): return GestureAction(kind: .desktopLeft)
        case (_, .up): return GestureAction(kind: .missionControl)
        case (.three, .down): return GestureAction(kind: .appWindows)
        case (.four, .down): return GestureAction(kind: .showDesktop)
        }
    }

    enum CodingKeys: String, CodingKey { case slots }

    public init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let stored = try? c.decodeIfPresent([String: GestureAction?].self, forKey: .slots) {
            for (key, value) in stored where slots.keys.contains(key) { slots[key] = value }
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(slots, forKey: .slots)
    }
}
