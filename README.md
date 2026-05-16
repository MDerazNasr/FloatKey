# FloatKey

Keyboard control for browser Picture-in-Picture windows on macOS. Detect the floating video with a hotkey, then move, resize, seek, and play/pause without touching the mouse.

## Why

Browser PiP windows are useful but have no keyboard interface. You have to grab them with the mouse to move or resize them, and the playback controls only respond to clicks. FloatKey wires those windows into the keyboard so you can park the PiP exactly where you want it and scrub through video while typing somewhere else.

## Features

- **Detect** any floating browser window with `Cmd+Shift+F`.
- **Move** with arrows. Tap nudges by a small step; hold streams at full speed.
- **Resize** by dragging the window's far corner with arrows. The anchor flips automatically based on which screen edge the window is closest to, so the keys always feel natural.
- **Media controls** without leaving your current app: `J` skips back 10s, `L` skips forward 10s, `K` toggles play/pause.
- **Live outline** follows the window even when you drag it with the mouse.
- **Multi-browser**: tries every supported browser in priority order until one yields a PiP. Supports Arc, Chrome, Safari, Firefox, Brave, Edge, and Helium out of the box.
- **Optional Dock icon**, default on. Menu bar item is always there.

## Requirements

- macOS 14 (Sonoma) or later.
- Accessibility permission (granted once at first launch).

## Install

### From a built `.app`

1. Download or build `FloatKey.app`.
2. Drag it to `/Applications/`.
3. Launch it once. Grant Accessibility when prompted.
4. Optional: open **Settings -> Controls -> App** and toggle **Launch at login**.

### Build from source

```sh
git clone https://github.com/MDerazNasr/FloatKey.git
cd FloatKey
xcodebuild -scheme FloatKey -configuration Release -derivedDataPath build build
cp -R build/Build/Products/Release/FloatKey.app /Applications/
open /Applications/FloatKey.app
```

You need Xcode 15 or later installed. No third-party dependencies; the project uses Apple frameworks only.

## Usage

Press `Cmd+Shift+F` while the floating window is visible. A colored outline appears around the detected window, with a transient HUD showing the active mode.

### Keyboard reference

| Key | Mode | Action |
| --- | --- | --- |
| `Cmd+Shift+F` | Global | Detect floating window |
| `M` | Detect / Resize | Enter Move mode |
| `S` | Detect / Move | Enter Resize / Control mode |
| `R` | Resize / Control | Reset to detected size |
| `J` | Detect / Move / Resize | Skip back 10 seconds |
| `K` | Detect / Move / Resize | Play / pause |
| `L` | Detect / Move / Resize | Skip forward 10 seconds |
| Arrows (tap) | Move | Nudge by speed step |
| Arrows (hold) | Move | Stream at full speed |
| Arrows | Resize / Control | Drag the far corner |
| `Esc` | Any active mode | Return to idle |
| `Cmd+,` | Global | Open settings |
| `Cmd+Q` | Global | Quit FloatKey |

Mode keys only fire while a window is detected, so typing in other apps is undisturbed.

### Settings

Four tabs (`Cmd+,` or menu bar item):

- **Controls**: speed, fluidity, hold acceleration, resize step, Dock-icon toggle, launch-at-login, HUD-on-detect.
- **Shortcuts**: the full keymap. Only the detect hotkey is remappable; mode keys are fixed.
- **Browsers**: drag to reorder priority. The topmost installed browser is tried first.
- **About**: version, live Accessibility status with a deep link into System Settings.

## How it works

- `Core/WindowDetector` enumerates each running supported browser's AX windows and picks the smallest one whose subrole is non-standard, size is small, or title contains a PiP hint.
- `Core/HotkeyListener` runs a session-level `CGEventTap` that consumes mode keys while a window is detected.
- `Core/OverlayWindow` is a transparent `NSWindow` at `floating + 1` that strokes the window's frame. A `CADisplayLink` polls AX position+size each frame so the outline tracks the live window.
- `Core/MotionEngine` ticks via `NSScreen.displayLink` and emits a per-frame delta. Move mode applies it as a position write; resize anchors to the nearest screen edge.
- `Core/MediaControls` posts `J`/`K`/`L` keystrokes to the target browser's process via `CGEvent.postToPid`, hitting the underlying HTML5 video player without stealing keyboard focus.

