# AltTabGesture Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A menu-bar macOS app that turns a three-finger horizontal trackpad swipe into held-Option + Tab / Shift+Tab presses so the user's installed AltTab app cycles windows Windows-style.

**Architecture:** `AltTabGestureCore` (pure Swift library: shared types, `GestureRecognizer`, `ShortcutDriver`, config) is unit-tested with synthetic input. The `AltTabGesture` executable holds everything that touches the OS: the private-framework `TouchSource`, the `CGEvent` key poster, and the AppKit menu-bar shell. Core knows nothing about private APIs, so the trackpad layer is swappable.

**Tech Stack:** Swift 6.3 (Command Line Tools only, no Xcode installed), SwiftPM, AppKit, CoreGraphics `CGEvent`, `SMAppService`, private `MultitouchSupport.framework` loaded with `dlopen`/`dlsym`, Swift Testing for unit tests. Target macOS 26 / arm64.

**Spec:** `docs/superpowers/specs/2026-11-29-alttab-gesture-design.md`

## Global Constraints

- No third-party dependencies.
- Menu-bar only app (`LSUIElement` = true), no Dock icon.
- Modifier defaults to Option (AltTab's shortcut is Option+Tab, confirmed by the user). Swipe right = Tab (next), swipe left = Shift+Tab (previous).
- The held modifier must always be released: on gesture end, quit, system sleep, disable toggle, touch-stream loss, and inactivity timeout.
- All private API access lives in exactly one file (`MultitouchTouchSource.swift`).
- Needs Accessibility permission to post key events; no events are posted without it.
- No `xcodebuild`: build with `swift build`, package the `.app` with a shell script.
- Commit messages end with the line `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`.

## Review Focus

1. Three fingers becoming four (macOS Mission Control gesture): session ends, no step emitted.
2. A brief accidental third-finger touch or normal two-finger scrolling: never starts a session or presses a key.
3. Three-finger movement that is mostly vertical: no steps.
4. Accessibility permission missing or revoked: no keys posted, the user is told, nothing stuck.
5. Touch stream stops mid-session (sleep, device change, disable toggle, hang): Option is released.

## File Structure

```
AltTabGesture/
  Package.swift
  Sources/AltTabGestureCore/
    Types.swift                 shared types and protocols (Task 0)
    GestureConfig.swift         tunables with defaults (Task 0)
    GestureRecognizer.swift     Task 1
    ShortcutDriver.swift        Task 3
  Sources/AltTabGesture/
    MultitouchTouchSource.swift Task 2 (only private-API file)
    CGEventKeyPoster.swift      Task 3
    AppDelegate.swift, main.swift   Task 4
  Tests/AltTabGestureCoreTests/
    GestureRecognizerTests.swift    Task 1
    ShortcutDriverTests.swift       Task 3
  scripts/build-app.sh, Resources/Info.plist   Task 5
```

## Task 0: Scaffold and shared interfaces (do first, alone)

**Files:**
- Create: `Package.swift`, `Sources/AltTabGestureCore/Types.swift`, `Sources/AltTabGestureCore/GestureConfig.swift`, `Sources/AltTabGesture/main.swift` (placeholder printing "AltTabGesture"), `Tests/AltTabGestureCoreTests/SmokeTests.swift`, `.gitignore` (`.build/`, `*.app`)

**Interfaces:**
- Produces (exact, all `public`):
  - `struct TouchPoint: Equatable, Sendable { let id: Int; let x: Float; let y: Float }`, x and y normalized 0...1, x grows rightward.
  - `struct TouchFrame: Equatable, Sendable { let timestamp: TimeInterval; let points: [TouchPoint] }`
  - `enum Direction: Sendable { case next, previous }`
  - `enum GestureEvent: Equatable, Sendable { case began, step(Direction), ended }`
  - `protocol TouchSource: AnyObject { var onFrame: ((TouchFrame) -> Void)? { get set }; func start() throws; func stop() }`
  - `protocol KeyPoster: AnyObject { func setModifier(down: Bool); func tapTab(shift: Bool) }`
  - `struct GestureConfig: Sendable` with defaults: `stepThreshold: Float = 0.08` (normalized horizontal travel per step), `settleFrames: Int = 3` (consecutive 3-finger frames before `.began`), `verticalRatio: Float = 1.0` (a step requires `|dx| > verticalRatio * |dy|`), `invertDirection: Bool = false`, `inactivityTimeout: TimeInterval = 10`.

- [ ] **Step 1:** `git init`; write `Package.swift` with targets `AltTabGestureCore` (library), `AltTabGesture` (executable, depends on Core), `AltTabGestureCoreTests` (test target), swift-tools-version 6.0, platform `.macOS(.v13)`.
- [ ] **Step 2:** Write the types exactly as listed above.
- [ ] **Step 3:** Write `SmokeTests.swift` with one Swift Testing test `@Test func configDefaults()` asserting `GestureConfig().stepThreshold == 0.08` and `settleFrames == 3`.
- [ ] **Step 4:** Run `swift build && swift test`. Expected: builds, 1 test passes. If Swift Testing isn't usable under Command Line Tools, switch the test files to XCTest and note it in the plan.
- [ ] **Step 5:** Commit `chore: scaffold package and shared interfaces`.

## Task 1: GestureRecognizer (parallel with Tasks 2, 3)

**Files:**
- Create: `Sources/AltTabGestureCore/GestureRecognizer.swift`
- Test: `Tests/AltTabGestureCoreTests/GestureRecognizerTests.swift`

**Interfaces:**
- Consumes: `TouchFrame`, `GestureEvent`, `GestureConfig` from Task 0.
- Produces: `public final class GestureRecognizer { public init(config: GestureConfig = .init()); public func process(_ frame: TouchFrame) -> [GestureEvent]; public func reset() -> [GestureEvent] }`. `reset()` returns `[.ended]` if a session was active, else `[]`, and clears state.

Behavior: a session starts (`.began`) once exactly 3 points have been present for `settleFrames` consecutive frames; the anchor is the mean x and mean y at that moment. Each frame in a session, if `|meanX − anchorX| ≥ stepThreshold` and `|dx| > verticalRatio·|dy|`, emit `.step(.next)` for rightward travel or `.step(.previous)` for leftward (swapped when `invertDirection`), then move the anchor to the current mean, so continued swiping keeps stepping. Any frame whose point count is not 3 ends the session (`.ended`) and resets the settle counter.

- [ ] **Step 1: Write failing tests** (helper builds frames of N points at a given mean x/y), each asserting the exact event list:
  - `rightSwipeEmitsBeganThenNext`: 3 settle frames, then x drifts +0.09 → `[.began]` on the 3rd frame, `[.step(.next)]` later.
  - `leftSwipeEmitsPrevious`.
  - `continuedSwipeEmitsMultipleSteps`: +0.09 twice → two `.next`.
  - `liftingAFingerEnds`: 3 → 2 points emits `[.ended]`.
  - `fourFingersEndsWithoutStep` (Review Focus 1): 3 → 4 points emits `[.ended]`, never a step.
  - `twoFingerScrollNeverBegins` (Review Focus 2): 100 frames of 2 points emits nothing.
  - `briefThirdTouchIgnored` (Review Focus 2): 3 points for `settleFrames − 1` frames then 2 → no events at all.
  - `verticalDominantMovementIgnored` (Review Focus 3): dy = 0.3, dx = 0.1 → no steps.
  - `invertDirectionSwapsSteps`.
  - `resetEndsActiveSession`.
- [ ] **Step 2:** Run `swift test --filter GestureRecognizerTests`. Expected: FAIL (type not defined).
- [ ] **Step 3:** Implement `GestureRecognizer` per the behavior above (small state machine: settle counter, active flag, anchor).
- [ ] **Step 4:** Run the same command. Expected: all pass.
- [ ] **Step 5:** Commit `feat: gesture recognizer`.

## Task 2: MultitouchTouchSource (parallel)

**Files:**
- Create: `Sources/AltTabGesture/MultitouchTouchSource.swift`

**Interfaces:**
- Consumes: `TouchSource`, `TouchFrame`, `TouchPoint`.
- Produces: `final class MultitouchTouchSource: TouchSource`, plus a `static func isAvailable() -> Bool` and a `TouchSourceError` thrown by `start()` when the framework or symbols can't be loaded.

Approach: `dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport")`, `dlsym` for `MTDeviceCreateList`, `MTRegisterContactFrameCallback`, `MTUnregisterContactFrameCallback`, `MTDeviceStart`, `MTDeviceStop`. Register the callback on every device in the list. The C callback is `@convention(c)` and can't capture, so route through one global/static reference to the active instance, guarded for Swift 6 concurrency (hop frames to the main queue before calling `onFrame`). Map the private touch struct's normalized position and identifier to `TouchPoint`; use the community-documented `MTTouch` layout and confirm it by logging.

- [ ] **Step 1:** Implement the class. `stop()` unregisters callbacks, stops devices, and emits one final empty `TouchFrame` so downstream state resets.
- [ ] **Step 2:** `swift build`. Expected: compiles.
- [ ] **Step 3 (manual check):** Temporarily wire a debug flag in `main.swift` (`--log-touches`) that prints `points.count` and mean x. Run `swift run AltTabGesture --log-touches`, touch with 1, 2, 3 fingers and swipe right. Expected: counts match the fingers on the pad and mean x increases when swiping right. If x decreases or the count is wrong, fix the struct layout or flip the mapping here, not in Core.
- [ ] **Step 4:** Commit `feat: multitouch touch source`.

## Task 3: ShortcutDriver and CGEventKeyPoster (parallel)

**Files:**
- Create: `Sources/AltTabGestureCore/ShortcutDriver.swift`, `Sources/AltTabGesture/CGEventKeyPoster.swift`
- Test: `Tests/AltTabGestureCoreTests/ShortcutDriverTests.swift`

**Interfaces:**
- Consumes: `GestureEvent`, `Direction`, `KeyPoster`, `GestureConfig.inactivityTimeout`.
- Produces: `public final class ShortcutDriver { public init(poster: KeyPoster, config: GestureConfig = .init()); public func handle(_ event: GestureEvent, now: TimeInterval); public func checkTimeout(now: TimeInterval); public func forceRelease() }`, and `final class CGEventKeyPoster: KeyPoster` with `static func hasAccessibilityPermission(prompt: Bool) -> Bool`.

Behavior: `.began` → `setModifier(down: true)`; `.step(.next)` → `tapTab(shift: false)`; `.step(.previous)` → `tapTab(shift: true)`; `.ended` → `setModifier(down: false)`. Track held state so `setModifier(down: false)` is only sent when held, and ignore steps when not held. `checkTimeout` releases if held and `now − lastActivity > inactivityTimeout`. `forceRelease` releases if held.

- [ ] **Step 1: Write failing tests** with a `FakePoster` recording calls: `beganThenStepsThenEndedSequence`, `previousUsesShift`, `stepWithoutBeganPostsNothing`, `endedWithoutBeganPostsNothing`, `forceReleaseReleasesOnce`, `timeoutReleasesAfterInactivity` and `activityResetsTimeout` (Review Focus 5).
- [ ] **Step 2:** `swift test --filter ShortcutDriverTests`. Expected: FAIL.
- [ ] **Step 3:** Implement `ShortcutDriver`.
- [ ] **Step 4:** Run tests. Expected: pass.
- [ ] **Step 5:** Implement `CGEventKeyPoster`: option modifier via a `flagsChanged`-style `CGEvent` with `.maskAlternate` (key code 58), Tab is key code 48 posted with `.maskAlternate` (plus `.maskShift` when `shift`) at `.cghidEventTap`. `hasAccessibilityPermission(prompt:)` uses `AXIsProcessTrustedWithOptions`. When permission is missing, posting does nothing (Review Focus 4). `swift build` must pass.
- [ ] **Step 6:** Commit `feat: shortcut driver and key poster`.

## Task 4: App shell and integration (after Tasks 1–3)

**Files:**
- Create: `Sources/AltTabGesture/AppDelegate.swift`; Modify: `Sources/AltTabGesture/main.swift`

**Interfaces:**
- Consumes: everything above.
- Produces: the runnable app.

Behavior: `NSStatusItem` menu with: status line (Active / Disabled / "Needs Accessibility permission"), Enable toggle, Launch at Login (via `SMAppService.mainApp`), "Open Trackpad Settings" (reminder to disable macOS three-finger swipes), Quit. Wiring: `MultitouchTouchSource.onFrame` → `GestureRecognizer.process` → `ShortcutDriver.handle`. A 1-second timer calls `checkTimeout`. `NSWorkspace.willSleepNotification`, `applicationWillTerminate`, and disabling all call `recognizer.reset()` and `driver.forceRelease()`. Enable state persists in `UserDefaults`. If permission is missing at launch or lost later, show the prompt/status, disable the driver, and re-check when the app becomes active.

- [ ] **Step 1:** Implement the wiring above.
- [ ] **Step 2:** `swift build`. Expected: compiles.
- [ ] **Step 3 (manual, with AltTab running):** `swift run AltTabGesture`, grant Accessibility. Verify: right swipe opens AltTab and advances; continued swipes keep advancing; left swipe goes back; lifting fingers selects the window; toggling Disable mid-swipe releases Option (AltTab closes); no stuck Option after Quit.
- [ ] **Step 4:** Commit `feat: menu-bar shell and wiring`.

## Task 5: Packaging, hardening, review

**Files:**
- Create: `scripts/build-app.sh`, `Resources/Info.plist` (`LSUIElement` true, bundle id `com.local.alttabgesture`, `CFBundleExecutable AltTabGesture`), `README.md` (setup steps)

- [ ] **Step 1:** `build-app.sh` runs `swift build -c release`, assembles `build/AltTabGesture.app`, ad-hoc signs with `codesign --force --sign -`, and copies to `~/Applications`. Note in the README that rebuilding changes the signature and may require re-granting Accessibility.
- [ ] **Step 2:** Run the script, launch the `.app`, repeat the Task 4 manual checks from the bundle. Verify the Launch at Login toggle.
- [ ] **Step 3:** Tune `stepThreshold` and `settleFrames` by feel if needed; update defaults and the Task 0 smoke test.
- [ ] **Step 4:** Run `swift test`. Expected: all tests pass.
- [ ] **Step 5:** Dispatch a fresh reviewer over the whole branch against the spec and Review Focus; fix real findings.
- [ ] **Step 6:** Commit `feat: app bundle packaging and docs`.

## Parallelism for the multi-agent run

Task 0 runs alone and lands the interfaces. Tasks 1, 2 and 3 touch disjoint files and run in parallel, each with its own reviewer. Task 4 starts once all three merge. Task 5 follows and ends with the whole-branch review.
