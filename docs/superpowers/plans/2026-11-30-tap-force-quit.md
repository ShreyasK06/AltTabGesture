# Three-Finger Tap Force Quit Implementation Plan

> Historical: this plan was written for a force-quit tap and is superseded by the spec addendum 2026-11-30 (Command+W); the body is kept for history.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development. Steps use checkbox syntax.

**Goal:** A fast three-finger tap force-quits the frontmost app, with safeguards that do not add a confirmation.

**Architecture:** Core (pure, tested): `GestureEvent.tap`, tap detection in `GestureRecognizer`, `ForceQuitPolicy`. Shell: toggle, wiring, `forceTerminate`, README.

**Tech Stack:** Swift 6, SwiftPM, AppKit (`NSWorkspace`, `NSRunningApplication`), Swift Testing.

**Spec:** `docs/superpowers/specs/2026-11-29-alttab-gesture-design.md` (Addendum 2026-11-30).

## Global Constraints
- Swift 6 strict concurrency, zero warnings, no third-party deps; private API stays in `MultitouchTouchSource.swift` only.
- Do not weaken any Option-release path; `.tap` must never press Option or post keys.
- NO AI/Claude/co-author mentions in commits, code, comments or docs (CLAUDE.md). Plain commit messages.
- Do NOT run `scripts/build-app.sh` in install mode, do not touch the installed /Applications app, do not push, do not merge to main. Use `INSTALL=0 scripts/build-app.sh` to verify.
- Tests via the flagged command in CLAUDE.md (86 pass now).

## Review Focus
1. A swipe session (any step) never yields `.tap`; 3→4 fingers never yields `.tap`; `reset()` never yields `.tap`.
2. Slow three-finger touch (> 0.30 s) or drift (> 0.03) is not a tap; exact boundaries.
3. Two-finger/one-finger touches never tap; a tap right after a swipe ends is ignored (0.4 s).
4. Policy: protected bundle IDs, nil bundle id, cooldown 1.5 s boundaries, disabled flag.
5. The shell never force quits when disabled, untrusted, or the policy says no; never kills itself or AltTab.

## Task 1: Core — tap event, tap detection, ForceQuitPolicy

**Files:** Modify `Sources/AltTabGestureCore/Types.swift`, `GestureRecognizer.swift`, `GestureConfig.swift`, `ShortcutDriver.swift`; Create `ForceQuitPolicy.swift`; Tests: update `GestureRecognizerTests`, `GestureConfigDefaultsTests`, `ShortcutDriverTests`; create `ForceQuitPolicyTests.swift`.

**Interfaces:**
- Produces: `GestureEvent.tap`. `GestureConfig` gains `tapMaxDuration: TimeInterval = 0.30`, `tapMaxTravel: Float = 0.03`, `tapIgnoreAfterSession: TimeInterval = 0.4` (init params appended; keys `tapMaxDuration`, `tapMaxTravel` parsed by `fromDefaults` with the existing positive-number rules). `public struct ForceQuitPolicy { public init(protectedBundleIDs: Set<String> = ForceQuitPolicy.defaultProtected, cooldown: TimeInterval = 1.5); public static let defaultProtected: Set<String>; public mutating func shouldForceQuit(bundleID: String?, now: TimeInterval) -> Bool }` (records `now` as last quit time only when returning true).
- Consumes: existing recognizer/driver types.

- [ ] **Step 1: Write failing tests**
  - Recognizer (using `TouchFrame.timestamp` seconds): 3 settle frames + a few 3-finger frames over 0.15 s with travel 0.01, then a 2-finger frame → events end `[.ended]` preceded by `.tap` in the SAME returned array as `[.tap, .ended]`; same via 0 fingers; duration 0.31 s → `[.ended]` only; duration exactly 0.30 s → tap (<=); travel 0.04 → no tap; travel exactly 0.03 → tap (use exactly representable floats, e.g. tapMaxTravel 0.25 in a custom config); a session that emitted any `.step` → no tap; a frame with 4 fingers during the session then lift → no tap; `reset()` → `[.ended]` only; 2-finger-only sequence → nothing; tap within 0.4 s after the previous session's end timestamp → `[.ended]` only (second tap), and after 0.4 s → tap.
  - Driver: `.tap` posts nothing and does not press Option in any state (idle, armed, pressed).
  - Config: new keys parse/fallback, including value 1.
  - Policy: protected IDs (self `com.local.alttabgesture`, `com.lwouis.alt-tab-macos`, `com.apple.finder`, `com.apple.dock`, `com.apple.loginwindow`, `com.apple.systemuiserver`) return false; nil returns false; unknown id true; second call within cooldown false, at exactly 1.5 s true, protected/nil calls do not start the cooldown.
- [ ] **Step 2:** Run flagged tests; expect failures.
- [ ] **Step 3: Implement.** Recognizer tracks session start timestamp, max drift from the anchor-at-began (use mean position at began vs each frame; travel = max(|dx|,|dy|)), `sawStep`, `sawMore` (count > 3), and `lastSessionEnd` timestamp for the ignore window; emits `[.tap, .ended]` only when ended via a non-3 frame with count <= 3... (count > 3 sets sawMore and ends without tap). Driver: `.tap` case returns immediately. Policy per interface.
- [ ] **Step 4:** Full flagged suite passes, zero warnings.
- [ ] **Step 5:** Commit `feat: tap gesture event and force quit policy`.

## Task 2: Shell — wiring, toggle, forceTerminate, docs (after Task 1)

**Files:** Modify `Sources/AltTabGesture/AppDelegate.swift`, `README.md`; Tests: none (AppKit), but keep logic in Core.

- [ ] **Step 1:** In `handleFrame`, after feeding events to the driver, on `.tap` call a new `handleTap()`: guards `enabled && trusted && tapForceQuitEnabled`; reads `NSWorkspace.shared.frontmostApplication` (bundle id, localizedName, processIdentifier); asks `ForceQuitPolicy.shouldForceQuit(bundleID:now:)` with `systemUptime`; if true calls `app.forceTerminate()`; sets the status line to "Force quit <name>" and clears it back after ~4 s (use the existing menu update path; do not break the Accessibility/error status precedence).
- [ ] **Step 2:** Menu item "Three-finger tap force quits frontmost app" with checkmark, persisted in `UserDefaults` key `tapForceQuit` (default true when unset), toggling updates the menu; `defaults write … tapForceQuit -bool false` honored at launch.
- [ ] **Step 3:** README: document the tap feature, the risk plainly (immediate, no confirmation, unsaved work is lost), the protected apps and cooldown, the menu toggle and defaults key, the `tapMaxDuration` / `tapMaxTravel` keys, and that the macOS three-finger tap (Look up) must stay off.
- [ ] **Step 4:** `swift build` zero warnings, full flagged tests, `INSTALL=0 scripts/build-app.sh`, codesign verify; launch only the binary under `build/` for 3 s and kill only that PID. Do not install.
- [ ] **Step 5:** Commit `feat: three-finger tap force quits the frontmost app`.
