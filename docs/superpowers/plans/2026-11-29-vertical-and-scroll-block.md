# Vertical Steps and Scroll Blocking Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax.

**Goal:** Three-finger up/down sends arrow keys inside the open AltTab switcher, and the window behind no longer scrolls/navigates while three fingers are down.

**Architecture:** Core (pure, tested) gains vertical recognition, an arrow key path through `KeyPoster`, a `ScrollSuppressionGate`, and config. The executable gains `ScrollSuppressor` (a CGEventTap that consults the gate) and wiring.

**Tech Stack:** Swift 6, SwiftPM, CoreGraphics event taps, Swift Testing.

**Spec:** `docs/superpowers/specs/2026-11-29-alttab-gesture-design.md` (see "Addendum 2026-11-29").

## Global Constraints

- Swift 6 strict concurrency, zero warnings, no third-party dependencies; private API stays only in `MultitouchTouchSource.swift`.
- The held Option key must always be released (gesture end, quit, signals, sleep, disable, permission loss, both timeouts). Do not weaken any existing release path.
- Scroll blocking fails open (see spec). It is active only while 3+ fingers are down plus 0.5 s afterwards.
- NO `Co-Authored-By` or "Generated with" lines in commit messages, docs or code (see CLAUDE.md). Commits are authored by the repo owner only.
- Tests: Swift Testing, run with the flagged command in CLAUDE.md. Do NOT run `scripts/build-app.sh` in install mode: it replaces the user's installed app and breaks their Accessibility grant.

## Review Focus

1. Vertical-dominant swipe before the switcher is open: no keys, Option not pressed.
2. Diagonal swipe emits only the dominant axis step.
3. Scroll gate: suppresses at 3+ fingers, keeps suppressing 0.5 s after, releases after; never suppresses with 0-2 fingers; `reset()` stops suppression immediately.
4. Event tap disabled by the system (timeout/user input) is re-enabled; tap creation failure leaves scrolling untouched.
5. Disable / permission loss / sleep / quit tear the tap down and reset the gate.

## Task 1: Core — vertical steps, arrow path, gate, config

**Files:**
- Modify: `Sources/AltTabGestureCore/Types.swift`, `GestureRecognizer.swift`, `ShortcutDriver.swift`, `PermissionGatedKeyPoster.swift`, `GestureConfig.swift`
- Create: `Sources/AltTabGestureCore/ScrollSuppressionGate.swift`
- Test: update `GestureRecognizerTests`, `ShortcutDriverTests`, `PermissionGatedKeyPosterTests`, `GestureConfigDefaultsTests`; create `ScrollSuppressionGateTests.swift`

**Interfaces:**
- Produces: `Direction` gains `.up`, `.down`. `KeyPoster` gains `func tapArrow(up: Bool)`. `GestureConfig` gains `verticalStepThreshold: Float = 0.12`, `invertVertical: Bool = false` (init params, in that order after `frameSilenceTimeout`), parsed by `fromDefaults` from keys `verticalStepThreshold`, `invertVertical`. `public final class ScrollSuppressionGate { public init(holdAfter: TimeInterval = 0.5); public func noteTouchCount(_ count: Int, now: TimeInterval); public func shouldSuppress(now: TimeInterval) -> Bool; public func reset() }`.
- Consumes: existing types.

- [ ] **Step 1: Write failing tests**
  - Recognizer: with defaults, after `.began`, a dy of +0.13 (dx 0) emits `[.step(.up)]`, -0.13 emits `.step(.down)`; dy 0.10 (< 0.12) emits nothing; `invertVertical` swaps; diagonal dx=0.2,dy=0.13 emits only `.step(.next)`; diagonal dy=0.2,dx=0.09 emits only `.step(.up)`; exact tie |dx|==|dy| above both thresholds emits nothing (strict dominance); anchor moves after a vertical step (second 0.13 emits again). Update the old `verticalDominantMovementIgnored` / anchor tests so vertical movement BELOW `verticalStepThreshold` is the ignored case, preserving what they pinned.
  - Driver: `.step(.up)` / `.step(.down)` before any horizontal step posts nothing and does not press Option (Review Focus 1); after a `.step(.next)` it posts `tapArrow(up: true/false)` with no extra modifier call; refreshes `lastActivity`.
  - PermissionGatedKeyPoster: `tapArrow` blocked when untrusted, forwarded when trusted.
  - Gate: 0-2 fingers never suppress; 3 fingers suppress immediately; at 3→1 transition keeps suppressing until `holdAfter` (0.5 s) passes then stops (test at 0.49 s true, 0.51 s false); 4 fingers also suppress; `reset()` stops immediately; initial state doesn't suppress.
  - Config: `verticalStepThreshold` and `invertVertical` parse/fallback; a value of exactly `1` for `settleFrames`, `inactivityTimeout` and `frameSilenceTimeout` is accepted (regression for the Bool bug); actual Bool values for numeric keys are still rejected.
