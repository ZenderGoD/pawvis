import CoreGraphics
import Foundation
import PawvisCore

/// Holds ⌘ down across frames for the pinch-driven ⌘Tab switcher. The one
/// place a modifier stays down between events, so every exit path must reach
/// `commit` or `cancel` (the engine's `forceRelease` guarantees one).
final class AppSwitcherController {
    private let source = CGEventSource(stateID: .hidSystemState)
    private var commandDown = false

    private enum Key {
        static let command: CGKeyCode = 55
        static let shift: CGKeyCode = 56
        static let tab: CGKeyCode = 48
        static let escape: CGKeyCode = 53
    }

    func apply(_ step: AppSwitcherStep) {
        switch step {
        case .begin:
            if !commandDown {
                post(Key.command, down: true, flags: .maskCommand)
                commandDown = true
            }
            tap(Key.tab, flags: .maskCommand)
        case .next:
            guard commandDown else { return }
            tap(Key.tab, flags: .maskCommand)
        case .previous:
            guard commandDown else { return }
            post(Key.shift, down: true, flags: [.maskCommand, .maskShift])
            tap(Key.tab, flags: [.maskCommand, .maskShift])
            post(Key.shift, down: false, flags: .maskCommand)
        case .commit:
            releaseCommand()
        case .cancel:
            if commandDown { tap(Key.escape, flags: .maskCommand) }
            releaseCommand()
        }
    }

    /// Safety net for app quit: never leave ⌘ logically down.
    func releaseCommand() {
        guard commandDown else { return }
        post(Key.command, down: false, flags: [])
        commandDown = false
    }

    private func tap(_ key: CGKeyCode, flags: CGEventFlags) {
        post(key, down: true, flags: flags)
        post(key, down: false, flags: flags)
    }

    /// Paced like TextTyper: back-to-back key posts are intermittently
    /// dropped, and a lost ⌘-up would wedge the keyboard.
    private func post(_ key: CGKeyCode, down: Bool, flags: CGEventFlags) {
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down) else { return }
        event.flags = flags
        event.post(tap: .cghidEventTap)
        usleep(8000)
    }
}
