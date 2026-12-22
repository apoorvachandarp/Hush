// SPDX-FileCopyrightText: 2026 apoorvachandarp
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct FindView: View {
    @EnvironmentObject var buds: BudsManager
    @State private var showNotConnected = false

    private var left: Proximity { Proximity(rssi: buds.signal[.left]) }
    private var right: Proximity { Proximity(rssi: buds.signal[.right]) }
    /// One circle unless both buds are detected at different distances.
    /// (Hush usually links to one bud only, so the other often reads "not seen".)
    private var together: Bool { left == right || left == .unknown || right == .unknown }
    /// The single reading to show, or the bud that's harder to find.
    private var lead: Proximity { max(left, right) }

    var body: some View {
        ZStack {
            SoftBackground(top: lead.color)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Find")
                        .font(.system(.largeTitle, weight: .medium)).tracking(-1)
                        .padding(.top, 8)
                    Text("Green is close, red is far. Walk toward green.")
                        .font(.subheadline).foregroundStyle(.ink72)
                        .padding(.top, 4)

                    signalCard.padding(.top, 16)

                    if let seen = buds.lastSeen, buds.status != .connected {
                        HStack(spacing: 12) {
                            Image(systemName: "clock").font(.subheadline)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Last connected \(seen.formatted(date: .omitted, time: .shortened))")
                                    .font(.subheadline.weight(.medium))
                                Text(seen.formatted(.relative(presentation: .named)))
                                    .font(.footnote).foregroundStyle(.ink72)
                            }
                            Spacer()
                        }
                        .padding(16)
                        .glass(24)
                        .padding(.top, 12)
                    }

                    ringButton.padding(.top, 16)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 110)
            }
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(Color.ink)
        .onAppear { buds.tracksProximity = true }
        .onDisappear { buds.tracksProximity = false }
        .notConnectedAlert($showNotConnected)
        .animation(.easeInOut(duration: 0.6), value: left)
        .animation(.easeInOut(duration: 0.6), value: right)
    }

    // MARK: Signal card

    private var signalCard: some View {
        VStack(spacing: 0) {
            if together {
                radar(lead, scale: 1, label: nil).frame(height: 248)
                caption(title: lead.label, detail: lead.hint)
            } else {
                HStack(spacing: 0) {
                    VStack(spacing: 8) {
                        radar(left, scale: 0.6, label: "L").frame(height: 168)
                        sideCaption("Left", left)
                    }
                    .frame(maxWidth: .infinity)
                    Rectangle().fill(Color.glowLight.opacity(0.5)).frame(width: 1).padding(.vertical, 24)
                    VStack(spacing: 8) {
                        radar(right, scale: 0.6, label: "R").frame(height: 168)
                        sideCaption("Right", right)
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.top, 8)
                caption(title: "Your earbuds are apart", detail: "Find the redder one first, then the other.")
            }
        }
        .background(
            RadialGradient(colors: [lead.color.opacity(0.35), .clear],
                           center: UnitPoint(x: 0.5, y: 0.4), startRadius: 0, endRadius: 240)
        )
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        .glass(32)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(together
            ? "\(lead.label). \(lead.hint)"
            : "Left earbud \(left.label.lowercased()). Right earbud \(right.label.lowercased()).")
    }

    /// Rings with a glowing orb whose size and colour show the distance step.
    private func radar(_ p: Proximity, scale s: CGFloat, label: String?) -> some View {
        ZStack {
            ForEach([232, 172, 112], id: \.self) { d in
                Circle().strokeBorder(Color.glowLight.opacity(0.65), lineWidth: 1)
                    .frame(width: CGFloat(d) * s, height: CGFloat(d) * s)
            }
            let size = max(p.orb * s, p == .unknown ? 0 : 72)   // keep colour visible around the disc
            Circle()
                .fill(RadialGradient(colors: [p.color, p.color.opacity(0.15)],
                                     center: .center, startRadius: 0, endRadius: size / 2))
                .frame(width: size, height: size)
                .shadow(color: p.color.opacity(0.7), radius: 32 * s)
            Group {
                if let label {
                    Text(label).font(.system(size: 17, weight: .semibold))
                } else {
                    Image(systemName: "earbuds").font(.system(size: 20, weight: .medium))
                }
            }
            .frame(width: 48 * max(s, 0.8), height: 48 * max(s, 0.8))
            .background(Circle().fill(Color.surface))
            .shadow(color: .shadowTint.opacity(0.2), radius: 8, y: 6)
        }
    }

    private func caption(title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.title3.weight(.medium))
            Text(detail).font(.footnote).foregroundStyle(.ink72)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
    }

    private func sideCaption(_ side: String, _ p: Proximity) -> some View {
        HStack(spacing: 6) {
            Circle().fill(p.color).frame(width: 8, height: 8)
            Text("\(side) · \(p.label)").font(.footnote.weight(.medium))
        }
        .padding(.bottom, 12)
    }

    private var ringButton: some View {
        HStack(spacing: 12) {
            Text("Take your earbuds out first. The sound is loud.")
                .font(.footnote).foregroundStyle(.ink72)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button {
                if buds.isRinging { buds.stopRinging() }
                else if !buds.startRinging() { showNotConnected = true }
            } label: {
                HStack(spacing: 16) {
                    Text(buds.isRinging ? "Stop sound" : "Play sound").font(.subheadline.weight(.medium))
                        .lineLimit(1).fixedSize()
                    WhiteDisc(symbol: buds.isRinging ? "stop.fill" : "speaker.wave.3")
                }
                .padding(.leading, 20).padding(.trailing, 8)
                .frame(height: 64)
                .background(Capsule().fill(buds.isRinging ? Color.rose.opacity(0.8) : .clear))
                .glass(32)
            }
            .buttonStyle(.plain)
        }
    }
}

extension Proximity: Comparable {
    private var rank: Int {
        switch self {
        case .unknown: return 0
        case .here: return 1
        case .near: return 2
        case .far: return 3
        case .veryFar: return 4
        }
    }
    /// "Greater" means farther away, so max() picks the bud that's harder to find.
    static func < (a: Proximity, b: Proximity) -> Bool { a.rank < b.rank }

    var color: Color {
        switch self {
        case .unknown: return .mist
        case .here: return Color(red: 92 / 255, green: 178 / 255, blue: 108 / 255)
        case .near: return Color(red: 236 / 255, green: 198 / 255, blue: 80 / 255)
        case .far: return Color(red: 236 / 255, green: 142 / 255, blue: 72 / 255)
        case .veryFar: return Color(red: 218 / 255, green: 86 / 255, blue: 78 / 255)
        }
    }

    var orb: CGFloat {
        switch self {
        case .unknown: return 48
        case .veryFar: return 72
        case .far: return 110
        case .near: return 156
        case .here: return 200
        }
    }
}
