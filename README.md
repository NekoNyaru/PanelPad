# PanelPad

Multi-touch gestures and an on-screen keyboard for external USB touch displays on macOS.

[한국어](docs/README.ko.md) · [日本語](docs/README.ja.md) · [简体中文](docs/README.zh-Hans.md) · [繁體中文](docs/README.zh-Hant.md)

<img src="docs/images/icon.png" width="128" alt="PanelPad icon">

macOS treats most third-party USB touch screens as a one-finger mouse. PanelPad reads the multi-touch reports straight from the panel and turns them into scrolling, zooming, clicks, trackpad-style gestures and typing.

## Status

This is a personal project. Read this before relying on it.

- **Tested on one panel only**: WingCoolTouch (USB `27c0:0858`, 1920×1080, 10 points) on macOS 27.2, Apple silicon.
- **Other panels are untested.** The report layout is read from each device's HID descriptor, so touch screens that follow the Windows multi-touch digitizer convention should work, but none besides the one above has been tried.
- **No prebuilt app.** You build it yourself. The build is ad hoc signed and not notarized.
- **Translations are unreviewed.** The English, Japanese and Chinese text was not checked by native speakers.

## What it does

| Fingers | Gesture | Default action |
|---|---|---|
| 1 | Tap / drag | Click / drag |
| 1 | Long press (0.6 s) | Right-click |
| 1 | Swipe in from the right edge | Notification Center |
| 2 | Move | Scroll, with momentum |
| 2 | Pinch / spread | Zoom |
| 2 | Tap | Right-click |
| 3 or 4 | Swipe left / right | Switch desktop |
| 3 or 4 | Swipe up | Mission Control |
| 3 or 4 | Swipe down | App Exposé |
| 4+ | Pinch / spread | Apps / Show Desktop |
| 4 | Tap | On-screen keyboard |

The three- and four-finger defaults match the Mac trackpad. Every one of them, plus three-finger tap and the other three screen edges, can be changed in Settings to another action or to a keyboard shortcut.

Also included:

- **Touch indicator**: a ring where each finger touches. Size and opacity are adjustable.
- **On-screen keyboard**: drawn by the app, does not take focus, accepts several fingers at once. Drag the bar on top to move it and a bottom corner to resize it.
- **Pause** and **per-app exclusion** from the menu bar.
- **Five interface languages**: Korean, English, Japanese, Simplified Chinese, Traditional Chinese.

![On-screen keyboard](docs/images/keyboard.png)

<img src="docs/images/settings-gestures.png" width="720" alt="Settings, Gestures: pointing at a gesture plays a preview of it">

## Requirements

- macOS 13 or later (only macOS 27.2 has been tested)
- Xcode Command Line Tools (`xcode-select --install`). Xcode itself is not needed.
- A USB touch screen that reports multiple contacts

## Install

```bash
git clone https://github.com/NekoNyaru/PanelPad.git
cd PanelPad
bash build.sh --install
open ~/Applications/PanelPad.app
```

`build.sh` compiles the app, runs the self-test, and with `--install` copies it to `~/Applications`.

## Permission

The app needs **Accessibility** access to send scrolls, clicks and keys. On first launch a small window explains it:

1. Click **Open Settings**. System Settings opens at the Accessibility list.
2. Drag the app icon from the window into that list (or turn on the switch if PanelPad is already listed).
3. The app starts by itself.

![Permission guide](docs/images/permission-guide.png)

On the test Mac, turning on Accessibility was enough. If your macOS also asks for **Input Monitoring**, the window shows a second row for it.

Because the build is ad hoc signed, **macOS forgets the permission every time you rebuild.** Grant it again after each build.

## Settings

Open **Settings…** from the menu bar icon.

<img src="docs/images/settings-general.png" width="720" alt="Settings, General">

