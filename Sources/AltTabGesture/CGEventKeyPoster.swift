import ApplicationServices
import AltTabGestureCore
import CoreGraphics

final class CGEventKeyPoster: KeyPoster {
    private static let optionKeyCode: CGKeyCode = 58
    private static let commandKeyCode: CGKeyCode = 55
    private static let wKeyCode: CGKeyCode = 13
    private static let tabKeyCode: CGKeyCode = 48

    private static let upArrowKeyCode: CGKeyCode = 126
    private static let downArrowKeyCode: CGKeyCode = 125

    static func hasAccessibilityPermission(prompt: Bool) -> Bool {
        let key = "AXTrustedCheckOptionPrompt"
        let options = [key: prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    func setModifier(down: Bool) {
        let source = CGEventSource(stateID: .hidSystemState)
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: Self.optionKeyCode, keyDown: down) else { return }
        event.type = .flagsChanged
        event.flags = down ? .maskAlternate : []
        event.post(tap: .cghidEventTap)
    }

    func tapTab(shift: Bool) {
        let source = CGEventSource(stateID: .hidSystemState)
        var flags: CGEventFlags = .maskAlternate
        if shift { flags.insert(.maskShift) }
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: Self.tabKeyCode, keyDown: down) else { continue }
            event.flags = flags
            event.post(tap: .cghidEventTap)
        }
    }

    func tapArrow(up: Bool) {
        let source = CGEventSource(stateID: .hidSystemState)
        let code = up ? Self.upArrowKeyCode : Self.downArrowKeyCode
        let flags: CGEventFlags = [.maskAlternate, .maskSecondaryFn, .maskNumericPad]
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { continue }
            event.flags = flags
            event.post(tap: .cghidEventTap)
        }
    }

    /// Command down, W down/up carrying only the Command flag, Command up.
    func tapCloseWindow() {
        let source = CGEventSource(stateID: .hidSystemState)
        func make(_ code: CGKeyCode, down: Bool, flags: CGEventFlags, flagsChanged: Bool) -> CGEvent? {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { return nil }
            if flagsChanged { event.type = .flagsChanged }
            event.flags = flags
            return event
        }
        // Build all four first: Command is only pressed if its release can also be posted.
        guard let commandDown = make(Self.commandKeyCode, down: true, flags: .maskCommand, flagsChanged: true),
              let wDown = make(Self.wKeyCode, down: true, flags: .maskCommand, flagsChanged: false),
              let wUp = make(Self.wKeyCode, down: false, flags: .maskCommand, flagsChanged: false),
              let commandUp = make(Self.commandKeyCode, down: false, flags: [], flagsChanged: true)
        else { return }
        for event in [commandDown, wDown, wUp, commandUp] { event.post(tap: .cghidEventTap) }
    }
}
