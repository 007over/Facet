// SPDX-License-Identifier: GPL-3.0-only
//
//  CallToneTool.swift
//

import SwiftUI

struct CallToneTool: View {
    @EnvironmentObject private var model: ToneModel

    private var isSilenced: Bool? { model.silenced }

    var body: some View {
        List {
            // Prominent current state.
            Section {
                HStack(spacing: 14) {
                    Image(systemName: statusIcon)
                        .font(.title2)
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(statusTint, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(statusTitle).font(.headline)
                        Text(statusDetail).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.vertical, 4)
            }

            // Single control that reflects and flips the state.
            Section {
                Toggle(isOn: silenceBinding) {
                    Text(L("Silence recording tones"))
                }
                .disabled(model.busy || model.locked == true || isSilenced == nil)
            } footer: {
                Text(L("Replaces the three call-recording disclosure tones with silence. The originals are backed up before the first change."))
            }

            // Backup state, spelled out.
            Section(L("Backup")) {
                LabeledContent(L("Original tones backed up")) {
                    if model.hasBackup {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Image(systemName: "circle.dashed").foregroundStyle(.secondary)
                    }
                }
                Button {
                    Task { await model.restore() }
                } label: {
                    Label(L("Restore original tones"), systemImage: "arrow.uturn.backward")
                }
                .disabled(model.busy || !model.hasBackup || isSilenced != true || model.locked == true)
            }

            // Experimental lock.
            Section {
                Toggle(isOn: Binding(
                    get: { model.locked ?? false },
                    set: { value in Task { await model.setLocked(value) } }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Lock tone files"))
                        Text(L("Marks the files immutable so the system keeps the current tones. Silence and restore are blocked while locked."))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .disabled(model.busy)
            } header: {
                Text(L("Experimental"))
            }
        }
        .navigationTitle(L("Call Recording Tones"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.refresh() }
        .overlay { if model.busy { BusyOverlay(title: model.busyTitle, log: model.log) } }
        .animation(.easeInOut(duration: 0.18), value: model.busy)
        .animation(.easeInOut(duration: 0.18), value: model.silenced)
        .alert(Brand.name, isPresented: Binding(
            get: { model.alertMessage != nil },
            set: { if !$0 { model.alertMessage = nil } }
        )) {
            Button(L("OK")) { model.alertMessage = nil }
        } message: {
            Text(model.alertMessage ?? "")
        }
    }

    /// Toggle on = silenced. Flipping it silences or restores; a no-op change is ignored.
    private var silenceBinding: Binding<Bool> {
        Binding(
            get: { isSilenced ?? false },
            set: { value in
                guard value != isSilenced else { return }
                Task { value ? await model.silence() : await model.restore() }
            }
        )
    }

    private var statusIcon: String {
        switch isSilenced {
        case .some(true): return "speaker.slash.fill"
        case .some(false): return "speaker.wave.2.fill"
        case .none: return "questionmark"
        }
    }

    private var statusTint: Color {
        switch isSilenced {
        case .some(true): return .green
        case .some(false): return .secondary
        case .none: return .orange
        }
    }

    private var statusTitle: String {
        switch isSilenced {
        case .some(true): return L("Tones silenced")
        case .some(false): return L("Original tones")
        case .none: return L("Checking…")
        }
    }

    private var statusDetail: String {
        switch isSilenced {
        case .some(true): return L("Recording beeps are off")
        case .some(false): return L("Default disclosure beeps play")
        case .none: return L("Reading current state…")
        }
    }
}
