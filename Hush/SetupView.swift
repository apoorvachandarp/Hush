// SPDX-FileCopyrightText: 2026 apoorvachandarp
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

/// One-time setup. iOS hides the Buds from apps while they're paired, so Hush connects once
/// with the Buds forgotten, remembers them, and then the Buds are paired for audio again.
struct SetupView: View {
    @EnvironmentObject var buds: BudsManager
    @Environment(\.dismiss) private var dismiss
    @State private var step = 1

    var body: some View {
        ZStack {
            SoftBackground(top: step == 3 ? .sageLight : .rose)
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Spacer()
                    Button("Not now") {
                        buds.cancelSetup()
                        dismiss()
                    }
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 16).frame(height: 44)
                    .glass(22)
                    .buttonStyle(.plain)
                }
                Text("Connect your Buds")
                    .font(.system(.largeTitle, weight: .medium)).tracking(-1)
                    .padding(.top, 24)
                Text("A one-time setup so Hush can control noise cancelling. Takes about a minute.")
                    .font(.subheadline).foregroundStyle(.ink72)
                    .padding(.top, 8)

                VStack(spacing: 12) {
                    stepCard(1, title: "Forget the Buds on this iPhone",
                             detail: "Open Settings → Bluetooth, tap ⓘ next to your Buds, then Forget This Device.")
                    stepCard(2, title: "Let Hush find them",
                             detail: "Put the Buds in your ears. If nothing happens within 20 seconds, put them in pairing mode.")
                    stepCard(3, title: "Pair them for audio again",
                             detail: "Back in Settings → Bluetooth, tap your Buds. Hush stays connected for controls.")
                }
                .padding(.top, 24)

                Spacer()
                primaryButton
            }
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .padding(.bottom, 16)
        }
        .foregroundStyle(Color.ink)
        .onChange(of: buds.setupPhase) { _, phase in
            if phase == .found { withAnimation { step = 3 } }
        }
        .onAppear { if buds.setupPhase == .found { step = 3 } }
    }

    @ViewBuilder
    private func stepCard(_ n: Int, title: String, detail: String) -> some View {
        let done = n < step
        let current = n == step
        HStack(alignment: .top, spacing: 16) {
            ZStack {
                Circle().fill(current ? Color.ink : Color.surface.opacity(done ? 0.9 : 0.5))
                if done {
                    Image(systemName: "checkmark").font(.footnote.weight(.bold))
                } else if current && n == 2 && buds.setupPhase == .searching {
                    ProgressView().tint(Color.surface)
                } else {
                    Text("\(n)").font(.subheadline.weight(.medium))
                        .foregroundStyle(current ? Color.surface : .ink)
                }
            }
            .frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.medium))
                Text(detail).font(.footnote).foregroundStyle(.ink72)
                    .fixedSize(horizontal: false, vertical: true)
                if current && n == 2 && buds.setupPhase == .searching {
                    Text("Looking for your Buds…").font(.footnote.weight(.medium)).padding(.top, 4)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .glass(24, tint: current ? 0.6 : 0.35)
        .opacity(n > step ? 0.6 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityValue(done ? "Done" : (current ? "Current step" : ""))
    }

    @ViewBuilder
    private var primaryButton: some View {
        switch step {
        case 1:
            pill("I've forgotten them", symbol: "arrow.right") {
                withAnimation { step = 2 }
                buds.beginSetup()
            }
        case 2:
            pill("Searching…", symbol: "antenna.radiowaves.left.and.right") {}
                .disabled(true)
                .opacity(0.7)
        default:
            pill("Done", symbol: "checkmark") {
                buds.cancelSetup()
                dismiss()
            }
        }
    }

    private func pill(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Text(title).font(.headline)
                Spacer()
                WhiteDisc(symbol: symbol)
            }
            .padding(.leading, 24).padding(.trailing, 8)
            .frame(height: 64)
            .glass(32, tint: 0.55)
        }
        .buttonStyle(.plain)
    }
}
