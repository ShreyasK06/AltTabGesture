# AltTabGesture

Menu-bar macOS app that turns a three-finger trackpad swipe into held Option + Tab, so the
[AltTab](https://alt-tab-macos.netlify.app) app switcher can be driven by gesture. Swipe left/right
to step through windows; lifting your fingers releases Option and commits the selection.

## Setup

1. Build and install: `scripts/build-app.sh`. This produces `build/AltTabGesture.app`, ad-hoc signs it,
   and copies it to `~/Applications/AltTabGesture.app`.
2. Launch it. On first launch macOS prompts for Accessibility; otherwise use the menu item
   "Grant Accessibility Permission…" and enable AltTabGesture in
   System Settings > Privacy & Security > Accessibility.
3. Turn off macOS three-finger swipe gestures: System Settings > Trackpad > More Gestures
   (set Swipe between full-screen apps / Mission Control / App Exposé to off or four fingers).
   Also turn off three-finger drag (System Settings > Accessibility > Pointer Control > Trackpad Options >
   "Use trackpad for dragging" with three-finger drag) and the three-finger tap Look Up & data detectors
   (System Settings > Trackpad > Point & Click), since they conflict with this gesture.
4. In AltTab, confirm the shortcut is Option + Tab.
5. Optional: "Launch at Login" from the menu bar item.

Rebuilding re-signs the app ad hoc, which changes its signature. macOS may then treat it as a new app,
so you may need to remove and re-grant Accessibility.

## Verifying the trackpad layout

Run `~/Applications/AltTabGesture.app/Contents/MacOS/AltTabGesture --log-touches` and put fingers on the
trackpad. It prints `points=N meanX=...` per frame; check that three fingers read `points=3` and that
swiping right increases `meanX`.

## Troubleshooting

- Option seems stuck: press and release the physical Option key once. The app releases it on quit,
  SIGTERM/SIGINT, sleep, permission loss, and via two timeouts (checked once per second): a 2 second
  frame-silence timeout (no touch frames while a swipe is in progress) and a 10 second inactivity
  timeout (no steps). If the app is force-quit, crashes, or the main thread hangs while Option is held,
  Option can stay stuck: press and release the physical Option key once.
- Switcher commits when your fingers rest for about 2 seconds: the touch source may not send frames
  while fingers are perfectly still. Raise `frameSilenceTimeout` (see Configuration).
- After wake or when a trackpad/mouse connects or disconnects, the app restarts its touch source
  automatically (within a few seconds).
- Status says "Needs Accessibility permission": use the menu item to open the settings pane and re-grant.
- Status says trackpad access failed: it retries every 3 seconds (e.g. when a trackpad connects later).

## Configuration

Optional tuning via `defaults`; relaunch the app after changing a value. Missing, invalid or
non-positive values fall back to the defaults.

```
defaults write com.local.alttabgesture stepThreshold -float 0.06      # travel per step (default 0.08)
defaults write com.local.alttabgesture settleFrames -int 3            # frames before a swipe starts
defaults write com.local.alttabgesture invertDirection -bool true     # flip swipe direction
defaults write com.local.alttabgesture inactivityTimeout -float 10    # seconds without steps
defaults write com.local.alttabgesture frameSilenceTimeout -float 2   # seconds without touch frames
```

Only one touch device is used at a time (the first to report touches), so a resting Magic Mouse
does not trigger the gesture.

## Caveat

Touch input comes from the private `MultitouchSupport` framework, loaded at runtime. It is undocumented
and may change or break in any macOS release.

## Development

Tests need the Command Line Tools framework paths:

```
F=/Library/Developer/CommandLineTools/Library/Developer/Frameworks
L=/Library/Developer/CommandLineTools/Library/Developer/usr/lib
swift test -Xswiftc -F$F -Xlinker -F$F -Xlinker -rpath -Xlinker $F -Xlinker -rpath -Xlinker $L
```