- [ ] **Step 2:** Run the flagged test command. Expected: compile failures / FAIL.
- [ ] **Step 3: Implement.** Recognizer: after the existing horizontal rule, add the vertical rule (`|dy| >= verticalStepThreshold && |dy| > verticalRatio*|dx|`; `up` when `dy > 0` XOR `invertVertical`; move anchor on both axes after any step). Driver: vertical steps require `pressed`, otherwise return. Gated poster forwards `tapArrow` only when trusted. Gate: store last count and last time count was >= 3. Config parsing: distinguish booleans with `CFGetTypeID(n) == CFBooleanGetTypeID()` instead of `n is Bool`. Update all `KeyPoster` fakes in tests.
- [ ] **Step 4:** Run the full flagged suite. Expected: all pass, zero warnings.
- [ ] **Step 5:** Commit `feat: vertical steps, arrow key path, scroll suppression gate`.

## Task 2: Shell — arrows, scroll suppressor, wiring, docs (after Task 1)

**Files:**
- Modify: `Sources/AltTabGesture/CGEventKeyPoster.swift`, `AppDelegate.swift`, `scripts/build-app.sh`, `README.md`
- Create: `Sources/AltTabGesture/ScrollSuppressor.swift`

**Interfaces:**
- Consumes: `ScrollSuppressionGate`, `KeyPoster.tapArrow(up:)`, `GestureConfig` additions.
- Produces: `@MainActor final class ScrollSuppressor { init(gate: ScrollSuppressionGate); func start() -> Bool; func stop() }`.

- [ ] **Step 1:** `CGEventKeyPoster.tapArrow(up:)`: key codes Up 126 / Down 125, down+up at `.cghidEventTap`, flags `[.maskAlternate, .maskSecondaryFn, .maskNumericPad]`.
- [ ] **Step 2:** `ScrollSuppressor`: `CGEvent.tapCreate` at `.cgSessionEventTap`, `.headInsertEventTap`, `.defaultTap`, mask = scrollWheel (raw 22) | swipe (raw 31). The `@convention(c)` callback gets the suppressor via `userInfo` (`Unmanaged`), runs on the main run loop (use `MainActor.assumeIsolated`), returns `nil` when `gate.shouldSuppress(now: systemUptime)` else the event unretained; on `.tapDisabledByTimeout` / `.tapDisabledByUserInput` re-enable the tap and pass through. Source added to the main run loop in `.commonModes`. `start()` returns false (no crash, no suppression) if tap creation fails; `stop()` disables the tap, removes the source, and is idempotent.
- [ ] **Step 3:** Wire in `AppDelegate`: one shared gate; call `gate.noteTouchCount(frame.points.count, now:)` on every frame (before recognizer, same `systemUptime` clock); start the suppressor in `apply()` only when enabled and trusted, stop it otherwise; `releaseEverything()`, sleep, disable, permission loss and terminate call `gate.reset()` and stop the suppressor; restart it with the source on wake. A failed `start()` shows no error status but is retried on the 3 s tick like the source.
- [ ] **Step 4:** `build-app.sh`: install destination `/Applications/AltTabGesture.app`; quit a running instance (`pkill -x AltTabGesture || true`) before copying; `INSTALL=0` builds, signs and verifies `build/AltTabGesture.app` only. README: up/down gestures, scroll blocking (and that it is only active with 3+ fingers), new config keys `verticalStepThreshold` / `invertVertical`, install path, a note that rebuilding requires removing and re-adding the app in Accessibility, and that macOS may ask for one more permission for the event tap if it does.
- [ ] **Step 5:** `swift build` (zero warnings), full flagged tests, `INSTALL=0 scripts/build-app.sh` then `codesign --verify`. Launch the built binary from `build/` for 3 s, confirm alive, `pkill -x AltTabGesture`. Do not install.
- [ ] **Step 6:** Commit `feat: arrow keys, scroll blocking, install to /Applications`.
