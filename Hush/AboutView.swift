// SPDX-FileCopyrightText: 2026 apoorvachandarp
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct AboutView: View {
    @EnvironmentObject var buds: BudsManager
    @AppStorage("developerUnlocked") private var developerUnlocked = false
    @AppStorage("appearance") private var appearance = "system"
    @State private var taps = 0
    @State private var lastTap = Date.distantPast
    @State private var tapHint: String?
    @State private var showLab = false

    private let tapsNeeded = 6

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }
    private var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }

    var body: some View {
        ZStack {
            SoftBackground(top: .sky)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("About")
                        .font(.system(.largeTitle, weight: .medium)).tracking(-1)
                        .padding(.top, 8)
                    Text("Noise control for Galaxy Buds on iPhone.")
                        .font(.subheadline).foregroundStyle(.ink72)
                        .padding(.top, 4)

                    VStack(spacing: 0) {
                        row("App", value: "Hush")
                        divider
                        row("Version", value: version)
                        divider
                        Button(action: tappedBuild) {
                            row("Build", value: build)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint(developerUnlocked ? "" : "Tap repeatedly to unlock developer options")
                        divider
                        row("Earbuds", value: "Buds4 Pro · \(buds.status.text)")
                    }
                    .glass(24)
                    .padding(.top, 20)

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Appearance").font(.subheadline.weight(.medium))
                        Picker("Appearance", selection: $appearance) {
                            Text("System").tag("system")
                            Text("Light").tag("light")
                            Text("Dark").tag("dark")
                        }
                        .pickerStyle(.segmented)
                    }
                    .padding(16)
                    .glass(24)
                    .padding(.top, 16)

                    if let tapHint {
                        Text(tapHint).font(.footnote).foregroundStyle(.ink72)
                            .padding(.top, 8).padding(.horizontal, 4)
                            .transition(.opacity)
                    }

                    if developerUnlocked {
                        VStack(spacing: 0) {
                            Button { showLab = true } label: {
                                HStack(spacing: 16) {
                                    Image(systemName: "ladybug").frame(width: 20)
                                    Text("Bluetooth lab")
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.ink72)
                                }
                                .padding(.horizontal, 16).frame(minHeight: 56).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            divider
                            Button {
                                withAnimation { developerUnlocked = false }
                            } label: {
                                HStack(spacing: 16) {
                                    Image(systemName: "eye.slash").frame(width: 20)
                                    Text("Hide developer options")
                                    Spacer()
                                }
                                .padding(.horizontal, 16).frame(minHeight: 56).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        .glass(24)
                        .padding(.top, 16)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("How it works").font(.subheadline.weight(.medium))
                        Text("Hush keeps a direct Bluetooth link to your Buds for controls such as noise cancelling, ambient sound and the equalizer. Music and calls still go through iPhone Bluetooth as usual.")
                            .font(.footnote).foregroundStyle(.ink72)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glass(24)
                    .padding(.top, 16)

                    Text("Hush is not made by or affiliated with Samsung. Galaxy Buds is a trademark of Samsung Electronics. Thanks to the open-source GalaxyBudsClient project for documenting the Buds protocol.")
                        .font(.caption).foregroundStyle(.ink72)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 16).padding(.horizontal, 4)

                    Text("Copyright © 2026 apoorvachandarp. Hush is free software under the [GNU GPL, version 3](https://www.gnu.org/licenses/gpl-3.0.html). You may share and change it under those terms. It comes with no warranty. [Source code](https://github.com/apoorvachandarp/Hush)")
                        .font(.caption).foregroundStyle(.ink72)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 8).padding(.horizontal, 4)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 110)
            }
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(Color.ink)
        .animation(.easeInOut(duration: 0.25), value: developerUnlocked)
        .animation(.easeInOut(duration: 0.2), value: tapHint)
        .sensoryFeedback(.success, trigger: developerUnlocked) { _, new in new }
        .sheet(isPresented: $showLab) { DebugView() }
    }

    private var divider: some View { Divider().padding(.leading, 16) }

    private func row(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundStyle(.ink72).monospacedDigit()
        }
        .font(.subheadline)
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }

    private func tappedBuild() {
        if developerUnlocked { tapHint = "Developer options are already on."; return }
        let now = Date()
        taps = now.timeIntervalSince(lastTap) < 2 ? taps + 1 : 1
        lastTap = now
        let left = tapsNeeded - taps
        if left <= 0 {
            taps = 0
            withAnimation { developerUnlocked = true }
            tapHint = "Developer options are on."
        } else if taps >= 3 {
            tapHint = left == 1 ? "1 more tap to turn on developer options." : "\(left) more taps to turn on developer options."
        }
    }
}
