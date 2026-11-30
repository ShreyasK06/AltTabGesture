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
    /// Longest three-finger session (seconds of frame time) that still counts as a tap.
    public var tapMaxDuration: TimeInterval
    /// Largest normalized drift (either axis) from the start position that still counts as a tap.
    public var tapMaxTravel: Float
    /// A tap starting sooner than this after the previous session ended is ignored.
    public var tapIgnoreAfterSession: TimeInterval
    /// Longest whole touch episode (first finger down to last finger lift, in frame time) that can be a tap.
    public var tapEpisodeMax: TimeInterval
    /// How long (frame time) an active session survives a drop to one or two fingers before it ends.
    public var dipGraceTime: TimeInterval
    /// A reversal needs a retreat from the peak of at least this multiple of the axis' step threshold (>= 1).
    public var reversalFactor: Float
    /// Most `.step` events one frame may emit when fast motion covers several thresholds at once (1...10).
    public var maxStepsPerFrame: Int

    public init(
        stepThreshold: Float = 0.08,
        settleFrames: Int = 3,
        verticalRatio: Float = 1.0,
        invertDirection: Bool = false,
        inactivityTimeout: TimeInterval = 10,
        frameSilenceTimeout: TimeInterval = 2.0,
        verticalStepThreshold: Float = 0.12,
        invertVertical: Bool = false,
        tapMaxDuration: TimeInterval = 0.30,
        tapMaxTravel: Float = 0.03,
        tapIgnoreAfterSession: TimeInterval = 0.4,
        tapEpisodeMax: TimeInterval = 0.50,
        dipGraceTime: TimeInterval = 0.12,
        reversalFactor: Float = 1.25,
        maxStepsPerFrame: Int = 3
    ) {
        self.stepThreshold = stepThreshold
        self.settleFrames = settleFrames
        self.verticalRatio = verticalRatio
        self.invertDirection = invertDirection
        self.inactivityTimeout = inactivityTimeout
        self.frameSilenceTimeout = frameSilenceTimeout
        self.verticalStepThreshold = verticalStepThreshold
        self.invertVertical = invertVertical
        self.tapMaxDuration = tapMaxDuration
        self.tapMaxTravel = tapMaxTravel
        self.tapIgnoreAfterSession = tapIgnoreAfterSession
        self.tapEpisodeMax = tapEpisodeMax
        self.dipGraceTime = dipGraceTime
        self.reversalFactor = reversalFactor
        self.maxStepsPerFrame = maxStepsPerFrame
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
        if let v = positiveDouble("tapMaxDuration") { c.tapMaxDuration = v }
        if let v = positiveDouble("tapMaxTravel") { c.tapMaxTravel = Float(v) }
        if let v = positiveDouble("tapEpisodeMax") { c.tapEpisodeMax = v }
        if let v = positiveDouble("dipGraceTime") { c.dipGraceTime = v }
        if let v = positiveDouble("reversalFactor"), v >= 1, v < 100 { c.reversalFactor = Float(v) }
        if let v = positiveDouble("maxStepsPerFrame"), v == v.rounded(), v <= 10 { c.maxStepsPerFrame = Int(v) }
        return c
    }
}
