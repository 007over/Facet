// SPDX-License-Identifier: GPL-3.0-only
//
//  FacetWidgets.swift
//  Control Center Widgets (iOS 18+) for clearing Home Screen app badges
//  (all apps or a configured single app) and refreshing SpringBoard.
//

import AppIntents
import Foundation
import SwiftUI
import WidgetKit

func L(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}

final class FacetLog {
    static let shared = FacetLog()
    func append(_ line: String) {
        NSLog("[FacetWidgets] %@", line)
    }
}

@available(iOS 18.0, *)
struct ClearBadgesControlConfig: ControlConfigurationIntent {
    static var title: LocalizedStringResource = "Clear Badges & Respring"

    @Parameter(title: "App", description: "Leave empty to clear all apps.")
    var app: BadgeAppEntity?
}

@available(iOS 18.0, *)
struct ClearBadgesControlProvider: AppIntentControlValueProvider {
    func previewValue(configuration: ClearBadgesControlConfig) -> BadgeAppEntity? {
        configuration.app
    }

    func currentValue(configuration: ClearBadgesControlConfig) async throws -> BadgeAppEntity? {
        configuration.app
    }
}

@available(iOS 18.0, *)
struct ClearBadgesAndRespringControl: ControlWidget {
    static let kind = "com.huami.facet.ClearBadgesAndRespringControl"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(
            kind: Self.kind,
            provider: ClearBadgesControlProvider()
        ) { targetApp in
            ControlWidgetButton(action: ClearBadgesAndRespringIntent(app: targetApp)) {
                if let targetApp {
                    Label(targetApp.displayName, systemImage: "bell.slash.circle")
                } else {
                    Label(L("Clear Badges & Respring"), systemImage: "bell.slash.circle")
                }
            }
        }
        .displayName("Clear Badges & Respring")
        .description("Clears all badges or a single app's badge, then refreshes SpringBoard.")
    }
}

@available(iOS 18.0, *)
struct ClearBadgesControl: ControlWidget {
    static let kind = "com.huami.facet.ClearBadgesControl"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: ClearAllBadgesIntent()) {
                Label(L("Clear All App Badges"), systemImage: "bell.slash")
            }
        }
        .displayName("Clear All App Badges")
        .description("Clears all Home Screen red notification badges.")
    }
}

@available(iOS 18.0, *)
struct RefreshSpringBoardControl: ControlWidget {
    static let kind = "com.huami.facet.RefreshSpringBoardControl"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: RefreshSpringBoardIntent()) {
                Label(L("Refresh SpringBoard"), systemImage: "arrow.triangle.2.circlepath")
            }
        }
        .displayName("Refresh SpringBoard")
        .description("Reload the home screen to apply system changes")
    }
}

@main
struct FacetWidgetBundle: WidgetBundle {
    var body: some Widget {
        if #available(iOS 18.0, *) {
            ClearBadgesAndRespringControl()
            ClearBadgesControl()
            RefreshSpringBoardControl()
        }
    }
}
