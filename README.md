<p align="center">
  <img src="docs/images/icon.png" width="128" height="128" alt="ChibiRes icon: a monitor with nested display frames on a teal tile">
</p>

<h1 align="center">ChibiRes</h1>

<p align="center"><b>Full control of your Mac's displays, from the menu bar.</b><br>
Resolutions (including HiDPI and hidden modes), refresh rates, arrangement, rotation, mirroring,<br>
monitor brightness and saved display layouts. Free, open source, no account and no sign-in.</p>

<p align="center">
  <a href="https://github.com/chibitek/ChibiRes/releases/latest"><img src="https://img.shields.io/badge/download-signed%20%26%20notarized-00B398?labelColor=626365" alt="Download the signed and notarized app"></a>
  <img src="https://img.shields.io/badge/macOS-15%2B-004F71?labelColor=626365&logo=apple&logoColor=white" alt="macOS 15 or later">
  <img src="https://img.shields.io/badge/Apple%20silicon%20%C2%B7%20Intel-universal-004F71?labelColor=626365" alt="Universal: Apple silicon and Intel">
  <img src="https://img.shields.io/badge/Swift%206-strict%20concurrency-F2A900?labelColor=626365&logo=swift&logoColor=white" alt="Swift 6, strict concurrency">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-CF4520?labelColor=626365" alt="MIT license"></a>
</p>

<p align="center"><a href="#download">Download</a> · <a href="#what-it-does">Features</a> · <a href="#screenshots">Screenshots</a> · <a href="#build-from-source">Build</a> · <a href="#how-it-works">How it works</a> · <a href="#privacy">Privacy</a></p>

<p align="center">
  <img src="docs/images/main-window.png" width="860" alt="The ChibiRes window: two displays in the arrangement canvas and the resolution grid for the main display">
</p>

## Download

Grab **ChibiRes-1.0.0.dmg** from the [latest release](https://github.com/chibitek/ChibiRes/releases/latest),
open it and drag ChibiRes to Applications. The app is signed with Chibitek's Developer ID and notarized
by Apple, so it opens without a security warning.

- macOS 15 Sequoia or later
- One universal app for Apple silicon and Intel Macs
- Lives in the menu bar; open the full window from the menu when you need it

## What it does

<table>
<tr>
<td width="50%" valign="top">

### Switch resolutions in one click

Every display gets its own section in the menu bar with its current mode checked. HiDPI modes are
labeled, and **Show hidden modes** lists the extra modes macOS normally keeps out of System Settings.
A 15 second Keep or Revert prompt puts the old mode back if a new one leaves you with a blank screen.

</td>
<td width="50%" valign="top">

### Save whole desk layouts

A **Display Set** remembers the resolution, refresh rate, rotation and position of every display.
Bring it back with one click, a keyboard shortcut, an app rule (switch when an app comes to the front),
AppleScript or the Shortcuts app.

</td>
</tr>
<tr>
<td width="50%" valign="top">

### Arrange, rotate, mirror

Drag displays around a canvas with edge snapping, make any display the main one, rotate to
90, 180 or 270 degrees, mirror, or turn a display off. ChibiRes refuses to turn off your last
active display.

</td>
<td width="50%" valign="top">

### Talk to the monitor itself

Read and set brightness, contrast and volume on external monitors that support DDC, set built-in
display brightness, pick a color profile per display, and read the monitor's EDID: identity,
supported ranges and detailed timings, with a hex dump and export.

</td>
</tr>
</table>

Also included: custom scaled resolutions (installed by a small helper you approve once in System
Settings), a history of display changes, and launch at login.

**Limits worth knowing.** Apple silicon only drives timings the display (or a virtual EDID) advertises,
so ChibiRes offers scaled modes rather than arbitrary new pixel clocks. It never writes to the sealed
system volume and never asks you to turn off System Integrity Protection.

## Screenshots

<table>
<tr>
<td width="34%" valign="top" align="center"><img src="docs/images/menu.png" alt="The ChibiRes menu bar popover listing resolutions for two displays, with HiDPI labels"><br><sub>Menu bar: every display, every mode</sub></td>
<td width="66%" valign="top" align="center"><img src="docs/images/display-sets.png" alt="Display Sets view with a saved two-display layout, its keyboard shortcut and an Apply button"><br><sub>Display Sets with a keyboard shortcut</sub></td>
</tr>
<tr>
<td colspan="2" align="center"><img src="docs/images/controls.png" width="49%" alt="Controls tab: brightness, contrast and volume sliders, rotation and mirroring"> <img src="docs/images/edid.png" width="49%" alt="EDID tab: monitor identity and detailed timings"><br><sub>Monitor controls and EDID details</sub></td>
</tr>
</table>

## Build from source

Requires Xcode with Swift 6 and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
xcodegen generate
open ChibiRes.xcodeproj
```

Run the display engine tests:

```sh
swift test --package-path Packages/ChibiResCore
```

`Scripts/package.sh` builds, signs, notarizes and staples a release DMG with **your own** Developer ID
identity and App Store Connect API key, read from the environment. No signing identities, keys or
passwords are stored in this repo. `Scripts/check-signing.py` confirms the app and helper are signed
correctly before you ship.

### Signing your own build

The helper and the app check each other's code signature. If you sign with a different Apple team,
change the team ID (`DF9FB764AR`) in the app and helper to your own, or the app will not be able to talk
to its helper.

## How it works

```
Packages/ChibiResCore   Swift package: display engine, EDID and DDC parsers, display sets, helper client
App/                    SwiftUI and AppKit menu bar app
Helper/                 privileged launchd helper, only used for custom resolutions
Scripts/                icon renderer, signing check, release packaging
```

- **Display engine.** Lists displays and modes (public and hidden), changes modes, arrangement,
  mirroring and rotation, and talks to monitors over DDC. The EDID and DDC parsers and the
  edge-snapping math are covered by unit tests.
- **The helper is deliberately small.** It only accepts connections from the ChibiRes app signed by
  the same team, exposes three calls (`version`, `installOverride`, `removeOverride`), builds every file
  path itself from the display's vendor and product IDs, validates the file it writes, and never takes a
  caller-supplied path or shell command. It only writes under `/Library/Displays`.
- **Written from scratch.** ChibiRes is a clean-room app: no code, strings, icons or resources from any
  other display utility. It uses Apple's own system frameworks.

## Privacy

ChibiRes has no account, no sign-in, no analytics and no network calls. Display Sets and settings stay
on your Mac.

## Contributing

Issues and pull requests are welcome. Please run the tests above before opening a pull request, and
include the macOS version and displays you tested with.

## License

MIT. See [LICENSE](LICENSE).

<p align="center"><sub>Made by <a href="https://chibitek.com">Chibitek Labs</a>. We make IT effortless so you can create, disrupt, and grow.</sub></p>
