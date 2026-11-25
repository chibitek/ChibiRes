# ChibiRes

A Chibitek menu bar app for full control of Mac display modes, written from scratch.

- Bundle ID: `com.chibitek.ChibiRes` (helper: `com.chibitek.ChibiRes.Helper`)
- Target: macOS 15+, Apple Silicon first (universal build), Swift 6 strict concurrency
- Reference product: SwitchResX Pro 4.15 feature set, from madrau.com public pages (/, /features)

## Clean-room rules

- Feature parity only. No SwitchResX code, decompiled pseudocode, strings, icons, nibs or resources are used.
- REA notes were used only as a list of which Apple system APIs exist (CoreGraphics, SkyLight `CGS*`, IOKit `IOAVService*`, DisplayServices, ColorSync, ServiceManagement). Those are Apple's APIs.
- No licensing or registration code. ChibiRes has none.
- Private-API record layouts come from public open-source knowledge (for example the 0xD4-byte `CGSGetDisplayModeDescriptionOfLength` record) and were verified live on this Mac.
- Name, icon, menu bar glyph and UI are original Chibitek work.

## Architecture

```
Packages/ChibiResCore        Swift package
  ChibiResXPC                helper protocol, constants, override plist model + validation (shared with helper)
  ChibiResCore               display engine
    PrivateAPI               dlsym shims: SkyLight CGS*, IOAVService*, DisplayServices*
    DisplayService           list displays/modes (public + hidden), set mode, origin, mirror, enable, main
    HardwareService          IOAVService discovery, EDID copy, DDC/CI VCP read/write, virtual EDID, built-in brightness
    EDID / DDC               pure parsers and packet builders (unit tested)
    RotationService          MonitorPanel MPDisplay orientation via ObjC runtime
    ColorProfileService      ColorSync device profiles
    DisplaySet*              display sets, app rules, hotkeys, history, JSON store, set capture/apply engine
    Snapping                 arrangement edge snapping (unit tested)
    HelperClient             SMAppService.daemon registration + NSXPC client with code-signing requirement
App/                         SwiftUI + AppKit menu bar app (LSUIElement)
Helper/                      root launchd daemon (SMAppService), NSXPCListener with setConnectionCodeSigningRequirement
Scripts/render-icons.swift   CoreGraphics renderer for AppIcon, menu bar template glyph, logo
```

The helper only accepts connections from code signed as `com.chibitek.ChibiRes` by team DF9FB764AR. The app only talks to a helper signed as `com.chibitek.ChibiRes.Helper` by the same team. The helper exposes three calls (`version`, `installOverride`, `removeOverride`). It builds every path itself from vendor and product IDs and validates the plist (allowed keys only, IDs must match). It never takes a caller-supplied path or shell command.

## Feature map and status

Status key: **Working** = built and exercised live on the M5 Max. **Built** = compiled and wired, not exercised live (reason given). **Not possible** = not offered, with the reason.

