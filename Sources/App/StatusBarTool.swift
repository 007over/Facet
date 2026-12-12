// SPDX-License-Identifier: GPL-3.0-only
//
//  StatusBarTool.swift
//

import SwiftUI

struct StatusBarTool: View {
    @EnvironmentObject private var model: StatusBarModel
    @EnvironmentObject private var app: AppModel

    var body: some View {
        List {
            Section {
                Toggle(L("Carrier name"), isOn: $model.config.carrierOn)
                if model.config.carrierOn {
                    TextField(L("Carrier text"), text: $model.config.carrier)
                        .textInputAutocapitalization(.never)
                }
                Toggle(L("Second SIM name"), isOn: $model.config.secondaryCarrierOn)
                if model.config.secondaryCarrierOn {
                    TextField(L("Carrier text"), text: $model.config.secondaryCarrier)
                        .textInputAutocapitalization(.never)
                }
                if model.usesArchive {
                    Picker(L("Network type"), selection: $model.config.cellularType) {
                        Text("5G").tag(10)
                        Text("5GA").tag(15)
                        Text("5G+").tag(11)
                        Text("5G UW").tag(12)
                        Text("5G UC").tag(13)
                        Text("5GE").tag(7)
                        Text("4G").tag(5)
                        Text("LTE").tag(6)
                        Text("LTE-A").tag(8)
                        Text("LTE+").tag(9)
                        Text("3G").tag(4)
                        Text("EDGE").tag(3)
                        Text("GPRS").tag(2)
                        Text("1x").tag(1)
                        Text(L("Satellite")).tag(14)
                        Text(L("None")).tag(0)
                    }
                }
            } header: {
                Text(L("Carrier"))
            } footer: {
                Text(L("Override the cellular name shown in the status bar. The second SIM only appears on a dual-SIM device."))
            }

            Section {
                Toggle(L("Clock text"), isOn: $model.config.timeOn)
                if model.config.timeOn {
                    TextField(L("Clock text"), text: $model.config.time)
                }
            }

            Section {
                Toggle(L("Battery percentage"), isOn: $model.config.batteryOn)
                if model.config.batteryOn {
                    Stepper(value: $model.config.battery, in: 0...100) {
                        LabeledContent(L("Shown value"), value: "\(model.config.battery)%")
                    }
                }
            }

            Section {
                Toggle(L("Cellular bars"), isOn: $model.config.gsmOn)
                if model.config.gsmOn {
                    Stepper(value: $model.config.gsmBars, in: 0...4) {
                        LabeledContent(L("Bars"), value: "\(model.config.gsmBars)")
                    }
                }
                Toggle(L("Second SIM bars"), isOn: $model.config.secondaryGsmOn)
                if model.config.secondaryGsmOn {
                    Stepper(value: $model.config.secondaryGsmBars, in: 0...4) {
                        LabeledContent(L("Bars"), value: "\(model.config.secondaryGsmBars)")
                    }
                }
                Toggle(L("Wi-Fi bars"), isOn: $model.config.wifiOn)
                if model.config.wifiOn {
                    Stepper(value: $model.config.wifiBars, in: 0...3) {
                        LabeledContent(L("Bars"), value: "\(model.config.wifiBars)")
                    }
                }
            }

            if model.usesArchive {
                Section(L("Hide Icons")) {
                    Toggle(L("Hide VPN"), isOn: $model.config.hideVPN)
                    Toggle(L("Hide Location"), isOn: $model.config.hideLocation)
                    Toggle(L("Hide Rotation Lock"), isOn: $model.config.hideRotationLock)
                    Toggle(L("Hide Alarm"), isOn: $model.config.hideAlarm)
                    Toggle(L("Hide Silent Bell"), isOn: $model.config.hideRingerSilence)
                    Toggle(L("Hide Focus"), isOn: $model.config.hideQuietMode)
                    Toggle(L("Hide Bluetooth"), isOn: $model.config.hideBluetooth)
                }
            }

            Section {
                Button(role: .destructive) {
                    Task { await model.restoreOriginal() }
                } label: {
                    Label(L("Restore original status bar"), systemImage: "arrow.uturn.backward")
                }
                .disabled(model.busy)
            }
        }
        .navigationTitle(L("Status Bar"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(L("Apply")) { Task { await model.apply() } }
                    .fontWeight(.semibold)
                    .disabled(model.busy || !model.canApply)
            }
        }
        .overlay { if model.busy { BusyOverlay(title: model.busyTitle, log: model.log) } }
        .animation(.easeInOut(duration: 0.18), value: model.busy)
        .alert(Brand.name, isPresented: Binding(
            get: { model.alertMessage != nil },
            set: { if !$0 { model.alertMessage = nil } }
        )) {
            if model.offerRespring {
                Button(L("Refresh SpringBoard")) { model.alertMessage = nil; model.offerRespring = false; app.respring() }
                Button(L("Later"), role: .cancel) { model.alertMessage = nil; model.offerRespring = false }
            } else {
                Button(L("OK")) { model.alertMessage = nil }
            }
        } message: {
            Text(model.alertMessage ?? "")
        }
    }
}
