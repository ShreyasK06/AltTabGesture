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
    /// Release Option if no touch frame arrives for this long while a session is in progress.
    public var frameSilenceTimeout: TimeInterval
    /// Normalized vertical travel per up/down step.
    public var verticalStepThreshold: Float
    public var invertVertical: Bool

    public init(
        stepThreshold: Float = 0.08,
        settleFrames: Int = 3,
        verticalRatio: Float = 1.0,
        invertDirection: Bool = false,
        inactivityTimeout: TimeInterval = 10,
        frameSilenceTimeout: TimeInterval = 2.0,
        verticalStepThreshold: Float = 0.12,
        invertVertical: Bool = false
    ) {
        self.stepThreshold = stepThreshold
        self.settleFrames = settleFrames
        self.verticalRatio = verticalRatio
        self.invertDirection = invertDirection
        self.inactivityTimeout = inactivityTimeout
        self.frameSilenceTimeout = frameSilenceTimeout
        self.verticalStepThreshold = verticalStepThreshold
        self.invertVertical = invertVertical
    }

    /// Builds a config from user defaults; missing, invalid or non-positive values fall back to defaults.
    public static func fromDefaults(_ get: (String) -> Any?) -> GestureConfig {
        func positiveDouble(_ key: String) -> Double? {
            guard let n = get(key) as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { return nil }
            let v = n.doubleValue
            return v.isFinite && v > 0 ? v : nil
        }
        let d = GestureConfig()
        var c = d
        if let v = positiveDouble("stepThreshold") { c.stepThreshold = Float(v) }
        if let v = positiveDouble("settleFrames"), v == v.rounded(), v < 1000 { c.settleFrames = Int(v) }
        if let b = get("invertDirection") as? Bool { c.invertDirection = b }
        if let v = positiveDouble("inactivityTimeout") { c.inactivityTimeout = v }
        if let v = positiveDouble("frameSilenceTimeout") { c.frameSilenceTimeout = v }
        if let v = positiveDouble("verticalStepThreshold") { c.verticalStepThreshold = Float(v) }
        if let b = get("invertVertical") as? Bool { c.invertVertical = b }
        return c
    }
}
