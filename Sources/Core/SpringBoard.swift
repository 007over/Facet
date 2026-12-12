// SPDX-License-Identifier: GPL-3.0-only
//
//  SpringBoard.swift
//  Catalog of SpringBoard / global-domain preference switches and the model
//  that reads, toggles and applies them.
//
//  Key names and target domains are taken from leminlimez/Nugget's tweak_loader
//  (GPL-3.0). Nugget delivers them through the Managed Preferences domain via a
//  backup restore; Facet writes the matching user-domain preference file through
//  hotd0g instead. These are private keys: a project using one does not mean it
//  is honored on every iOS version or device.
//

import Foundation
import SwiftUI

/// One boolean preference switch. "On" means the key is present and true; "off"
/// means the key is removed.
struct SBTweak: Identifiable {
    let key: String
    let domain: PlistDomain
    let group: String
    let titleKey: String
    let detailKey: String
    /// Bound with BSDefaultDomainOptionInternalOnly (0x4) in iOS 27 SpringBoardFoundation;
    /// ignored on customer builds unless internal UI is enabled.
    var internalOnly: Bool = false

    var id: String { key }
}

enum SBCatalog {
    static let groups: [String] = [
        "Dynamic Island", "Lock Screen", "Power", "Status Bar", "Developer",
    ]

    static let tweaks: [SBTweak] = [
        // Dynamic Island
        SBTweak(key: "SBAlwaysShowSystemApertureInSnapshots", domain: .springboard, group: "Dynamic Island",
                titleKey: "Show Dynamic Island in screenshots",
                detailKey: "On a device with a Dynamic Island, screenshots keep showing it even with no Live Activity.",
                internalOnly: true),
        SBTweak(key: "SBSuppressDynamicIslandCompletely", domain: .springboard, group: "Dynamic Island",
                titleKey: "Hide the Dynamic Island UI",
                detailKey: "Suppresses the software Dynamic Island while using the device. The physical cutout stays.",
                internalOnly: true),
        // Lock Screen
        SBTweak(key: "SBShowAuthenticationEngineeringUI", domain: .springboard, group: "Lock Screen",
                titleKey: "Show authentication debug lines",
                detailKey: "Draws the red/green engineering indicators during Lock Screen authentication.",
                internalOnly: true),
        SBTweak(key: "SBNeverBreadcrumb", domain: .springboard, group: "Lock Screen",
                titleKey: "Hide the back-to-app breadcrumb",
                detailKey: "Removes the top-left “back to …” chip after following a link into another app."),
        SBTweak(key: "SBShowSupervisionTextOnLockScreen", domain: .springboard, group: "Lock Screen",
                titleKey: "Show supervision text on Lock Screen",
                detailKey: "Shows the device-supervision line on the Lock Screen."),
        SBTweak(key: "SBDontLockAfterCrash", domain: .springboard, group: "Lock Screen",
                titleKey: "Don’t lock after a crash",
                detailKey: "Keeps the device unlocked after a SpringBoard crash instead of returning to the Lock Screen."),
        // Power
        SBTweak(key: "SBHideACPower", domain: .springboard, group: "Power",
                titleKey: "Hide the charging banner",
                detailKey: "Hides the on-screen charging notice. Charging itself is unchanged."),
        SBTweak(key: "SBDontDimOrLockOnAC", domain: .springboard, group: "Power",
                titleKey: "Stay awake while charging",
                detailKey: "Keeps the screen from auto-dimming and locking while connected to power."),
        SBTweak(key: "SBHideLowPowerAlerts", domain: .springboard, group: "Power",
                titleKey: "Hide low power alerts",
                detailKey: "Hides the low-battery prompts. It does not turn on Low Power Mode."),
        // Status Bar
        SBTweak(key: "UIStatusBarShowBuildVersion", domain: .globalPreferences, group: "Status Bar",
                titleKey: "Show build number in the status bar",
                detailKey: "Replaces the status-bar clock area with the system build number."),
        SBTweak(key: "SBDisableClockIconSecondsHand", domain: .globalPreferences, group: "Status Bar",
                titleKey: "Freeze the Clock icon second hand",
                detailKey: "Stops the live second hand on the Clock app icon."),
        // Developer
        SBTweak(key: "MetalForceHudEnabled", domain: .globalPreferences, group: "Developer",
                titleKey: "Metal performance HUD",
                detailKey: "Forces the Metal performance overlay on apps that render with Metal."),
        SBTweak(key: "AccessoryDeveloperEnabled", domain: .globalPreferences, group: "Developer",
                titleKey: "Accessory developer mode",
                detailKey: "Enables the accessory developer options."),
    ]

    /// On iOS 27+, `/private/var/mobile/Library/Preferences/com.apple.springboard.plist`
    /// is unwritable from a sandboxed app and SpringBoard does not pick up its keys
    /// from `.GlobalPreferences.plist`. Show only `.GlobalPreferences` tweaks on iOS 27+.
    static var springboardDomainWritable: Bool {
        !ProcessInfo.processInfo.isOperatingSystemAtLeast(
            OperatingSystemVersion(majorVersion: 27, minorVersion: 0, patchVersion: 0))
    }

