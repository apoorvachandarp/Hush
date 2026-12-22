// SPDX-FileCopyrightText: 2026 apoorvachandarp
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct DebugView: View {
    @ObservedObject private var lab = DebugLab.shared

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Status", value: lab.state)
                    LabeledContent("Connected", value: lab.connectedNames.isEmpty ? "none" : lab.connectedNames.joined(separator: ", "))
                    LabeledContent("Control channel", value: lab.controlReady > 0 ? "ready on \(lab.controlReady)" : "not open")
                }

                Section("Ways to connect") {
                    ForEach(DebugLab.Method.allCases) { m in
                        Button { lab.run(m) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(m.title).font(.subheadline.weight(.semibold))
                                Text(m.detail).font(.caption).foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                    if lab.scanning { Button("Stop scanning", role: .destructive) { lab.stopScan() } }
                }

                Section {
                    Toggle("Fast reconnect (retry + nudge every 4 s)", isOn: $lab.fastReconnect)
                    Toggle("Auto-reconnect (iOS keeps reconnecting)", isOn: $lab.autoReconnect)
                    Toggle("Transport bridging", isOn: $lab.transportBridging)
                    Toggle("Connect to “… LE” pairing signal", isOn: $lab.connectToLEName)
                    Picker("Send on connect", selection: $lab.autoSend) {
                        Text("Nothing").tag(NoiseMode?.none)
                        ForEach(NoiseMode.allCases) { Text($0.short).tag(NoiseMode?.some($0)) }
                    }
                } header: {
                    Text("Options")
                } footer: {
                    Text("Options apply to the next connection. “Send on connect” fires the moment the control channel opens.")
                }

                Section {
                    if lab.headTracking {
                        Button("Stop head tracking", role: .destructive) { lab.stopHeadTracking() }
                    } else {
                        Button("Start head tracking test") { lab.startHeadTracking() }
                    }
                    Button("Ask buds if worn") { lab.askWear() }
                    LabeledContent("Samples", value: "\(lab.headSamples)  (\(lab.headRate)/s)")
                    if let a = lab.headAngles {
                        LabeledContent("Turn (yaw)", value: String(format: "%.0f°", a.yaw))
                        LabeledContent("Nod (pitch)", value: String(format: "%.0f°", a.pitch))
                        LabeledContent("Tilt (roll)", value: String(format: "%.0f°", a.roll))
                    }
                    if let w = lab.headWorn { LabeledContent("Worn", value: w ? "Yes" : "No") }
                } header: {
                    Text("Head tracking")
                } footer: {
                    Text("Wear both buds. Start, then turn your head slowly. If the angles move, the buds are sending head motion to this iPhone.")
                }

                Section("Commands") {
                    HStack {
                        ForEach(NoiseMode.allCases) { m in
                            Button(m.short) { lab.sendMode(m) }
                                .buttonStyle(.bordered).frame(maxWidth: .infinity)
                        }
                    }
                    Button("Reconnect now") { lab.reconnectNow() }
                    Button("Say hello (manager info)") { lab.sendHello() }
                    Button("Read battery") { lab.readBattery() }
                    Button("Ask iOS to pair (read protected data)") { lab.requestPairing() }
                    Button("Disconnect all", role: .destructive) { lab.disconnectAll() }
                    Button("Forget saved IDs", role: .destructive) { lab.forgetSaved() }
                }

                Section {
                    ForEach(lab.entries.reversed()) { e in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(e.kind.rawValue)
                                .font(.caption2.weight(.bold).monospaced())
                                .foregroundStyle(color(e.kind))
                                .frame(width: 44, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(e.text).font(.caption.monospaced())
                                Text(e.time.formatted(.dateTime.hour().minute().second()))
                                    .font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text("Log (newest first)")
                        Spacer()
                        Button("Clear") { lab.clear() }.font(.caption)
                    }
                }
            }
            .navigationTitle("Bluetooth lab")
            .toolbar { ShareLink(item: lab.exportText) }
            .onAppear { lab.start() }
        }
    }

    private func color(_ k: DebugLab.Kind) -> Color {
        switch k {
        case .info: return .secondary
        case .adv: return .blue
        case .conn: return .green
        case .gatt: return .teal
        case .pair: return .purple
        case .tx: return .orange
        case .rx: return .pink
        case .err: return .red
        }
    }
}
