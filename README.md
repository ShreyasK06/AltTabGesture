# AltTabGesture

**Windows-style three-finger window switching for macOS.**

AltTabGesture is a small menu-bar app that turns a three-finger trackpad swipe into a held
<kbd>⌥ Option</kbd> + <kbd>Tab</kbd>, so the [AltTab](https://alt-tab-macos.netlify.app) window switcher can be
driven entirely by gesture, the way a Windows precision touchpad does it.

- Put three fingers down and swipe **right** to move to the next window, **left** to go back.
- Keep swiping to keep stepping through windows.
- Once the switcher is open, swipe **up** or **down** to move between rows (arrow keys).
- While three or more fingers are down, scrolling and page-swipe events are blocked so the window behind
  the switcher does not move.
- **Lift your fingers** to commit the selection.
- A quick three-finger **tap** closes the front window with <kbd>⌘ W</kbd> (see [Three-finger tap closes window](#three-finger-tap-closes-window)).

AltTabGesture does not draw a switcher itself. It only supplies the gesture layer for AltTab.

## How it works

```
trackpad ──▶ MultitouchSupport ──▶ DeviceArbiter ──▶ GestureRecognizer ──▶ ShortcutDriver ──▶ AltTab
 (touches)    (private framework)   (one device)      (3-finger swipes)     (hold ⌥, tap ⇥)   (switcher UI)
```

1. Raw touches come from Apple's private `MultitouchSupport` framework, loaded at runtime.
2. Only one device is listened to at a time, so a Magic Mouse resting under your hand cannot trigger it.
3. A three-finger swipe is recognised from normalised finger positions. Two-finger
   scrolling and brief accidental touches are ignored, and a fourth finger (Mission Control) ends the gesture.
4. Mostly-vertical swipes send <kbd>↑</kbd> / <kbd>↓</kbd> while the switcher is open, that is, after at least
   one horizontal step. Vertical swipes are ignored until the switcher is open, and below `verticalStepThreshold`; they never press
   <kbd>⌥</kbd>.
5. On the first step the app presses <kbd>⌥</kbd>, then taps <kbd>Tab</kbd> (or <kbd>⇧ Tab</kbd> for left).
   Lifting your fingers releases <kbd>⌥</kbd>, which makes AltTab switch.

The held <kbd>⌥</kbd> key is always released on gesture end, quit, `SIGTERM`/`SIGINT`, sleep, disabling the app,
losing Accessibility permission, and via two watchdog timeouts (see [Safety](#safety)).

## Requirements

- A Mac with a trackpad (built-in or Magic Trackpad), running macOS 13 or later
  (developed and tested on macOS 26, Apple silicon)
- [AltTab](https://alt-tab-macos.netlify.app), the window switcher this app drives (installation below)
- The Xcode Command Line Tools, which provide the Swift 6 toolchain (full Xcode is not required)
- Accessibility permission for AltTabGesture, needed to post key events

## Installation

Setting this up takes four steps, in order: install AltTab, install the build tools, build AltTabGesture, then
grant permissions and turn off the macOS gestures that conflict.

### 1. Install AltTab

AltTab is a free, open-source Windows-style window switcher for macOS. AltTabGesture only supplies the gesture, so
AltTab must be installed and running. Follow the installation and setup instructions on the
[AltTab website](https://alt-tab-macos.netlify.app) (source on [GitHub](https://github.com/lwouis/alt-tab-macos)).

Then check that its shortcut is **hold <kbd>⌥ Option</kbd>, press <kbd>Tab</kbd>**, which is what this app
presses. Hold <kbd>⌥ Option</kbd> and tap <kbd>Tab</kbd> on the keyboard: the AltTab switcher should appear, and
releasing <kbd>⌥</kbd> should switch windows. Once that works, the gesture will too.

### 2. Install the Xcode Command Line Tools

AltTabGesture is built from source on your own Mac. If you have not already installed the command line tools:

```sh
xcode-select --install
```

Follow the prompts, then check with `swift --version`. It should report Swift 6 or later.

### 3. Build and install AltTabGesture

```sh
git clone https://github.com/ShreyasK06/AltTabGesture.git
cd AltTabGesture
scripts/build-app.sh
```

The script builds a release binary, assembles `build/AltTabGesture.app`, signs it ad hoc, and copies it to
`/Applications/AltTabGesture.app`, quitting a running copy first. Because you build it yourself, macOS shows no
"unidentified developer" warning. To build and sign `build/AltTabGesture.app` without installing, run
`INSTALL=0 scripts/build-app.sh`.

### 4. Set up AltTabGesture

1. **Launch it:** `open /Applications/AltTabGesture.app`, or open it from Applications. A hand icon appears in
   the menu bar and the app has no Dock icon.
2. **Grant Accessibility** when prompted, or use the menu item *Grant Accessibility Permission…* and enable
   AltTabGesture under System Settings → Privacy & Security → Accessibility. If it is already in the list but the
   menu still says *Needs Accessibility permission*, select it, click **−**, then add it again with **+**.
3. **Turn off the macOS gestures that conflict**:
   - System Settings → Trackpad → More Gestures: set *Swipe between full-screen apps*, *Mission Control* and
     *App Exposé* to off or to four fingers.
   - System Settings → Accessibility → Pointer Control → Trackpad Options: turn off three-finger drag.
   - System Settings → Trackpad → Point & Click: turn off three-finger *Look up & data detectors*.
4. **Try it:** click the hand icon and check that the top line says **Active**. Put three fingers on the
   trackpad and swipe right. AltTab opens and moves to the next window; lift your fingers to switch.
5. Optional: choose *Launch at Login* from the menu-bar item.

> **Keeping the permission across rebuilds.** By default the app is signed ad hoc, which gives every build a new
> identity, so macOS may treat a rebuilt app as a new program and you would have to remove and re-add it in
> Accessibility each time. To avoid that, run `scripts/make-signing-identity.sh` once before building. It creates
> a local self-signed code-signing certificate named "AltTabGesture Local Signing" in your login keychain
> (macOS asks for your password to trust it), and `scripts/build-app.sh` then signs every build with it, so the
> app keeps its identity and its Accessibility permission. Switching from ad-hoc to this certificate changes the
> identity once, so re-add the app in Accessibility one last time. To remove the certificate, delete it in
> Keychain Access. You can also set `SIGN_IDENTITY` to use a different identity.
>
> Blocking scroll events uses an event tap; if macOS asks for one more permission for it, grant it. Without it
> the app still works, but scrolling behind the switcher is not blocked.

### Upgrading from an earlier install

Earlier versions installed to `~/Applications`. To move to `/Applications`: turn off *Launch at Login* in the old
copy, quit it, delete `~/Applications/AltTabGesture.app`, remove its entry from Accessibility, and add
`/Applications/AltTabGesture.app`.

## Menu

| Item | What it does |
| --- | --- |
| Status line | Active, Disabled, *Needs Accessibility permission*, or a trackpad error |
| Enabled | Turns the gesture on or off (remembered between launches) |
| Three-finger tap closes window (⌘W) | Turns the tap-to-close gesture on or off (on by default, remembered between launches) |
| Launch at Login | Registers the app as a login item (works from the installed `.app`) |
| Grant Accessibility Permission… | Opens the Accessibility settings pane (hidden once granted) |
| Open Trackpad Settings | Opens System Settings → Trackpad so you can turn off conflicting gestures |
| Quit | Releases <kbd>⌥</kbd> and exits |

## Configuration

Defaults work for most trackpads. To tune, set values with `defaults`, then relaunch the app. Missing,
invalid or non-positive values fall back to the defaults.

```sh
defaults write com.local.alttabgesture stepThreshold -float 0.06      # travel per step (default 0.08)
defaults write com.local.alttabgesture settleFrames -int 3            # frames of 3 fingers before a swipe starts
defaults write com.local.alttabgesture verticalStepThreshold -float 0.15  # travel per up/down step (default 0.12)
defaults write com.local.alttabgesture invertVertical -bool true      # swap up and down
defaults write com.local.alttabgesture invertDirection -bool true     # flip swipe direction
defaults write com.local.alttabgesture inactivityTimeout -float 10    # seconds without steps before release
defaults write com.local.alttabgesture frameSilenceTimeout -float 2   # seconds without touch frames before release
defaults write com.local.alttabgesture dipGraceTime -float 0.12        # seconds a drop to 1-2 fingers is tolerated mid-swipe
defaults write com.local.alttabgesture reversalFactor -float 1.25      # reversal needs this many steps of travel back (>= 1)
defaults write com.local.alttabgesture maxStepsPerFrame -int 3          # most steps one frame may emit during fast motion (1-10)
```

To remove a setting: `defaults delete com.local.alttabgesture stepThreshold`.

## Diagnostic log

The app keeps the last few thousand touch frames and decisions in memory (about the last minute of activity). If a
gesture misbehaves, choose *Save Diagnostic Log…* from the menu right afterwards, before doing anything else, so the
relevant events are still in the buffer. The log is written to
`~/Library/Logs/AltTabGesture/touch-log-YYYYMMDD-HHMMSS.txt` (readable only by you) and revealed in Finder.

It contains a header (app and macOS version, the settings in effect), then one line per entry: touch frames
(finger count and mean position only), the gesture events the recognizer produced, and the keys this app posted
(Option down/up, Tab, Shift-Tab, arrows, Command+W), plus releases, restarts and permission changes.

Privacy: nothing you type is recorded, and no per-finger data or window contents are captured. Nothing is sent
anywhere; the log stays on your Mac until you share it.

## Three-finger tap closes window

A quick three-finger tap sends <kbd>⌘ Command</kbd> + <kbd>W</kbd>, which closes the front window or tab. Apps
still ask about unsaved changes as they would for the keyboard shortcut, so nothing is closed without the app's own
confirmation.

- **Detection:** a quick three-finger touch and lift, with little finger movement. A tap is not recognised within 0.4 s
  after a swipe or a four-finger gesture, and a swipe never counts as a tap. The tap is only reported once every
  finger has left the pad, and the whole touch must be short, so fingers resting on the pad prevent taps by design.
- The status line shows *Sent ⌘W* for a few seconds afterwards.
- It is on by default. To turn it off, uncheck *Three-finger tap closes window (⌘W)* in the menu, or run
  `defaults write com.local.alttabgesture tapCloseWindow -bool false` and relaunch the app.
- Tuning (then relaunch): `tapMaxDuration` is the longest touch that still counts as a tap (default 0.30 s) and
  `tapMaxTravel` is the largest finger drift allowed (default 0.03 of the trackpad); `tapEpisodeMax` is the longest
  whole touch, first finger down to last finger up, that can be a tap (default 0.50 s).
- Caveat: a three-finger physical click (press) is also short and still, so it can read as a tap. If a tap misfires or
  does not fire, run the app with `--log-touches` to see the finger counts and timing.
- macOS's own three-finger tap (*Look up & data detectors*) must stay off, as in the installation steps.

## Verifying your trackpad

Because the touch data comes from a private framework, it is worth checking once on your machine:

```sh
/Applications/AltTabGesture.app/Contents/MacOS/AltTabGesture --log-touches
```

Put fingers on the trackpad. It prints `points=N meanX=…` for every frame. Three fingers should read
`points=3`, and swiping right should make `meanX` increase. Press <kbd>Ctrl</kbd>+<kbd>C</kbd> to stop.

## Scroll blocking

While three or more fingers touch the trackpad, and for 0.5 s afterwards, scroll-wheel and swipe events are
discarded by an event tap. A scroll that was swallowed is followed through its momentum phase, so inertia after you
lift your fingers does not scroll the window either; this stops when momentum ends, when a new scroll begins, or
after 3 s at most. At any other time nothing is touched, so two-finger scrolling is
unaffected. The tap fails open: if it cannot be created, is disabled by the system, or the app is disabled, lacks
permission, sleeps or quits, events pass through unchanged.

## Safety

Holding a modifier key on someone's behalf is risky, so the app is built to never leave it down:

- It releases <kbd>⌥</kbd> when the gesture ends, on quit, on `SIGTERM`/`SIGINT`, on sleep, when disabled, and
  when Accessibility permission is lost.
- Key presses are blocked without Accessibility permission, but a release is **always** sent.
- Watchdogs, checked every second: **2 s** without touch frames during a swipe, and **10 s** without a step.
- The app restarts its touch source after wake and when a trackpad or mouse is connected or removed.

- The scroll tap runs on the app's main thread, so if the app hangs, scrolling and swipes system-wide stall until
  macOS disables the tap (a few seconds) and then recover.

If the app is force-quit, crashes, or its main thread hangs while <kbd>⌥</kbd> is held, macOS cannot be told
to release it: press and release the physical <kbd>⌥ Option</kbd> key once.

## Troubleshooting

| Symptom | What to try |
| --- | --- |
| Nothing happens | Check the status line; grant Accessibility; make sure AltTab uses ⌥ Tab; run `--log-touches` |
| macOS switches Spaces or opens Mission Control instead | Turn off the conflicting three-finger gestures (see Installation, step 3) |
| Switcher commits after your fingers rest about 2 s | Frames may stop while fingers are perfectly still; raise `frameSilenceTimeout` |
| Swipes feel too sensitive or too sluggish | Lower or raise `stepThreshold` |
| A direction change mid-swipe is ignored or fires by accident | Ignored: lower `reversalFactor` (default 1.25, minimum 1). Fires when fingers merely relax: raise it. If the swipe ends when you change direction, raise `dipGraceTime` (default 0.12 s) |
| Left and right are reversed | Set `invertDirection` to `true` |
| Up and down are reversed | Set `invertVertical` to `true` (check with `--log-touches`) |
| *Needs Accessibility permission* after a rebuild | Remove AltTabGesture from the Accessibility list and add it again |
| Trackpad access failed | The app retries every 3 s, for example when a trackpad connects later |
| ⌥ seems stuck | Press and release the physical Option key |

## Project layout

```
Sources/
  AltTabGestureCore/      Pure, unit-tested logic (no AppKit, no private APIs)
    Types.swift             TouchFrame, GestureEvent, TouchSource and KeyPoster protocols
    GestureConfig.swift     Tunables and UserDefaults parsing
    DeviceArbiter.swift     Chooses the single active touch device
    GestureRecognizer.swift Three-finger swipe state machine
    ScrollSuppressionGate.swift  Decides when scroll events are swallowed
    ScrollSwallowTracker.swift    Keeps swallowing a scroll through its momentum phase
    ShortcutDriver.swift    Arms, holds and releases ⌥, taps Tab and arrows, runs the watchdogs
    PermissionGatedKeyPoster.swift  Blocks presses without permission, never blocks a release
  AltTabGesture/          macOS-specific shell
    MultitouchTouchSource.swift   The only file that touches the private framework
    CGEventKeyPoster.swift        Posts key events with CGEvent
    ScrollSuppressor.swift        Event tap that swallows scroll/swipe events while the gate says so
    AppDelegate.swift, main.swift Menu-bar app, wiring, signals, sleep/wake handling
Tests/AltTabGestureCoreTests/     Swift Testing suites for the Core target
Resources/Info.plist              Bundle metadata (menu-bar app, no Dock icon)
scripts/build-app.sh              Builds, signs and installs the .app (INSTALL=0 skips install)
docs/superpowers/                 Design spec and implementation plan
```

## Development

Build and run from source:

```sh
swift build
swift run AltTabGesture
```

With only the Command Line Tools installed, tests need the framework paths passed explicitly:

```sh
F=/Library/Developer/CommandLineTools/Library/Developer/Frameworks
L=/Library/Developer/CommandLineTools/Library/Developer/usr/lib
swift test -Xswiftc -F$F -Xlinker -F$F -Xlinker -rpath -Xlinker $F -Xlinker -rpath -Xlinker $L
```

The design and the reasoning behind it are in
[`docs/superpowers/specs/2026-11-29-alttab-gesture-design.md`](docs/superpowers/specs/2026-11-29-alttab-gesture-design.md).

## Limitations

- **Private API.** `MultitouchSupport` is undocumented and may change or break in any macOS release. The app
  is therefore not suitable for the Mac App Store.
- **One device at a time.** The first device to report touches wins until it goes idle.
- **Windows, not apps.** Window switching itself is done by AltTab. Without AltTab, <kbd>⌥ Tab</kbd> does
  nothing useful.
- **Ad-hoc signing.** The app is not notarised and is intended to be built locally.

## Acknowledgements

Built to complement [AltTab](https://alt-tab-macos.netlify.app). Trackpad access follows the approach used by
long-standing tools such as Jitouch and MiddleClick.

## License

[MIT](LICENSE) © 2026 Shreyas Kakkar
