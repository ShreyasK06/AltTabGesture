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
4. In AltTab, confirm the shortcut is Option + Tab.
5. Optional: "Launch at Login" from the menu bar item.

Rebuilding re-signs the app ad hoc, which changes its signature. macOS may then treat it as a new app,
so you may need to remove and re-grant Accessibility.

## Verifying the trackpad layout

Run `~/Applications/AltTabGesture.app/Contents/MacOS/AltTabGesture --log-touches` and put fingers on the
trackpad. It prints `points=N meanX=...` per frame; check that three fingers read `points=3` and that
swiping right increases `meanX`.

## Troubleshooting

- Option seems stuck: press and release Option once. The app also releases it on quit, SIGTERM/SIGINT,
  sleep, permission loss, and after a 1 second timeout without frames.
- Status says "Needs Accessibility permission": use the menu item to open the settings pane and re-grant.
- Status says trackpad access failed: it retries every 3 seconds (e.g. when a trackpad connects later).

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
