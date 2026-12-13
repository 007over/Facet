# Changelog

English | [简体中文](CHANGELOG_ZH-CN.md)

## [0.1.9] - 2026-12-13

### Added

- **Control Center Widgets**: added iOS 18+ Control Center buttons (**Clear Badges & Respring**, **Clear All App Badges**, and **Refresh SpringBoard**).
- **Shortcuts (App Intents)**: added **Clear Badges & Respring**, **Clear All App Badges**, **Clear App Badge** (pick any single app), and **Refresh SpringBoard** actions.
- **System Tweaks**: moved **Show seconds in system time (`HH:mm:ss`)** into its own **Date & Time** section and clarified it does not affect the status bar.

## [0.1.8] - 2026-12-13

### Added

- **App Badges**: customize Home Screen red notification badges (any number or text) or clear all badges at once.
- **System Tweaks**: renamed from SpringBoard Tweaks and added **Show seconds in system time (`HH:mm:ss`)** with force-restart guidance.
- **Camera**: added a dedicated Camera tool with verified native switches (Live histogram, Telephoto zoom PIP, Viewfinder pro indicators / shutter speed / white balance, Dual front & rear video).

## [0.1.7] - 2026-12-12

### Added

- **Status Bar (iOS 27+)**: added cellular **Network type** selector (`5G`, `5GA`, `5G+`, `5G UW`, `5G UC`, `5GE`, `4G`, `LTE`, `LTE-A`, `LTE+`, `3G`, `EDGE`, `GPRS`, `1x`, `Satellite`, `None`), defaulting to `5G` so the 5G/4G indicator no longer disappears when overriding the carrier name.
- **Status Bar (iOS 27+)**: added **Hide Bluetooth** toggle (`STStatusBarDataBluetoothEntry`).

## [0.1.6] - 2026-12-12

### Fixed

- **Status Bar Restore**: always remove `StatusBarOverrides.archive` and `statusBarOverrides` directly (with read-back verification) instead of writing back a potentially stale backup from a previous install/re-sign, and keep the restore button always visible.
- **Disclaimer**: strengthened the first-run risk warning to explicitly call out device backup, Recovery Mode / bootloop risk, and user responsibility.

## [0.1.5] - 2026-12-12

### Fixed

- **Status Bar (iOS 27+)**: encode `locationEntry`, `quietModeEntry`, and `ringerSilenceEntry` with their exact `SystemStatus` subclasses (`STStatusBarDataLocationEntry`, `STStatusBarDataQuietModeEntry`, `STStatusBarDataBoolEntry`) instead of base `STStatusBarDataEntry`, preventing SpringBoard crash-loops when hiding those icons.
- **Backup & Restore**: validate backups before restore, preserve original preference values (#3), and restore the original status bar archive when turning off the last hidden icon (#4).

## [0.1.4] - 2026-12-12

### Added

- **Status Bar**: hide VPN, Location, Rotation Lock, Alarm, Silent Bell, and Focus icons on iOS 27+.

## [0.1.3] - 2026-12-12

### Fixed

- **Status Bar**: decode binary `StatusBarOverrides.archive` carrier names in diagnostics and allow reapplying saved carrier overrides after upgrading (#2).
- **Wallet Card Face**: keep the crop centered on the same point when resizing the preview window and constrain the busy overlay width (#1).

## [0.1.2] - 2026-12-12

### Fixed

- **Status Bar (iOS 27+)**: fix `StatusBarOverrides.archive` integer field encoding (`displayRawValue`, `saverModeActive`, `prominentlyShowsDetailString`) so carrier name, battery, and Wi-Fi overrides unarchive cleanly on iOS 27.

## [0.1.1] - 2026-12-12

### Added

- **Custom App Icons**: replace Home Screen app icons with square drag & pinch-to-zoom crop, automatic in-place hiding of original icons, and single or full layout restore.

## [0.1.0] - 2026-12-12

Initial public release of **Facet**.

### Added

- **Wallet Card Face**: list `.pkpass` artwork, card detail page with backup history and one-tap original restore, and interactive drag/pinch-to-zoom crop (`1536×969`) with automatic cache invalidation.
- **Status Bar**: override carrier name (dual-SIM), cellular bars, clock text, battery percentage, and Wi-Fi bars via `StatusBarOverrides.archive` (iOS 27+) or `statusBarOverrides` (iOS 16–26), with iOS 27 restore-reboot protection.
- **SpringBoard / Global Preferences**: `.GlobalPreferences.plist` toggles (build version in status bar, freeze Clock second hand, Metal HUD, accessory developer mode) with NeoSpring refresh.
- **Call Recording Tones**: silent replacement for call recording disclosure tones with automatic backup and restore.
- **NeoSpring**: built-in WebKit-based SpringBoard refresh.
- **Localization**: English, Simplified Chinese, and Traditional Chinese.
- **Diagnostics**: built-in log viewer and signing/channel diagnostics.
