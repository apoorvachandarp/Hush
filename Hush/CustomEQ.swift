// SPDX-FileCopyrightText: 2026 apoorvachandarp
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

/// A user-made equalizer curve: 9 bands (62 Hz–16 kHz), each −10…+10.
struct CustomCurve: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var gains: [Int]
}

/// Up to 5 named custom curves, kept on the phone. The buds hold one custom curve at a time;
/// Hush sends whichever one is selected.
@MainActor
final class CustomEQStore: ObservableObject {
    static let maxSlots = 5
    private static let curvesKey = "customCurves"
    private static let activeKey = "activeCustom"

    @Published private(set) var curves: [CustomCurve] = []
    /// The selected custom curve, or nil when a built-in preset is selected.
    @Published private(set) var activeID: UUID?

    init() {
        let d = UserDefaults.standard
        if let data = d.data(forKey: Self.curvesKey),
           let saved = try? JSONDecoder().decode([CustomCurve].self, from: data) {
            curves = saved
        }
        if let s = d.string(forKey: Self.activeKey), let id = UUID(uuidString: s), curves.contains(where: { $0.id == id }) {
            activeID = id
        }
        #if targetEnvironment(simulator)
        // Screenshot helper: -demoCurves YES adds two sample curves and selects the first.
        if d.bool(forKey: "demoCurves"), curves.isEmpty {
            curves = [CustomCurve(name: "Custom 1", gains: [0, 6, -8, 4, 0, 0, 0, 0, 0]),
                      CustomCurve(name: "Gym", gains: [7, 5, 2, 0, -1, 0, 2, 4, 5])]
            activeID = curves[0].id
        }
        #endif
    }

    var active: CustomCurve? { curves.first { $0.id == activeID } }
    var isFull: Bool { curves.count >= Self.maxSlots }
    /// The curve the Custom button brings back: the selected one, else the newest.
    var lastUsed: CustomCurve? { active ?? curves.last }

    /// Makes a new curve named "Custom N" and selects it. Nil when all slots are used.
    func create(_ gains: [Int]) -> CustomCurve? {
        guard !isFull else { return nil }
        let used = Set(curves.map(\.name))
        let n = (1...).first { !used.contains("Custom \($0)") }!
        let c = CustomCurve(name: "Custom \(n)", gains: gains)
        curves.append(c)
        activeID = c.id
        save()
        return c
    }

    func update(_ id: UUID, gains: [Int]) {
        guard let i = curves.firstIndex(where: { $0.id == id }) else { return }
        curves[i].gains = gains
        save()
    }

    func rename(_ id: UUID, to name: String) {
        let clean = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(24))
        guard !clean.isEmpty, let i = curves.firstIndex(where: { $0.id == id }) else { return }
        curves[i].name = clean
        save()
    }

    func delete(_ id: UUID) {
        curves.removeAll { $0.id == id }
        if activeID == id { activeID = nil }
        save()
    }

    func select(_ id: UUID?) {
        activeID = id
        save()
    }

    private func save() {
        let d = UserDefaults.standard
        d.set(try? JSONEncoder().encode(curves), forKey: Self.curvesKey)
        d.set(activeID?.uuidString, forKey: Self.activeKey)
    }
}

extension EQPreset {
    /// Approximate shape of each Samsung preset on the custom scale (−10…+10), for display
    /// and as the starting point when the user edits a preset.
    var levels: [Int] {
        switch self {
        case .off: return [0, 0, 0, 0, 0, 0, 0, 0, 0]
        case .bassBoost: return [8, 6, 4, 1, 0, 0, 0, 0, 0]
        case .soft: return [2, 1, 0, 0, 0, -2, -3, -4, -5]
        case .dynamic: return [6, 4, 0, -2, 0, 2, 3, 4, 4]
        case .clear: return [-2, -1, 0, 2, 3, 4, 4, 3, 1]
        case .trebleBoost: return [0, 0, 0, 0, 0, 2, 4, 7, 8]
        }
    }

    var icon: String {
        switch self {
        case .off: return "circle.slash"
        case .bassBoost: return "speaker.wave.2"
        case .soft: return "leaf"
        case .dynamic: return "bolt"
        case .clear: return "sparkle"
        case .trebleBoost: return "chart.line.uptrend.xyaxis"
        }
    }

    var blurb: String {
        switch self {
        case .off: return "Just as the music was mixed"
        case .bassBoost: return "Deeper, fuller lows"
        case .soft: return "Gentle and warm for long sessions"
        case .dynamic: return "Punchy lows and crisp highs"
        case .clear: return "Voices and podcasts up front"
        case .trebleBoost: return "More sparkle and detail"
        }
    }
}

/// A smooth curve through 9 band points with a soft filled area, and draggable points.
struct CurveEditor: View {
    let gains: [Int]
    var compact = false
    var onChange: ((Int, Int) -> Void)? = nil

    @State private var band: Int?
    static let bandNames = ["62", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"]
    static let rose = Color(red: 0.71, green: 0.38, blue: 0.48)

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let pad: CGFloat = compact ? 3 : 12
            let pts = gains.enumerated().map { i, v in
                CGPoint(x: w * (CGFloat(i) + 0.5) / 9, y: h / 2 - CGFloat(v) / 10 * (h / 2 - pad))
            }
            ZStack {
                if !compact {
                    Path { p in p.move(to: CGPoint(x: 0, y: h / 2)); p.addLine(to: CGPoint(x: w, y: h / 2)) }
                        .stroke(Color.ink.opacity(0.2), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                    Self.smooth(pts, closeTo: h)
                        .fill(LinearGradient(colors: [Self.rose.opacity(0.35), Color.leaf.opacity(0.05)],
                                             startPoint: .top, endPoint: .bottom))
                }
                Self.smooth(pts, closeTo: nil)
                    .stroke(Self.rose, style: StrokeStyle(lineWidth: compact ? 1.8 : 2.4, lineCap: .round, lineJoin: .round))
                if !compact {
                    ForEach(0..<pts.count, id: \.self) { i in
                        let size: CGFloat = band == i ? 24 : 18
                        Circle().fill(Color.surface)
                            .overlay(Circle().strokeBorder(Self.rose, lineWidth: 2.5))
                            .frame(width: size, height: size)
                            .shadow(color: .shadowTint.opacity(band == i ? 0.25 : 0), radius: 6, y: 3)
                            .position(pts[i])
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture(onChange == nil ? nil : DragGesture(minimumDistance: 0)
                .onChanged { g in
                    if band == nil { band = min(max(Int(g.startLocation.x / (w / 9)), 0), 8) }
                    let v = Int(((h / 2 - g.location.y) / (h / 2 - pad) * 10).rounded())
                    onChange?(band!, min(max(v, -10), 10))
                }
                .onEnded { _ in band = nil })
            .animation(.spring(duration: 0.2), value: band)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityHidden(onChange == nil)
    }

    /// Catmull-Rom spline through the points; optionally closed down to `closeTo` for filling.
    static func smooth(_ p: [CGPoint], closeTo bottom: CGFloat?) -> Path {
        Path { path in
            guard let first = p.first else { return }
            path.move(to: first)
            for i in 0..<(p.count - 1) {
                let p0 = p[max(i - 1, 0)], p1 = p[i], p2 = p[i + 1], p3 = p[min(i + 2, p.count - 1)]
                path.addCurve(to: p2,
                              control1: CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6),
                              control2: CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6))
            }
            if let bottom, let last = p.last {
                path.addLine(to: CGPoint(x: last.x, y: bottom))
                path.addLine(to: CGPoint(x: first.x, y: bottom))
                path.closeSubpath()
            }
        }
    }
}
