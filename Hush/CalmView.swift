// SPDX-FileCopyrightText: 2026 apoorvachandarp
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct CalmView: View {
    @EnvironmentObject var noise: NoisePlayer
    @EnvironmentObject var buds: BudsManager
    @AppStorage("quietTheRoom") private var quietTheRoom = true

    private let timers: [(String, Int)] = [("15 min", 15), ("30 min", 30), ("1 hour", 60), ("Always", 0)]

    var body: some View {
        ZStack {
            SoftBackground(top: noise.kind.accent, base: noise.kind.base, bottom: noise.kind.accent2,
                           glow: .black.opacity(0.25))
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Calm")
                        .font(.system(.largeTitle, weight: .medium)).tracking(-1)
                        .padding(.top, 8)
                    Text("Endless sound to slow down or fall asleep.")
                        .font(.subheadline).foregroundStyle(.white.opacity(0.84))
                        .padding(.top, 4)

                    hero.padding(.top, 20)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                        ForEach(NoisePlayer.Kind.allCases) { kind in tile(kind) }
                    }
                    .padding(.top, 16)

                    Text("Sleep timer").font(.subheadline.weight(.medium)).padding(.top, 16)
                    HStack(spacing: 8) {
                        ForEach(timers, id: \.1) { label, minutes in
                            let on = noise.sleepMinutes == minutes
                            Button {
                                noise.sleepMinutes = minutes
                                noise.restartSleepTimer()
                            } label: {
                                Text(label).font(.footnote.weight(.medium))
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .foregroundStyle(on ? Color.inkFixed : .white)
                                    .background(Capsule().fill(on ? Color.white : .white.opacity(0.10)))
                                    .overlay(Capsule().strokeBorder(.white.opacity(0.3), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    .padding(.top, 8)

                    GlassToggleRow(title: "360 sound", detail: "Places the sound around you",
                                   isOn: $noise.surround, dark: true)
                        .padding(.top, 16)
                    controls.padding(.top, 8)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 110)
            }
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(.white)
    }

    private var hero: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(.white.opacity(0.08))
                    .overlay(Circle().strokeBorder(.white.opacity(0.45), lineWidth: 1))
                    .frame(width: 76, height: 76)
                Circle().fill(.white.opacity(0.12))
                    .overlay(Circle().strokeBorder(.white.opacity(0.6), lineWidth: 1))
                    .frame(width: 56, height: 56)
                Circle().fill(.white).frame(width: 40, height: 40)
                    .shadow(color: .white.opacity(0.45), radius: 20)
                Image(systemName: noise.kind.symbol)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(Color.inkFixed)
                    .symbolEffect(.pulse, options: .repeating, isActive: noise.isPlaying)
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(status).font(.caption).foregroundStyle(.white.opacity(0.84))
                Text(noise.kind.longTitle).font(.headline).lineLimit(1).minimumScaleFactor(0.85)
                Text(noise.kind.detail).font(.footnote).foregroundStyle(.white.opacity(0.84))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            playButton
        }
        .padding(20)
        .frame(minHeight: 148)
        .glass(32, dark: true)
    }

    private var status: String {
        guard noise.isPlaying else { return "Paused" }
        if let end = noise.endsAt { return "Playing · fades out at \(end.formatted(date: .omitted, time: .shortened))" }
        return "Playing · no timer"
    }

    private func tile(_ kind: NoisePlayer.Kind) -> some View {
        let on = noise.kind == kind
        return Button {
            noise.kind = kind
            if !noise.isPlaying { start() }
        } label: {
            VStack(spacing: 8) {
                Image(systemName: kind.symbol).font(.system(size: 20, weight: .medium))
                Text(kind.title).font(.caption.weight(.medium))
            }
            .frame(maxWidth: .infinity, minHeight: 76)
            .foregroundStyle(on ? Color.inkFixed : .white)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(on ? Color.white : .clear))
            .glass(22, dark: !on)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(kind.title + " noise")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var controls: some View {
        GlassToggleRow(title: "Quiet the room", detail: "ANC on while playing", isOn: $quietTheRoom, dark: true)
    }

    private var playButton: some View {
        Button { noise.isPlaying ? noise.stop() : start() } label: {
            Image(systemName: noise.isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Color.inkFixed)
                .frame(width: 56, height: 56)
                .background(Circle().fill(.white))
                .shadow(color: .black.opacity(0.3), radius: 12, y: 8)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(noise.isPlaying ? "Pause" : "Play")
    }

    private func start() {
        if quietTheRoom { buds.setMode(.anc) }
        noise.play()
    }
}

extension NoisePlayer.Kind {
    var base: Color {
        switch self {
        case .brown: return Color(red: 75 / 255, green: 69 / 255, blue: 64 / 255)
        case .pink: return Color(red: 62 / 255, green: 85 / 255, blue: 82 / 255)
        case .white: return Color(red: 47 / 255, green: 54 / 255, blue: 68 / 255)
        case .fire: return Color(red: 78 / 255, green: 52 / 255, blue: 40 / 255)
        case .thunder: return Color(red: 40 / 255, green: 46 / 255, blue: 60 / 255)
        case .wind: return Color(red: 60 / 255, green: 72 / 255, blue: 76 / 255)
        }
    }
    var accent: Color {
        switch self {
        case .brown: return Color(red: 200 / 255, green: 180 / 255, blue: 160 / 255)
        case .pink: return Color(red: 150 / 255, green: 186 / 255, blue: 176 / 255)
        case .white: return Color(red: 150 / 255, green: 160 / 255, blue: 200 / 255)
        case .fire: return Color(red: 230 / 255, green: 150 / 255, blue: 90 / 255)
        case .thunder: return Color(red: 130 / 255, green: 140 / 255, blue: 190 / 255)
        case .wind: return Color(red: 170 / 255, green: 200 / 255, blue: 205 / 255)
        }
    }
    var accent2: Color {
        switch self {
        case .brown: return Color(red: 170 / 255, green: 186 / 255, blue: 160 / 255).opacity(0.6)
        case .pink: return Color(red: 120 / 255, green: 150 / 255, blue: 170 / 255).opacity(0.7)
        case .white: return Color(red: 190 / 255, green: 160 / 255, blue: 190 / 255).opacity(0.6)
        case .fire: return Color(red: 200 / 255, green: 90 / 255, blue: 60 / 255).opacity(0.6)
        case .thunder: return Color(red: 90 / 255, green: 110 / 255, blue: 150 / 255).opacity(0.7)
        case .wind: return Color(red: 140 / 255, green: 175 / 255, blue: 160 / 255).opacity(0.6)
        }
    }
}
