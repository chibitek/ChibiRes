# ChibiRes

Full control of your Mac display modes from the menu bar. Free and open source, by Chibitek.

- macOS 15 or later, Apple silicon and Intel
- Download the signed, notarized app from [auth.chibitek.com/downloads](https://auth.chibitek.com/downloads)

## Build

Requires Xcode with Swift 6 and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
xcodegen generate
open ChibiRes.xcodeproj
```

Run the display engine tests with `swift test --package-path Packages/ChibiResCore`.

`Scripts/package.sh` builds, signs, notarizes and staples a release DMG. It needs your own Developer ID identity and App Store Connect API key in the environment; none are stored in this repo.

## Layout

```
Packages/ChibiResCore   Swift package: display engine, EDID and DDC parsers, display sets, helper client
App/                    SwiftUI and AppKit menu bar app
Helper/                 privileged launchd helper for display overrides
Scripts/                icon renderer, signing check, release packaging
```

The helper only accepts connections from the ChibiRes app signed by Chibitek's team (DF9FB764AR), exposes three calls (`version`, `installOverride`, `removeOverride`), builds every file path itself from vendor and product IDs, and never takes a caller-supplied path or shell command. A build signed by another team must change the team ID in the app and helper to match.

## License

MIT. See [LICENSE](LICENSE).
