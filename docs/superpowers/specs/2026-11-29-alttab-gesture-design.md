# AltTabGesture: design

Date: 2026-11-29

## Intent and why
The user is used to Windows, where a three-finger swipe left/right cycles windows like Alt+Tab. They already run the AltTab macOS app (Windows-style switcher) but it has no trackpad gestures. This app adds the gesture layer only: it drives AltTab's existing keyboard shortcut.

## Goals
- Three fingers down, then swipe right: next window. Swipe left: previous window.
- Modifier stays held while fingers remain down, so several swipes step through several windows. Lifting fingers releases the modifier, which commits the selection (Windows feel).
- Menu-bar app (no Dock icon) with Quit, Enable/Disable toggle, and a Launch at Login option.

## Non-goals
- No custom window switcher UI (AltTab does that).
- No other gestures, no Intel/older-macOS support work beyond what the current Mac runs.
- No App Store distribution.

## Anti-goals (failure even if it "works")
- Stuck modifier key after a crash, sleep, or a lost touch event. Must always release.
- Triggering on normal two-finger scrolling or accidental palm touches.
- Fighting macOS's own three-finger gestures silently (the user is told to disable them).

## Constraints
- Swift, AppKit menu-bar app, built with Swift Package Manager or Xcode project, no third-party dependencies.
- Trackpad input via the private `MultitouchSupport` framework (loaded dynamically). May break on macOS updates; isolate it behind one protocol so it can be swapped.
- Needs Accessibility permission to post key events (`CGEvent`). Prompt and detect missing permission.
- User must disable macOS three-finger swipe gestures in System Settings > Trackpad > More Gestures.

## Approaches considered
1. Custom Swift app, direct `MultitouchSupport` (chosen by user, recommended).
2. Same app via an open-source wrapper package: less low-level code, but adds a possibly unmaintained dependency.
3. BetterTouchTool: no code, but unsure it can hold a modifier across multiple swipes.

## Design (user-decided: approach 1; my calls marked *)
Four components behind small interfaces:
1. **TouchSource**: wraps MultitouchSupport, emits frames of touch points (id, normalized x/y, timestamp). Single file; the only place private API is touched.
2. **GestureRecognizer**: pure logic. Exactly three fingers down starts a session. Horizontal travel past a step threshold emits `.next` or `.previous`, then resets the anchor so continued swiping emits more steps. Fingers dropping below three ends the session. Mostly vertical movement is ignored.* Unit-testable with synthetic frames.
3. **ShortcutDriver**: on session start, press and hold the modifier (default Option*, matching AltTab's default); on step, tap Tab or Shift+Tab; on session end, release the modifier. Failsafe: release on app quit, sleep, disable, and a timeout.*
4. **App shell**: menu-bar item, Accessibility permission check, enable toggle, login item, config for the shortcut and step threshold (plist/UserDefaults)*.

## Multi-agent execution (user-requested)
After plan approval, independent components are built by parallel agents: one on TouchSource, one on GestureRecognizer with tests, one on ShortcutDriver; then the app shell and integration are done by one agent, followed by a review pass. Interfaces are fixed in the plan first so agents don't conflict.

## Left to the builder
Exact threshold values (tuned by feel), project layout, icon, config format details.

## Verification
Recognizer unit tests with synthetic frames; manual test on the real trackpad with AltTab running; check that the modifier is never left held.

## Addendum 2026-11-29: vertical steps and scroll blocking (approved by user)

Found on real hardware: (a) AltTab's grid has rows, so the user needs up/down; (b) while three fingers are down macOS still delivers left/right scroll / swipe-between-pages events to the window behind the switcher, which scrolls or navigates.

**Goals**
- Three fingers up/down sends Up/Down arrow while the switcher is open (after at least one horizontal step, i.e. Option is already pressed). Vertical steps before that are ignored and never press Option. Diagonals follow the dominant axis.
- While 3+ fingers touch the pad, and 0.5 s after the last time that was true (scroll momentum), scroll-wheel and swipe events are swallowed by a CGEventTap. Otherwise nothing is touched, so two-finger scrolling is unaffected.

**Anti-goals / safety**
- The tap fails open: if it cannot be created, is disabled by the system, the app is disabled, untrusted, asleep or quitting, events pass through. Never block scrolling by mistake.
- The Option-release guarantees are unchanged.

**My calls (marked as such):** Up arrow = swipe up (y assumed to grow upward on MultitouchSupport; `invertVertical` flips it; verify with `--log-touches`). Vertical step threshold default 0.12 (the pad is shorter than wide). Arrow events carry Option plus the secondary-fn and numeric-pad flags real arrow keys carry. Also fixes the `fromDefaults` bug where a value of exactly 1 was rejected as a Bool. Build script installs to /Applications (where the user now keeps the app) and gets an `INSTALL=0` build-only mode.

## Addendum 2026-11-30: three-finger tap force-quits the frontmost app (user chose option C, overnight, no questions)

**Intent.** A quick three-finger tap force-quits the frontmost app immediately, no confirmation. The user chose this over a confirmation or the Force Quit window after being told the risk (unsaved work lost; taps are easy to trigger by accident).

**Goals**
- Recognizer emits a new `GestureEvent.tap` when a three-finger session ends by lifting fingers (count != 3) with no steps, never having seen 4+ fingers, duration <= `tapMaxDuration` (0.30 s, frame timestamps) and mean travel <= `tapMaxTravel` (0.03 normalized, both axes). `reset()`-driven ends (sleep, disable, restart) never emit `.tap`.
- `ShortcutDriver` ignores `.tap` (no keys, Option never pressed).
- Shell: on `.tap`, if enabled and trusted and the policy allows, call `NSWorkspace.shared.frontmostApplication?.forceTerminate()`.

**Safeguards that keep it immediate (my calls, since the user wants no confirmation)**
- Menu toggle "Three-finger tap force quits frontmost app" persisted in UserDefaults key `tapForceQuit`, default ON (user's request); `defaults write com.local.alttabgesture tapForceQuit -bool false` also works.
- Pure `ForceQuitPolicy` in Core: never force quits protected bundle IDs: this app (`com.local.alttabgesture`), AltTab (`com.lwouis.alt-tab-macos`), Finder, Dock, loginwindow, SystemUIServer, WindowServer-related system UI (`com.apple.finder`, `com.apple.dock`, `com.apple.loginwindow`, `com.apple.systemuiserver`); never nil/unknown apps; 1.5 s cooldown between force quits; a frontmost app identified only by bundle id (no id -> no action).
- A just-ended swipe session never counts as a tap (steps seen); a tap right after a swipe/scroll (within 0.4 s of the previous session ending) is ignored.
- The status line shows "Force quit <app name>" for a few seconds as feedback.
- Honest limit: nothing prevents a deliberate or accidental fast three-finger tap from killing the frontmost app; documented in README.

**Anti-goals.** No effect on swipes, Option-release guarantees, arrow keys or scroll blocking.