| SwitchResX Pro feature | ChibiRes | Status |
|---|---|---|
| Menu bar resolution switcher | MenuBarExtra popover per display, current mode checked | Working |
| HiDPI modes | Public modes with duplicate low-res, HiDPI badges and filter | Working |
| Hidden modes | `CGSGetNumberOfDisplayModes` / `CGSGetDisplayModeDescriptionOfLength`, "Show hidden modes" | Working (104 vs 92 modes on LG HDR 4K, 75 vs 54 on LG ULTRAWIDE) |
| Change resolution | `CGConfigureDisplayWithDisplayMode`, falls back to `CGSConfigureDisplayMode` for hidden modes; 15 s Keep/Revert panel | Working (2560 × 1080 and back on LG ULTRAWIDE) |
| Refresh rate and color depth | Refresh filter and per-mode rate; depth shown | Working. All Apple Silicon framebuffer modes are 8 bpc; there is no separate depth switch |
| Display sets with all displays | Capture/apply mode, refresh, rotation, origin; JSON store | Working |
| Keyboard shortcuts for sets | Carbon `RegisterEventHotKey`, recorder UI | Working (⌃⌥⌘Num1 applied the set) |
| Per-app automatic switching | NSWorkspace activation rules, optional restore on quit | Built, not run live (needs a chosen app) |
| AppleScript | `apply display set "<name>"` (sdef + NSScriptCommand) | Built. Live test is waiting on Erick's macOS Automation prompt |
| Shortcuts / App Intents | Apply Display Set, Set Resolution, App Shortcut | Built, not run from Shortcuts app |
| Arrangement | Visual canvas, drag with edge snapping, `CGConfigureDisplayOrigin` | Built, not dragged live (would move Erick's layout) |
| Make main display | Origin shift so chosen display is at (0,0) | Built, not run live |
| Mirroring | `CGConfigureDisplayMirrorOfDisplay` per display | Built, not run live |
| Enable / disable displays | `CGSConfigureDisplayEnabled`; refuses to disable the last active display | Built, not run live |
| Rotation | MonitorPanel `MPDisplay setOrientation:` | Built. Selector present and both displays report rotation capable; not rotated live |
| EDID view and export | IOAVService EDID, parsed identity, ranges, detailed timings incl. CTA extension, hex dump, .bin export | Working (both LG displays) |
| Virtual / fake EDID | `IOAVServiceSetVirtualEDIDMode` apply and remove | Built, not run live (would replace the monitor's timing list) |
| Custom resolutions | Override plist `scale-resolutions` written to `/Library/Displays/Contents/Resources/Overrides/DisplayVendorID-x/DisplayProductID-y` by the helper | Built. Needs helper approval first |
| Privileged helper | SMAppService daemon (modern SMJobBless) + XPC code-requirement both ways | Built and signed. Not registered yet: needs Erick's approval in System Settings › Login Items |
| Brightness / contrast / volume via DDC | IOAVService I2C, VCP 0x10 / 0x12 / 0x62 | Working for reads (LG HDR 4K 40/70/30, LG ULTRAWIDE 100/70). Writes built, not changed live |
| Built-in display brightness | DisplayServices | Built (lid closed on this Mac, so no built-in panel online) |
| ColorSync profile per display | ColorSync device custom profile | Working for reads; switching built, not changed live |
| Launch at login | SMAppService.mainApp | Built |
| History of changes | Reconfiguration callback refresh + change log | Working |
| Rename resolutions | Display set names cover named layouts | Partial (per-mode renaming not built) |
| Save desktop icon layouts | Finder desktop icon positions | Not built. Needs Finder scripting per icon; out of scope for v1 |
| Finer desktop icon grid | Finder setting | Not built |
| Custom timings beyond the panel's EDID on Apple Silicon | Arbitrary pixel clocks / new physical timings | Not possible on Apple Silicon. DCP only drives timings the display or a virtual EDID advertises; scaled modes are the supported route |
| Writing overrides under /System | Remount system volume read-write | Not done on purpose. Sealed system volume; needs SIP off and breaks the seal. ChibiRes only writes /Library |
| Intel-only framebuffer tricks (IOFramebuffer transforms, kext overrides) | | Not possible on Apple Silicon; the IODisplayConnect EDID path is kept as an Intel fallback for reading |

## Build, test, sign

```
xcodegen generate
xcodebuild -project ChibiRes.xcodeproj -scheme ChibiRes -configuration Debug -derivedDataPath build/DerivedData test
xcodebuild -project ChibiRes.xcodeproj -scheme ChibiRes -configuration Release -derivedDataPath build/DerivedData build
swift test --package-path Packages/ChibiResCore
swift Scripts/render-icons.swift App/Resources/Assets.xcassets
```

Release signs with Developer ID Application (hardened runtime, secure timestamp). Debug signs with Apple Development. No notarization, no distribution.

## Next

1. Erick approves the helper in Login Items, then test a custom HiDPI resolution on LG ULTRAWIDE.
2. Live-test rotation, mirroring and disable/enable on a spare display.
3. Notarize and ship through TestFlight-style internal testing only after Erick says go.
