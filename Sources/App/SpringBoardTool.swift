// SPDX-License-Identifier: GPL-3.0-only
//
//  SpringBoardTool.swift
//

import SwiftUI

struct SpringBoardTool: View {
    @EnvironmentObject private var model: SpringBoardModel
    @EnvironmentObject private var app: AppModel

    var body: some View {
        List {
            ForEach(SBCatalog.availableGroups, id: \.self) { group in
                Section(L(group)) {
                    ForEach(SBCatalog.tweaks(in: group)) { tweak in
                        Toggle(isOn: binding(for: tweak.key)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L(tweak.titleKey))
                                Text(L(tweak.detailKey))
                                    .font(.caption).foregroundStyle(.secondary)
                                if tweak.internalOnly {
                                    Text(L("iOS 27 gates this key to internal builds; customer builds may ignore it."))
                                        .font(.caption2).foregroundStyle(.orange)
                                }
                            }
                        }
                    }
                }
            }

            Section {
                if model.hasBackup {
                    Button(role: .destructive) {
                        Task { await model.restoreOriginal() }
                    } label: {
                        Label(L("Restore original preferences"), systemImage: "arrow.uturn.backward")
                    }
                    .disabled(model.busy)
                }
            }
        }
        .navigationTitle(L("SpringBoard Tweaks"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(L("Apply")) { Task { await model.apply() } }
                    .fontWeight(.semibold)
                    .disabled(model.busy || !model.dirty)
            }
        }
        .task { await model.load() }
        .overlay { if model.busy { BusyOverlay(title: model.busyTitle, log: model.log) } }
        .animation(.easeInOut(duration: 0.18), value: model.busy)
        .alert(Brand.name, isPresented: Binding(
            get: { model.alertMessage != nil },
            set: { if !$0 { model.alertMessage = nil; model.suggestRespring = false } }
        )) {
            if model.suggestRespring {
                Button(L("Refresh SpringBoard")) { model.alertMessage = nil; model.suggestRespring = false; app.respring() }
                Button(L("Later"), role: .cancel) { model.alertMessage = nil; model.suggestRespring = false }
            } else {
                Button(L("OK")) { model.alertMessage = nil }
            }
        } message: {
            Text(model.alertMessage ?? "")
        }
    }

    private func binding(for key: String) -> Binding<Bool> {
        Binding(
            get: { model.state[key] ?? false },
            set: { model.state[key] = $0 }
        )
    }
}