- **General**: touch indicator, long-press time, scroll and zoom speed, swipe distance, keyboard size and opacity, which display the panel is attached to, language. The pane on the right shows the touch indicator on a light and a dark background, and switches to an enlarged view of the keyboard while you adjust the keyboard settings.
- **Gestures**: the action for each gesture. Point at a gesture and the pane on the right plays how it is done, using the same touch marks you see on screen.
- **Verify**: shows whether the panel is being read correctly. See [Checking that touches are recognized](#checking-that-touches-are-recognized).
- **About**: version, credits, license and a link to this repository.

Distances are measured in millimetres on the glass, using the physical size the display reports, so the same hand movement gives the same gesture on a small panel and a large one. If a display does not report its size, PanelPad assumes about 4.7 points per millimetre (an 18.5-inch 1080p panel).

Everything is also in a JSON file, `~/Library/Application Support/PanelPad/config.json`. The app rereads it at the next touch. Settings that exist only in the file:

| Key | Default | Meaning |
|---|---|---|
| `deviceVendorID`, `deviceProductID` | `0` | Use only this USB device (decimal). `0` means the first touch screen found. Needs an app restart. |
| `excludedApps` | `[]` | Bundle IDs in which gestures are turned off |
| `keyboardLanguageShortcut` | `ctrl+opt+space` | What the keyboard's language key sends |
| `edgeWidthMM`, `edgeDistanceMM` | `5`, `17` | Edge zone width and swipe length, in millimetres |
| `tapMaxSeconds` | `0.3` | Longest touch that still counts as a two-finger tap |
| `multiTapSeconds` | `0.45` | Longest touch that still counts as a three- or four-finger tap |
| `pinchTravelMM` | `8.5` | How far the fingers must move toward (or away from) the centre of the hand, on average, for a four-finger pinch, in millimetres |
| `zoomStartMM` | `4.3` | Finger-distance change that starts a zoom, in millimetres |
| `display` | `""` | Name of the display the panel is attached to. Empty means automatic. |
| `invertScroll`, `momentum`, `smoothZoom` | | Also available in the menu |
| `rawLogCount` | `300` | How many raw reports the log file records after it is turned on |

## Checking that touches are recognized

Open **Verify Touch Input…** from the menu, or the **Verify** tab in Settings.

<img src="docs/images/settings-verify.png" width="720" alt="Settings, Verify">

- The box at the top is the touch screen. Every finger that is down is drawn where the panel reports it, with its number.
- **Touch panel** shows the device that was found, how many fingers it says it can track, whether it was switched to multi-touch mode, and how many reports arrive per second.
- **Recognized gestures** lists the last few gestures and what they triggered. The list is kept in memory only and is gone when the app quits.
- **Copy Diagnostics** puts the device details, the device's HID report descriptor and the recent gestures on the clipboard. Paste it into an issue when a panel does not work.

**No log file is written by default.** Turn on **Write a log file** only when you need one for a problem report. It then records touch coordinates, recognized gestures and the first 300 raw reports to `~/Library/Logs/PanelPad.log` on your Mac. Nothing is sent anywhere. The log is written in Korean.

## On-screen keyboard

- Key labels follow the current input source: QWERTY, Korean 2-set jamo, Japanese kana (kana typing only), Chinese Zhuyin, Chinese Cangjie.
- **Conversion is done by the macOS input methods.** The keyboard only sends key codes, so Japanese romaji, Chinese Pinyin and so on work the same way as with a physical keyboard.
- The language key cycles through the input sources you have enabled.
- There is no close key. Repeat the gesture that opened the keyboard, or click the keyboard icon that appears in the menu bar while it is open.

## Troubleshooting

- **Menu says the panel was not found**: check that the display's USB cable (not just the video cable) is connected. **Copy Diagnostics** in Settings → Verify lists every touch screen the app saw and why it was skipped.
- **Gestures do nothing after a rebuild**: grant Accessibility again.
- **Desktop switching does nothing**: turn on "Move left a space" and "Move right a space" in System Settings → Keyboard → Keyboard Shortcuts → Mission Control.
- **Touches land on the wrong display**: in Settings → General → Touch panel, press **Find** and touch the circle on the touch screen, or choose the display from the list.
- **A gesture does the wrong thing, or nothing**: open Settings → Verify and watch what is recognized while you repeat it.

## Known limits

- One touch screen at a time. The display it belongs to is found automatically when only one external display is connected. With several, PanelPad shows a circle on each and asks you to touch the one on the touch screen once. A touch panel and its display cannot be matched by ID, and wireless displays (Sidecar, AirPlay) are never picked automatically.
- Rotated (portrait) displays are not supported yet.
- App Exposé and Show Desktop use a private Dock call. Smooth zoom uses undocumented gesture events. Notification Center is opened by clicking the menu bar clock. Any of these can stop working in a future macOS.
- In Japanese kana typing, six keys (`` ` `` `=` `[` `]` `\` `'`) are left unlabelled because their macOS assignments on a US layout were not confirmed.
- No pressure, so nothing like Force Touch.
- Password fields and other secure input may ignore the on-screen keyboard.
- Quitting the app puts the panel back into its normal single-touch mode. If the app crashes, the panel stays in multi-touch mode and plain touch stops working until you reopen the app or replug the panel's USB cable.

## How it works

- `Sources/HIDDescriptor.swift` parses the panel's HID report descriptor to find where each contact's tip switch, ID, X and Y sit, and where the contact count is.
- `Sources/Engine.swift` assembles reports into frames and recognises gestures. It never touches the device or the screen, so `PanelPad --selftest` can test it with synthetic reports.
- `Sources/App.swift` opens the device with IOHIDManager, switches it to multi-touch mode with the standard Input Mode feature report, and posts the resulting events with CGEvent.
- `Sources/Keyboard.swift`, `Settings.swift`, `Setup.swift`, `Overlay.swift` are the windows.

Source comments are in Korean.

```bash
bash build.sh                                                   # build and run the self-test
build/PanelPad.app/Contents/MacOS/PanelPad --selftest
build/PanelPad.app/Contents/MacOS/PanelPad --check-layout   # in all five languages: no clipped text, and the permission window does not shift when its text changes
mkdir -p /tmp/shots && build/PanelPad.app/Contents/MacOS/PanelPad --snapshot /tmp/shots --lang en   # render the windows to PNG
```

## Credits

Made by [NekoNyaru](https://github.com/NekoNyaru), built together with Claude Fable 5.2 (Anthropic) in Claude Code. Written in Swift with AppKit.

## License

MIT. See [LICENSE](LICENSE).