    static var availableTweaks: [SBTweak] {
        springboardDomainWritable ? tweaks : tweaks.filter { $0.domain == .globalPreferences }
    }

    static var availableGroups: [String] {
        let active = Set(availableTweaks.map(\.group))
        return groups.filter { active.contains($0) }
    }

    static func tweaks(in group: String) -> [SBTweak] {
        availableTweaks.filter { $0.group == group }
    }

    static func tweaks(for domain: PlistDomain) -> [SBTweak] {
        availableTweaks.filter { $0.domain == domain }
    }
}

@MainActor
final class SpringBoardModel: ObservableObject {
    /// Desired on/off state per key, seeded from disk.
    @Published var state: [String: Bool] = [:]
    @Published var busy = false
    @Published var busyTitle = ""
    @Published var log: [String] = []
    @Published var alertMessage: String?
    @Published var loaded = false
    @Published var diagnostics = ""
    /// Set when an apply succeeded, so the view can offer a NeoSpring respring.
    @Published var suggestRespring = false

    private var baseline: [String: Bool] = [:]

    var accessMethod: String { PlistStore.shared.accessMethod }
    var hasBackup: Bool { PlistDomain.allCases.contains { PlistStore.shared.hasBackup($0) } }

    var dirty: Bool { state != baseline }

    func load() async {
        guard !loaded else { return }
        let store = PlistStore.shared
        let activeDomains = Array(Set(SBCatalog.availableTweaks.map(\.domain)))
        let snapshot: [String: Bool] = await Task.detached {
            var result: [String: Bool] = [:]
            for domain in activeDomains {
                let dict = store.dictionary(for: domain)
                for tweak in SBCatalog.tweaks(for: domain) {
                    result[tweak.key] = (dict[tweak.key] as? Bool) ?? false
                }
            }
            return result
        }.value
        state = snapshot
        baseline = snapshot
        loaded = true
        FacetLog.shared.append("[springboard] loaded \(snapshot.count) toggles from system plists")
    }

    func apply() async {
        guard !busy else { return }
        busy = true
        busyTitle = L("Applying changes…")
        log = []
        let collector = LineCollector(tag: "springboard")
        let desired = state
        let base = baseline
        let store = PlistStore.shared

        let result: Result<Bool, Error> = await Task.detached(priority: .userInitiated) {
            do {
                var usedFallback = false
                for domain in PlistDomain.allCases {
                    var changes: [String: Any?] = [:]
                    for tweak in SBCatalog.tweaks(for: domain) where desired[tweak.key] != base[tweak.key] {
                        // updateValue keeps an explicit nil in the dictionary; a
                        // plain subscript assignment of nil would drop the key.
                        if desired[tweak.key] == true {
                            changes.updateValue(true, forKey: tweak.key)
                        } else {
                            changes.updateValue(Optional<Any>.none, forKey: tweak.key)
                        }
                    }
                    if !changes.isEmpty {
                        if try store.write(domain, changes: changes, log: { collector.add($0) }) {
                            usedFallback = true
                        }
                    }
                }
                return .success(usedFallback)
            } catch {
                collector.add("❌ \(error.localizedDescription)")
                return .failure(error)
            }
        }.value

        busy = false
        log = collector.snapshot
        switch result {
        case .success(let requiresReboot):
            baseline = desired
            suggestRespring = !requiresReboot
            if requiresReboot {
                alertMessage = L("Changes written directly to disk. Reboot your device immediately without respringing — cfprefsd ignores disk writes on respring and may overwrite them.")
            } else {
                alertMessage = L("Changes written. Refresh SpringBoard to apply them.")
            }
        case .failure(let error):
            suggestRespring = false
            alertMessage = L("Failed: ") + error.localizedDescription
        }
    }

    func restoreOriginal() async {
        guard !busy else { return }
        busy = true
        busyTitle = L("Restoring…")
        log = []
        let collector = LineCollector(tag: "springboard")
        let store = PlistStore.shared
        let result: Result<Bool, Error> = await Task.detached(priority: .userInitiated) {
            do {
                var usedFallback = false
                for domain in PlistDomain.allCases where store.hasBackup(domain) {
                    if try store.restore(domain, log: { collector.add($0) }) {
                        usedFallback = true
                    }
                }
                return .success(usedFallback)
            } catch {
                collector.add("❌ \(error.localizedDescription)")
                return .failure(error)
            }
        }.value
        busy = false
        log = collector.snapshot
        switch result {
        case .success(let requiresReboot):
            loaded = false
            await load()
            suggestRespring = !requiresReboot
            if requiresReboot {
                alertMessage = L("Original preferences restored on disk. Reboot your device immediately without respringing so cfprefsd loads the restored file.")
            } else {
                alertMessage = L("Original preferences restored. Refresh SpringBoard to apply.")
            }
        case .failure(let error):
            suggestRespring = false
            alertMessage = L("Failed: ") + error.localizedDescription
        }
    }

    func runDiagnostics() async {
        guard !busy else { return }
        busy = true
        busyTitle = L("Running diagnostics…")
        let text = await Task.detached { PlistStore.shared.diagnostics() }.value
        diagnostics = text
        busy = false
    }
}
