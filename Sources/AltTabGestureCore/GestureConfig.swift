import Foundation

public struct GestureConfig: Sendable {
    /// Normalized horizontal travel per step.
    public var stepThreshold: Float
    /// Consecutive 3-finger frames required before `.began`.
    public var settleFrames: Int
    /// A step requires `|dx| > verticalRatio * |dy|`.
    public var verticalRatio: Float
    public var invertDirection: Bool
    public var inactivityTimeout: TimeInterval

    public init(
        stepThreshold: Float = 0.08,
        settleFrames: Int = 3,
        verticalRatio: Float = 1.0,
        invertDirection: Bool = false,
        inactivityTimeout: TimeInterval = 10
    ) {
        self.stepThreshold = stepThreshold
        self.settleFrames = settleFrames
        self.verticalRatio = verticalRatio
        self.invertDirection = invertDirection
        self.inactivityTimeout = inactivityTimeout
    }
}
