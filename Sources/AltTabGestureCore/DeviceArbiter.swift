/// Picks one active multitouch device so several devices (trackpad, Magic Mouse)
/// never feed the recognizer at once. The first device to report touches becomes
/// active; others are dropped until the active one reports an empty frame.
public struct DeviceArbiter: Sendable {
    private var active: Int?

    public init() {}

    /// Returns whether a frame from `deviceID` should be delivered.
    public mutating func accept(deviceID: Int, touchCount: Int) -> Bool {
        if let current = active {
            guard current == deviceID else { return false }
            if touchCount == 0 { active = nil }
            return true
        }
        guard touchCount > 0 else { return false }
        active = deviceID
        return true
    }

    public mutating func reset() { active = nil }
}