## Permissions

- **Accessibility** is required. AX wouldn't work in a sandboxed process, so the app sandbox is disabled in `FloatKey.entitlements`. There is no network entitlement, no hardened runtime exception, no other capabilities.
- macOS keys Accessibility trust to the binary's code signature. Re-building from source produces a new ad-hoc signature each time, so the AX entry from a prior build is invalidated. The easiest workaround is to install once to `/Applications/` and grant there; subsequent in-place rebuilds will need to be re-granted.

## Project layout

```
FloatKey/
  App/        FloatKeyApp.swift, AppDelegate.swift
  Core/       WindowDetector, HotkeyListener, OverlayWindow,
              MotionEngine, Easing, SpringPhysics, MediaControls
  UI/         MenuBarView, SettingsView, ControlsTab, ShortcutsTab,
              BrowsersTab, AboutTab, HotkeyRecorder, HUDView
  Model/      AppState, Settings
  Resources/  icon.icns, icon.png
  Info.plist
  FloatKey.entitlements
FloatKeyTests/   XCTest unit tests
FloatKey.xcodeproj/
scripts/         icon generator
```

No file is allowed to exceed 500 lines.

## Tests

```sh
xcodebuild -scheme FloatKey -configuration Debug -derivedDataPath build test
```

Covers the state machine, settings defaults / clamps, the window-detector filter and picker, and the easing / spring / screen-clamp helpers.

## Adding a browser

1. Find the bundle ID (`mdls -name kMDItemCFBundleIdentifier /Applications/Foo.app`).
2. Append it to `Settings.Defaults.browserPriority`.
3. Add a display name in `BrowserCatalog.name(for:)`.
4. Add the same bundle ID to the expected list in `SettingsTests`.

`AppDelegate.migrateBrowserPriority` appends new entries to existing installs so users don't need to reset their priority list.

## Regenerating the icon

The icon is a Python-generated `1024x1024` PNG sliced into the iconset by `sips` and packed by `iconutil`. To tweak colors or letter:

```sh
python3 scripts/make_icon.py
cd FloatKey/Resources
mkdir -p icon.iconset
sips -z 16 16   icon.png --out icon.iconset/icon_16x16.png
sips -z 32 32   icon.png --out icon.iconset/icon_16x16@2x.png
sips -z 32 32   icon.png --out icon.iconset/icon_32x32.png
sips -z 64 64   icon.png --out icon.iconset/icon_32x32@2x.png
sips -z 128 128 icon.png --out icon.iconset/icon_128x128.png
sips -z 256 256 icon.png --out icon.iconset/icon_128x128@2x.png
sips -z 256 256 icon.png --out icon.iconset/icon_256x256.png
sips -z 512 512 icon.png --out icon.iconset/icon_256x256@2x.png
sips -z 512 512 icon.png --out icon.iconset/icon_512x512.png
cp icon.png icon.iconset/icon_512x512@2x.png
iconutil -c icns icon.iconset -o icon.icns
rm -rf icon.iconset
```

The Python script needs `Pillow` and a JetBrains Mono ExtraBold TTF at the path set in `scripts/make_icon.py`.

## Known limitations

- Multi-display setups: overlay coordinate flip and resize-anchor screen geometry assume the primary display. PiPs on a secondary display can show slight misalignment.
- macOS full-screen Spaces ignore AX position writes; FloatKey beeps and exits to idle in that case.
- AX permission caching is per binary signature, so dev rebuilds require re-granting unless you keep a stable signed build installed.

## License

MIT — see `LICENSE`.
