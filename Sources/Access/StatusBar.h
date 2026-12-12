// SPDX-License-Identifier: GPL-3.0-only
//
//  StatusBar.h
//  Builds the raw `StatusBarOverrideData` blob SpringBoard reads from
//  /var/mobile/Library/SpringBoard/statusBarOverrides.
//
//  The struct layout is taken from leminlimez/Nugget (GPL-3.0). We fill it with
//  the real C compiler, so the bitfield packing matches SpringBoard's own ABI
//  on arm64 — no hand-packing like Nugget's cross-platform CLI needs.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Plain, bitfield-free config the Swift layer fills in. A flag of 0 leaves that
/// part of the status bar untouched.
typedef struct {
    int overrideCarrier;          char carrier[100];          // primary cellular name
    int overrideSecondaryCarrier; char secondaryCarrier[100]; // secondary SIM name
    int overrideTime;             char timeText[64];          // clock text
    int overrideBattery;          int batteryCapacity;        // 0–100 on the battery
    int overrideGSMBars;          int gsmBars;                // 0–4 primary signal bars
    int overrideSecondaryGSMBars; int secondaryGsmBars;       // 0–4 secondary signal bars
    int overrideWiFiBars;         int wifiBars;               // 0–3 Wi-Fi bars
    int overrideBreadcrumb;       char breadcrumb[256];       // the "← app" crumb title
} FacetStatusBarConfig;

/// Serialized `StatusBarOverrideData` for the given config, ready to write to
/// the statusBarOverrides file. An all-zero config yields a blob that overrides
/// nothing (i.e. clears Facet's changes).
NSData *FacetStatusBarOverrideData(FacetStatusBarConfig config);

/// Size of the native struct, for sanity checks / diagnostics.
size_t FacetStatusBarOverrideDataSize(void);

/// Debug helper: decode a statusBarOverrides blob into readable fields.
NSDictionary *FacetStatusBarDescribe(NSData *data);

NS_ASSUME_NONNULL_END
