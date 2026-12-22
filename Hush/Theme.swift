// SPDX-FileCopyrightText: 2026 apoorvachandarp
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

// Colours and surfaces from the Hush canvas design.
extension Color {
    /// A colour with separate light and dark appearances.
    init(light: Color, dark: Color) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light) })
    }

    /// Main text and icons.
    static let ink = Color(light: Color(red: 30 / 255, green: 42 / 255, blue: 34 / 255),
                           dark: Color(red: 230 / 255, green: 236 / 255, blue: 228 / 255))
    /// Always dark, for text on white in screens that keep their own palette (Calm).
    static let inkFixed = Color(red: 30 / 255, green: 42 / 255, blue: 34 / 255)
    /// Solid surfaces: selected pills, discs, the orb centre.
    static let surface = Color(light: .white, dark: Color(red: 52 / 255, green: 64 / 255, blue: 56 / 255))
    static let paper = Color(light: Color(red: 217 / 255, green: 222 / 255, blue: 213 / 255),
                             dark: Color(red: 20 / 255, green: 26 / 255, blue: 22 / 255))
    static let sage = Color(red: 140 / 255, green: 172 / 255, blue: 132 / 255)
    static let sageLight = Color(red: 150 / 255, green: 182 / 255, blue: 148 / 255)
    static let rose = Color(red: 214 / 255, green: 168 / 255, blue: 178 / 255)
    static let mist = Color(red: 196 / 255, green: 200 / 255, blue: 190 / 255)
    static let sky = Color(red: 170 / 255, green: 186 / 255, blue: 206 / 255)
    static let leaf = Color(red: 63 / 255, green: 143 / 255, blue: 90 / 255)
    static let shadowTint = Color(light: Color(red: 70 / 255, green: 90 / 255, blue: 70 / 255), dark: .black)
    /// Soft light used for glows and hairlines.
    static let glowLight = Color(light: .white, dark: Color(white: 1, opacity: 0.12))
}

extension ShapeStyle where Self == Color {
    static var ink72: Color { .ink.opacity(0.72) }
}

/// The soft, blurred colour fields behind every screen (positions match the canvas).
struct SoftBackground: View {
    var top: Color
    var base: Color = .paper
    var bottom: Color = .sage
    var glow: Color = .glowLight.opacity(0.55)
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                base
                Circle().fill(top.opacity(scheme == .dark ? 0.42 : 0.9))
                    .frame(width: w * 1.08, height: w * 1.08)
                    .blur(radius: 60)
                    .position(x: w * 0.87, y: w * 0.23)
                Circle().fill(bottom.opacity(scheme == .dark ? 0.38 : 0.85))
                    .frame(width: w * 1.18, height: w * 1.18)
                    .blur(radius: 70)
                    .position(x: w * 0.08, y: h - w * 0.23)
                Circle().fill(glow)
                    .frame(width: w * 0.77, height: w * 0.77)
                    .blur(radius: 60)
                    .position(x: w * 0.49, y: h * 0.51)
            }
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.6), value: top)
        .animation(.easeInOut(duration: 0.6), value: base)
        .accessibilityHidden(true)
    }
}

/// Frosted white glass: a light material under a white tint, a bright hairline and a soft tinted shadow.
struct Glass: ViewModifier {
    var radius: CGFloat
    var tint: Double = 0.40
    var dark = false
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let dark = dark || scheme == .dark
        content
            .background(shape.fill(.white.opacity(dark ? tint * 0.35 : tint)))
            .background {
                if !dark { shape.fill(.ultraThinMaterial) }
            }
            .overlay(shape.strokeBorder(.white.opacity(dark ? 0.28 : 0.65), lineWidth: 1))
            .shadow(color: (dark ? Color.black : .shadowTint).opacity(dark ? 0.2 : 0.12), radius: 16, y: 12)
    }
}

extension View {
    func glass(_ radius: CGFloat = 28, tint: Double = 0.40, dark: Bool = false) -> some View {
        modifier(Glass(radius: radius, tint: tint, dark: dark))
    }
}

extension Color {
    /// Text on a selected (ink-filled) control.
    static let onInk = Color.surface
}

/// A glass row with a standard iOS switch. Used on every screen so switches look the same.
struct GlassToggleRow: View {
    let title: String
    let detail: String
    @Binding var isOn: Bool
    var dark = false

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.medium))
                Text(detail).font(.caption)
                    .foregroundStyle(dark ? Color.white.opacity(0.84) : .ink72)
            }
        }
        .tint(.leaf)
        .padding(.horizontal, 20)
        .frame(minHeight: 64)
        .glass(32, dark: dark)
    }
}

/// Round glass icon button (44 pt), like the canvas header buttons.
struct GlassIconButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .frame(width: 44, height: 44)
                .glass(22)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// A white circle with a soft shadow, used inside primary pills.
struct WhiteDisc: View {
    let symbol: String
    var size: CGFloat = 48
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 18, weight: .medium))
            .frame(width: size, height: size)
            .background(Circle().fill(Color.surface))
            .shadow(color: .shadowTint.opacity(0.18), radius: 8, y: 6)
    }
}

extension NoiseMode {
    var blob: Color {
        switch self {
        case .anc: return .sageLight
        case .ambient: return .rose
        case .off: return .mist
        }
    }

    var wash: Color {
        switch self {
        case .anc: return Color(red: 120 / 255, green: 160 / 255, blue: 120 / 255).opacity(0.30)
        case .ambient: return Color(red: 214 / 255, green: 160 / 255, blue: 172 / 255).opacity(0.35)
        case .off: return .glowLight.opacity(0.35)
        }
    }

    var glow: Color {
        switch self {
        case .anc: return Color(red: 110 / 255, green: 160 / 255, blue: 110 / 255).opacity(0.55)
        case .ambient: return Color(red: 214 / 255, green: 150 / 255, blue: 165 / 255).opacity(0.55)
        case .off: return .glowLight.opacity(0.6)
        }
    }

    var icon: String {
        switch self {
        case .anc: return "dot.radiowaves.left.and.right"
        case .ambient: return "waveform"
        case .off: return "circle.slash"
        }
    }

    var blurb: String {
        switch self {
        case .anc: return "Blocks out the world around you. Works when both earbuds are in your ears."
        case .ambient: return "Lets voices and traffic through, so you can hear around you without taking your earbuds out."
        case .off: return "Earbuds pass sound through naturally. Choose ANC for quiet, or Ambient to hear around you."
        }
    }
}
