# Facet

English | [简体中文](README_ZH-CN.md)

**Facet** is an iOS customization utility powered by the **hotd0g** sandbox route. No pairing file, no LocalDevVPN, no jailbreak, and no App Group required — sideload with a standard signing certificate.

> Supported range per upstream hotd0g: **iOS 16.0 – 27.3 RC** (minimum deployment target is iOS 16.0).

## Features

- **Wallet Card Face**:
  - Lists `.pkpass` cards in `/private/var/mobile/Library/Passes/Cards` with artwork thumbnails.
  - Tap any card to open its detail page with full preview, card info, **Change Card Face**, and **Restore Original Card Face** (plus backup history).
  - Interactive **drag & pinch-to-zoom crop** (`1536×969`) with automatic edge clamping and WYSIWYG PNG/PDF output.
  - Automatically backs up original files before writing and invalidates Wallet caches. (Apple Card / Apple Cash use real-time Metal rendering and have no static artwork.)
- **Status Bar**:
  - Override carrier name (dual-SIM), cellular bars, clock text, battery percentage, and Wi-Fi bars.
  - Uses `/var/mobile/Library/SpringBoard/StatusBarOverrides.archive` (binary `NSKeyedArchiver` `STStatusBarData`) on iOS 27+, and `/var/mobile/Library/SpringBoard/statusBarOverrides` on earlier iOS versions.
  - On iOS 27+, apply takes effect with **NeoSpring**; restoring removes the archive and requires an **immediate full reboot** (respringing causes SpringBoard to write `systemstatusd`'s cached override back to disk).
- **SpringBoard / Global Preferences**:
  - Writes `.GlobalPreferences.plist` (status bar build version, freeze Clock icon second hand, Metal performance HUD, accessory developer mode) and applies via NeoSpring.
  - Automatically hides unwritable `com.apple.springboard.plist` switches on iOS 27+.
- **Call Recording Tones**:
  - Replaces the call recording start/stop disclosure tones with silent audio, with automatic backup and one-tap restore.
- **Refresh SpringBoard (NeoSpring)**:
  - Built-in WebKit-based SpringBoard refresh adapted from [rooootdev/NeoSpring](https://github.com/rooootdev/neospring).

## Build

Requires Xcode, XcodeGen, and an iOS signing certificate.

```sh
xcodegen generate
xcodebuild -project Facet.xcodeproj -scheme Facet -configuration Release \
  -sdk iphoneos ARCHS=arm64 CODE_SIGNING_ALLOWED=NO build
```

## License & Credits

Licensed under **GPL-3.0-only**. See [LICENSE](LICENSE) and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
