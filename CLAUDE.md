# CLAUDE.md

Project: **FloatKey** — macOS menu-bar utility for keyboard control of floating browser video windows. The authoritative spec is `Mac Window Resizing Shortcuts Spec.docx`. This file distills what every future session must know before writing code.

## Stack

- macOS 14+ (Sonoma), `MACOSX_DEPLOYMENT_TARGET = 14.0` (bumped from spec's 13 because CADisplayLink direct construction is macOS 14+)
- Swift 5 mode (`SWIFT_VERSION = 5.0`) on the installed Xcode/Swift 6 toolchain
- SwiftUI (`MenuBarExtra`) + AppKit interop (`NSWindow`, `NSPanel`)
- Apple frameworks only: `ApplicationServices` (AXUIElement), `CoreGraphics` (CGEvent tap), `QuartzCore` (CADisplayLink), `AppKit`
- No third-party deps

## Bundle and signing

- Bundle ID: `dev.mderaznasr.FloatKey`
- App Sandbox: **disabled** in `FloatKey/FloatKey.entitlements`. AXUIElement does not function in a sandboxed process.
- Hardened runtime: off for now. Revisit before any distribution.
- Ad-hoc code signing (`CODE_SIGN_IDENTITY = "-"`) is enough for local AX permission grant.
- `LSUIElement = YES` in `FloatKey/Info.plist`. Do not set `NSActivationPolicy.prohibited` in code; use the plist key for cross-version reliability.

## Folder structure (spec section 6, do not deviate)

```
FloatKey/
  App/        FloatKeyApp.swift, AppDelegate.swift
  Core/       WindowDetector.swift, MotionEngine.swift, HotkeyListener.swift, OverlayWindow.swift
  UI/         MenuBarView.swift, SettingsView.swift, HUDView.swift
  Model/      AppState.swift, Settings.swift
  Resources/  Assets.xcassets
  Info.plist
  FloatKey.entitlements
FloatKeyTests/
FloatKey.xcodeproj/
```

## Architecture contracts

### State machine

`IDLE → ⌘⇧F → DETECT → M → MOVE` and `→ S → RESIZE`. `ESC` returns to IDLE. `M`/`S` swap directly between MOVE and RESIZE without touching IDLE. RESIZE has two sub-modes toggled by `Tab`: EDGES (default) and SCALE.

### Window detection

- Get frontmost browser PID via `NSWorkspace`
- Enumerate windows with `AXUIElementCopyAttributeValue(app, kAXWindowsAttribute, ...)`
- Filter: not `AXStandardWindow` **OR** size predicate `width < 500 && height < 400`
- Pick smallest by area
- Persist the `AXUIElement` reference for the session
- If the window closes mid-session, AX calls return `kAXErrorInvalidUIElement`. Silently exit to IDLE and remove overlay.

### Motion engine

- Driven by `CADisplayLink`, never `Timer` (Timer fires off the main run loop and produces visible jitter)
- Easing curves picked by Fluidity slider:
  - 0–33% → linear
  - 34–66% → ease-in-out cubic
  - 67–100% → underdamped spring (damping ratio 0.6, clamp overshoot to `NSScreen.visibleFrame`)
- Clamp `currentPos` to the owning screen's `visibleFrame` after every tick before writing to AX
- Size constraints: min 160 x 90 px, max 80% of screen bounds, enforced every resize tick

### Overlay

- Highlight `NSWindow` at level `NSWindow.Level.floating + 1` (not `.floating` alone — that renders behind the video window)
- Color states: blue (DETECT), green (MOVE), amber (RESIZE)

### Settings (4 tabs, `@AppStorage` persisted)

| Setting | Range | Default |
| --- | --- | --- |
| Speed (movement step) | 1–40 px | 8 |
| Fluidity | 0–100% | 70 |
| Hold acceleration | 1–10x | 3 |
| Resize step | 1–30 px | 6 |
| Launch at login | bool | ON |
| Show HUD on detect | bool | ON |

Only `⌘⇧F` is remappable. Mode keys (M, S, ESC, Tab) are fixed.

### Browser priority list

Arc (`company.thebrowser.Browser`), Chrome, Safari, Firefox, Brave, Edge. Drag-reorderable in settings; topmost installed wins. Arc's mini-player has a non-standard subrole, so the size fallback is mandatory.

## Coding rules (held strictly)

1. **Architecture first** — read this file and the spec before any code.
2. **500-line file ceiling** — split before approaching it.
3. **Versioned replacements** — `Foo_v2.swift` until the new version is verified, then swap.
4. **One feature per branch**, branched off `main`. Do not mix scope.
5. **Why-comments only**, no dashes inside comments. Single-line where useful.
6. **Test as you go** — XCTest for pure logic (easing curves, clamping, filter predicates). Integration tests where AX can be wrapped/mocked. Tests land in the same branch as the feature.
7. **Predict 3 failure modes** at the end of each feature in the PR description. Cover null inputs, race conditions, and unhandled async paths.
8. **Self-review** before marking done: circular deps, redundant logic, missing error paths, integration gaps.
9. **Multiple atomic commits per branch** — every commit reverts cleanly on its own.
10. **Status summary** at the end of each session.

## Branch sequence

Each merges to `main` before the next starts.

1. `MDerazNasr/scaffold` (this branch) — xcodeproj, Info.plist, entitlements, folders, CLAUDE.md
2. `MDerazNasr/settings-model` — `Model/Settings.swift`, `Model/AppState.swift` + tests
3. `MDerazNasr/settings-ui` — `UI/SettingsView.swift` four tabs
4. `MDerazNasr/menu-bar-shell` — real `FloatKeyApp.swift`, `AppDelegate.swift`, `MenuBarView.swift`
5. `MDerazNasr/window-detector` — `Core/WindowDetector.swift` + filter tests
6. `MDerazNasr/hotkey-listener` — `Core/HotkeyListener.swift`, CGEvent tap, AX permission prompt
7. `MDerazNasr/overlay-window` — `Core/OverlayWindow.swift`
8. `MDerazNasr/motion-engine` — `Core/MotionEngine.swift` + `Easing.swift` + `SpringPhysics.swift`
9. `MDerazNasr/move-mode` — wire MOVE end-to-end
10. `MDerazNasr/resize-mode` — EDGES + SCALE
11. `MDerazNasr/hud` — `UI/HUDView.swift`

## Build and test commands

```
xcodebuild -scheme FloatKey -configuration Debug -derivedDataPath build build
xcodebuild -scheme FloatKey -configuration Debug -derivedDataPath build test
```

Build artifacts go to `./build/` and are gitignored.

## Critical gotchas to re-read before each branch

1. `CADisplayLink` not `Timer` for the motion engine
2. Overlay window at `NSWindow.Level.floating + 1`, not `.floating`
3. Arc subrole is non-standard, always apply size fallback (`width < 500, height < 400`)
4. Check `kAXErrorInvalidUIElement` on every AX call inside the motion loop
5. App Sandbox must remain disabled
6. `CGEventTapCreate` silently fails without Accessibility permission, prompt the user on first launch
7. Spring physics overshoot must be clamped to `NSScreen.visibleFrame` after every tick
8. macOS full-screen spaces ignore AX position writes, show a HUD warning
