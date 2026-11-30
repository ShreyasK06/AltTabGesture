import Foundation

/// A single finger contact. x and y are normalized 0...1; x grows rightward.
public struct TouchPoint: Equatable, Sendable {
    public let id: Int
    public let x: Float
    public let y: Float

    public init(id: Int, x: Float, y: Float) {
        self.id = id
        self.x = x
        self.y = y
    }
}

public struct TouchFrame: Equatable, Sendable {
    public let timestamp: TimeInterval
    public let points: [TouchPoint]

    public init(timestamp: TimeInterval, points: [TouchPoint]) {
        self.timestamp = timestamp
        self.points = points
    }
}

public enum Direction: Sendable {
    case next, previous, up, down
}

public enum GestureEvent: Equatable, Sendable {
    case began
    case step(Direction)
    case ended
    /// A quick three-finger touch-and-lift with no swipe. Always precedes `.ended`.
    case tap
}

public protocol TouchSource: AnyObject {
    var onFrame: ((TouchFrame) -> Void)? { get set }
    func start() throws
    func stop()
}

public protocol KeyPoster: AnyObject {
    func setModifier(down: Bool)
    func tapTab(shift: Bool)
    func tapArrow(up: Bool)
    func tapCloseWindow()
}
