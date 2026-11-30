import Foundation
import AltTabGestureCore

public enum TouchSourceError: Error, Equatable {
    case frameworkUnavailable
    case symbolMissing(String)
    case noDevices
}

// Community-documented MTTouch layout (stride 96 bytes):
//   0 Int32 frame | 8 Double timestamp | 16 Int32 identifier | 20 Int32 state
//   24 Int32 fingerNumber | 28 Int32 handId
//   32 Float normalized.position.x | 36 Float normalized.position.y
//   40 Float normalized.velocity.x | 44 Float normalized.velocity.y
//   48 Float size | ... | 96 end
private enum MTLayout {
    static let stride = 96
    static let identifier = 16
    static let normX = 32
    static let normY = 36
}

private typealias MTDeviceRef = UnsafeMutableRawPointer
private typealias MTContactCallback = @convention(c) (
    UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, Int32, Double, Int32
) -> Int32

private typealias CreateListFn = @convention(c) () -> Unmanaged<CFArray>?
private typealias RegisterFn = @convention(c) (UnsafeMutableRawPointer, MTContactCallback) -> Void
private typealias DeviceFn = @convention(c) (UnsafeMutableRawPointer, Int32) -> Void
private typealias StopFn = @convention(c) (UnsafeMutableRawPointer) -> Void

private let frameworkPath = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"

/// Holds the single active instance for the non-capturing C callback.
private final class ActiveBox: @unchecked Sendable {
    private let lock = NSLock()
    private var source: MultitouchTouchSource?
    func set(_ s: MultitouchTouchSource?) { lock.lock(); source = s; lock.unlock() }
    func get() -> MultitouchTouchSource? { lock.lock(); defer { lock.unlock() }; return source }
}
private let activeBox = ActiveBox()

private let contactCallback: MTContactCallback = { device, touches, count, timestamp, _ in
    guard let touches, count >= 0, let source = activeBox.get() else { return 0 }
    guard source.accept(device: device, touchCount: Int(count)) else { return 0 }
    var points: [TouchPoint] = []
    points.reserveCapacity(Int(count))
    for i in 0..<Int(count) {
        let base = UnsafeRawPointer(touches).advanced(by: i * MTLayout.stride)
        points.append(TouchPoint(
            id: Int(base.load(fromByteOffset: MTLayout.identifier, as: Int32.self)),
            x: base.load(fromByteOffset: MTLayout.normX, as: Float.self),
            y: base.load(fromByteOffset: MTLayout.normY, as: Float.self)))
    }
    source.deliver(TouchFrame(timestamp: timestamp, points: points))
    return 0
}

public final class MultitouchTouchSource: TouchSource, @unchecked Sendable {
    public var onFrame: ((TouchFrame) -> Void)?

    private var handle: UnsafeMutableRawPointer?
    private var devices: [UnsafeMutableRawPointer] = []
    private var unregister: RegisterFn?
    private var stopDevice: StopFn?
    private var deviceList: Unmanaged<CFArray>?
    private let arbiterLock = NSLock()
    private var arbiter = DeviceArbiter()
    private var createList: CreateListFn?

    public init() {}

    /// Single-device filter: callbacks may arrive concurrently from several devices.
    fileprivate func accept(device: UnsafeMutableRawPointer?, touchCount: Int) -> Bool {
        let id = device.map { Int(bitPattern: $0) } ?? 0
        arbiterLock.lock(); defer { arbiterLock.unlock() }
        return arbiter.accept(deviceID: id, touchCount: touchCount)
    }

    /// Number of multitouch devices currently present, or nil if not running.
    public func deviceCount() -> Int? {
        guard handle != nil, let createList else { return nil }
        guard let list = createList() else { return 0 }
        defer { list.release() }
        return CFArrayGetCount(list.takeUnretainedValue())
    }

    public static func isAvailable() -> Bool {
        guard let h = dlopen(frameworkPath, RTLD_LAZY) else { return false }
        defer { dlclose(h) }
        let names: [String] = ["MTDeviceCreateList", "MTRegisterContactFrameCallback",
                "MTUnregisterContactFrameCallback", "MTDeviceStart", "MTDeviceStop"]
        return names.allSatisfy { dlsym(h, $0) != nil }
    }

    fileprivate func deliver(_ frame: TouchFrame) {
        DispatchQueue.main.async { [self] in
            guard activeBox.get() === self else { return }
            onFrame?(frame)
        }
    }

    public func start() throws {
        if handle != nil { return }
        guard let h = dlopen(frameworkPath, RTLD_NOW) else { throw TouchSourceError.frameworkUnavailable }
        func sym(_ name: String) throws -> UnsafeMutableRawPointer {
            guard let p = dlsym(h, name) else { dlclose(h); throw TouchSourceError.symbolMissing(name) }
            return p
        }
        let create = unsafeBitCast(try sym("MTDeviceCreateList"), to: CreateListFn.self)
        let register = unsafeBitCast(try sym("MTRegisterContactFrameCallback"), to: RegisterFn.self)
        let unreg = unsafeBitCast(try sym("MTUnregisterContactFrameCallback"), to: RegisterFn.self)
        let startFn = unsafeBitCast(try sym("MTDeviceStart"), to: DeviceFn.self)
        let stopFn = unsafeBitCast(try sym("MTDeviceStop"), to: StopFn.self)

        guard let list = create() else { dlclose(h); throw TouchSourceError.noDevices }
        let array = list.takeUnretainedValue()
        let count = CFArrayGetCount(array)
        guard count > 0 else { list.release(); dlclose(h); throw TouchSourceError.noDevices }

        var devs: [UnsafeMutableRawPointer] = []
        for i in 0..<count {
            if let d = CFArrayGetValueAtIndex(array, i) { devs.append(UnsafeMutableRawPointer(mutating: d)) }
        }
        arbiterLock.lock(); arbiter.reset(); arbiterLock.unlock()
        activeBox.set(self)
        for d in devs {
            register(d, contactCallback)
            startFn(d, 0)
        }
        handle = h
        devices = devs
        deviceList = list  // keep devices alive until stop()
        unregister = unreg
        createList = create
        stopDevice = stopFn
    }

    public func stop() {
        guard let h = handle else { return }
        activeBox.set(nil)
        for d in devices {
            unregister?(d, contactCallback)
            stopDevice?(d)
        }
        devices = []
        deviceList?.release()
        deviceList = nil
        unregister = nil
        stopDevice = nil
        createList = nil
        handle = nil
        dlclose(h)
        let final = TouchFrame(timestamp: ProcessInfo.processInfo.systemUptime, points: [])
        if Thread.isMainThread { onFrame?(final) } else { DispatchQueue.main.async { [self] in onFrame?(final) } }
    }
}
