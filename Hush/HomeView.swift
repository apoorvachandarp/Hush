// SPDX-FileCopyrightText: 2026 apoorvachandarp
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct HomeView: View {
    @EnvironmentObject var buds: BudsManager
    @Binding var tab: AppTab
    @Binding var showSetup: Bool
    @State private var showSettings = false
    @State private var showNotConnected = false
    @State private var showFind = false
    @EnvironmentObject var curves: CustomEQStore
    @State private var showCurves = false
    @State private var renaming = false
    @State private var draftName = ""
    @State private var showFull = false
    @Namespace private var eqNS
    @Namespace private var seg

    var body: some View {
        ZStack {
            SoftBackground(top: buds.mode.blob)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    batteryStrip.padding(.top, 10)
                    modePicker.padding(.top, 10)
                    levelCard.padding(.top, 10)
                    equalizer.padding(.top, 12)
                }
                .padding(.horizontal, 24)
                .padding(.top, 4)
                .padding(.bottom, 84)   // room for the tab bar
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(Color.ink)
        .animation(.easeInOut(duration: 0.35), value: buds.mode)
        .animation(.easeInOut(duration: 0.35), value: buds.equalizer)
        .sensoryFeedback(.selection, trigger: buds.mode)
        .notConnectedAlert($showNotConnected)
        .sheet(isPresented: $showSettings) { SettingsSheet(showSetup: $showSetup) }
        #if targetEnvironment(simulator)
        .task { if UserDefaults.standard.bool(forKey: "showCurves") { try? await Task.sleep(for: .seconds(1)); showCurves = true } }
        #endif
        .sheet(isPresented: $showFind) {
            FindView().presentationDragIndicator(.visible)
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Sound")
                    .font(.system(.largeTitle, weight: .medium)).tracking(-1)
                    .lineLimit(1).fixedSize()
                Text("Noise control and equalizer")
                    .font(.subheadline).foregroundStyle(.ink72)
            }
            .padding(.top, 8)
            Spacer(minLength: 0)
            Button {
                if buds.status == .needsSetup { showSetup = true } else { showSettings = true }
            } label: {
                // Full pill when there's room next to the title; just the status dot otherwise.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        statusDot
                        Text(buds.status.text).fontWeight(.medium).lineLimit(1).fixedSize()
                    }
                    .font(.subheadline)
                    .padding(.horizontal, 14)
                    .frame(height: 40)
                    .glass(20)
                    statusDot
                        .frame(width: 40, height: 40)
                        .glass(20)
                }
            }
            .buttonStyle(.plain)
            .padding(.top, 8)
            .accessibilityLabel("Buds4 Pro, \(buds.status.text)")
            .accessibilityHint(buds.status == .needsSetup ? "Starts setup" : "Opens settings")
        }
    }

    private var statusDot: some View {
        Circle().fill(dotColor).frame(width: 8, height: 8)
            .overlay(Circle().stroke(dotColor.opacity(0.18), lineWidth: 8))
            .padding(.horizontal, 4)
    }

    private var dotColor: Color {
        switch buds.status {
        case .connected: return .leaf
        case .reconnecting, .starting: return .orange
        default: return .red
        }
    }

    // MARK: Hero

    private var batteryStrip: some View {
        HStack(spacing: 8) {
            ForEach(BudSide.allCases) { side in
                LiquidBattery(label: side.rawValue, level: buds.battery[side], charging: buds.charging.contains(side))
            }
            Button { showFind = true } label: {
                Image(systemName: "location")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 48, height: 48)
                    .glass(24)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Find my earbuds")
        }
        .padding(.leading, 18)
        .padding(.trailing, 10)
        .padding(.vertical, 10)
        .glass(28)
    }

    // MARK: Mode picker

    private var modePicker: some View {
        HStack(spacing: 10) {
            ForEach(NoiseMode.allCases) { mode in
                let on = buds.mode == mode
                Button {
                    if !buds.setMode(mode) { showNotConnected = true }
                } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        Image(systemName: mode.tileIcon)
                            .font(.system(size: 22, weight: .medium))
                        Spacer(minLength: 8)
                        Text(mode.short)
                            .font(.headline)
                            .lineLimit(1).minimumScaleFactor(0.8)
                        Text(mode.tagline)
                            .font(.caption)
                            .opacity(0.75)
                            .lineLimit(2, reservesSpace: true)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(on ? Color.onInk : .ink)
                    .padding(14)
                    .frame(maxWidth: .infinity, minHeight: 100, alignment: .topLeading)
                    .background {
                        if on {
                            RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color.ink)
                                .shadow(color: .shadowTint.opacity(0.22), radius: 12, y: 8)
                                .matchedGeometryEffect(id: "selected", in: seg)
                        }
                    }
                    .glass(26)
                    .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(mode.title). \(mode.tagline.replacingOccurrences(of: "\n", with: " "))")
                .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            }
        }
    }

    // MARK: Equalizer

    private var customOn: Bool { curves.active != nil }
    private var shownGains: [Int] { curves.active?.gains ?? buds.equalizer.levels }

    private var equalizer: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Equalizer").font(.subheadline.weight(.medium))
                Spacer()
                Text(customOn ? "Hold Custom for your curves" : "Drag a point to customise")
                    .font(.caption).foregroundStyle(.ink72)
            }
            eqDock.padding(.top, 8)
            eqCard.padding(.top, 10)
        }
        .alert("Rename curve", isPresented: $renaming) {
            TextField("Name", text: $draftName)
            Button("Save") { if let id = curves.activeID { curves.rename(id, to: draftName) } }
            Button("Cancel", role: .cancel) {}
        }
        .alert("All 5 custom slots are used", isPresented: $showFull) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Hold the Custom button to delete a curve, then try again.")
        }
        .sensoryFeedback(.selection, trigger: shownGains)
    }

    private var eqDock: some View {
        HStack(spacing: 0) {
            ForEach(EQPreset.allCases) { p in
                let on = !customOn && buds.equalizer == p
                Button {
                    if buds.setEqualizer(p) { curves.select(nil) } else { showNotConnected = true }
                } label: { dockIcon(p.icon, on: on) }
                .buttonStyle(.plain)
                .accessibilityLabel(p.title)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            dockIcon("slider.vertical.3", on: customOn, badge: curves.curves.count)
                .onTapGesture { tapCustom() }
                .onLongPressGesture(minimumDuration: 0.35) { showCurves = true }
                .sensoryFeedback(.impact(weight: .light), trigger: showCurves) { _, new in new }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Custom, \(curves.curves.count) of \(CustomEQStore.maxSlots) saved")
                .accessibilityAddTraits(customOn ? [.isButton, .isSelected] : .isButton)
                .accessibilityAction { tapCustom() }
                .accessibilityAction(named: "Show custom curves") { showCurves = true }
                .popover(isPresented: $showCurves, arrowEdge: .top) {
                    curveList.presentationCompactAdaptation(.popover)
                }
        }
        .padding(5)
        .glass(30)
        .animation(.spring(duration: 0.35), value: customOn)
        .animation(.spring(duration: 0.35), value: buds.equalizer)
    }

    private func dockIcon(_ symbol: String, on: Bool, badge: Int = 0) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(on ? Color.onInk : .ink)
            .frame(width: 46, height: 46)
            .background {
                if on {
                    Circle().fill(Color.ink)
                        .shadow(color: .shadowTint.opacity(0.22), radius: 8, y: 5)
                        .matchedGeometryEffect(id: "eqSelected", in: eqNS)
                }
            }
            .overlay(alignment: .topTrailing) {
                if badge > 0 {
                    Text("\(badge)")
                        .font(.system(size: 10, weight: .bold)).monospacedDigit()
                        .foregroundStyle(.white)
                        .frame(width: 17, height: 17)
                        .background(Circle().fill(Color.ambientTint))
                        .overlay(Circle().stroke(Color.surface, lineWidth: 1.5))
                        .offset(x: 3, y: -3)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 46)
            .contentShape(Rectangle())
    }

    private var eqCard: some View {
        let g = shownGains
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    if let c = curves.active {
                        Button {
                            draftName = c.name
                            renaming = true
                        } label: {
                            HStack(spacing: 6) {
                                Text(c.name).font(.title2.weight(.semibold)).lineLimit(1)
                                Image(systemName: "pencil").font(.footnote.weight(.semibold)).foregroundStyle(.ink72)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Renames this curve")
                    } else {
                        Text(buds.equalizer.title).font(.title2.weight(.semibold))
                    }
                    Text(customOn ? "Drag a point to shape it" : buds.equalizer.blurb)
                        .font(.footnote).foregroundStyle(.ink72).lineLimit(1)
                }
                Spacer(minLength: 0)
                if customOn {
                    Button("Flat") { setCurve([Int](repeating: 0, count: 9)) }
                        .font(.footnote.weight(.medium))
                        .padding(.horizontal, 14)
                        .frame(height: 34)
                        .overlay(Capsule().stroke(Color.ink.opacity(0.2)))
                        .contentShape(Capsule())
                        .buttonStyle(.plain)
                }
            }
            bandRow(g.map { $0 > 0 ? "+\($0)" : "\($0)" }, strong: true).padding(.top, 14)
            CurveEditor(gains: g) { i, v in editBand(i, v) }
                .frame(height: 112)
                .padding(.top, 2)
                .overlay { bandAccessibility(g) }
            bandRow(CurveEditor.bandNames, strong: false).padding(.top, 4)
        }
        .padding(16)
        .glass(28)
    }

    private func bandRow(_ items: [String], strong: Bool) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, t in
                Text(t)
                    .font(strong ? .caption.weight(.semibold) : .caption2)
                    .foregroundStyle(strong ? Color.ink : .ink72)
                    .monospacedDigit()
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    /// One adjustable VoiceOver element per band.
    private func bandAccessibility(_ g: [Int]) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<9, id: \.self) { i in
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityElement()
                    .accessibilityLabel("\(CurveEditor.bandNames[i]) hertz")
                    .accessibilityValue(g[i] > 0 ? "plus \(g[i])" : "\(g[i])")
                    .accessibilityAdjustableAction { dir in
                        editBand(i, min(max(g[i] + (dir == .increment ? 1 : -1), -10), 10))
                    }
            }
        }
        .allowsHitTesting(false)
    }

    private var curveList: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Custom curves").font(.headline)
                Spacer()
                Text("\(curves.curves.count) of \(CustomEQStore.maxSlots)").font(.footnote).foregroundStyle(.ink72).monospacedDigit()
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 8)
            if curves.curves.isEmpty {
                Text("Drag any point on the curve to make your first one.")
                    .font(.footnote).foregroundStyle(.ink72)
                    .padding(.horizontal, 16).padding(.bottom, 16)
            }
            ForEach(curves.curves) { c in
                let on = c.id == curves.activeID
                HStack(spacing: 4) {
                    Button {
                        curves.select(c.id)
                        sendCurve(c.gains)
                        showCurves = false
                    } label: {
                        HStack(spacing: 12) {
                            CurveEditor(gains: c.gains, compact: true).frame(width: 44, height: 24)
                            Text(c.name).lineLimit(1)
                            Spacer(minLength: 0)
                            if on { Image(systemName: "checkmark").font(.footnote.weight(.semibold)) }
                        }
                        .frame(minHeight: 48)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                    Button(role: .destructive) {
                        withAnimation { deleteCurve(c) }
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 15))
                            .foregroundStyle(.red)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Delete \(c.name)")
                }
                .padding(.leading, 16)
                .padding(.trailing, 4)
                Divider().padding(.leading, 16)
            }
            Text("Tap a curve's name on the card to rename it.")
                .font(.caption).foregroundStyle(.ink72)
                .padding(16)
        }
        .frame(width: 290)
        .foregroundStyle(Color.ink)
    }

    // MARK: Equalizer actions

    private func tapCustom() {
        guard !customOn else { return }
        if let c = curves.lastUsed {
            curves.select(c.id)
            sendCurve(c.gains)
        } else if let c = curves.create(buds.equalizer.levels) {
            sendCurve(c.gains)
        }
    }

    /// Editing a preset makes a new custom curve; editing a custom curve changes it.
    private func editBand(_ i: Int, _ v: Int) {
        var g = shownGains
        guard g[i] != v else { return }
        g[i] = v
        if customOn {
            setCurve(g)
        } else if let c = curves.create(g) {
            sendCurve(c.gains)
        } else if !showFull {
            showFull = true
        }
    }

    private func setCurve(_ g: [Int]) {
        guard let id = curves.activeID else { return }
        curves.update(id, gains: g)
        sendCurve(g)
    }

    private func sendCurve(_ g: [Int]) {
        if !buds.setCustomEqualizer(g), !showNotConnected { showNotConnected = true }
    }

    private func deleteCurve(_ c: CustomCurve) {
        let wasActive = c.id == curves.activeID
        curves.delete(c.id)
        if wasActive { _ = buds.setEqualizer(buds.equalizer) }   // back to the last preset
        if curves.curves.isEmpty { showCurves = false }
    }

    // MARK: Level

    private var levelCard: some View {
        let off = buds.mode == .off
        let isANC = buds.mode != .ambient
        let value = isANC ? buds.ancLevel : buds.ambientLevel
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(off ? "Strength" : isANC ? "Noise cancelling strength" : "Ambient sound level")
                    .font(.subheadline.weight(.medium))
                Spacer()
                Text(off ? "Choose ANC or Ambient" : "\(value + 1) of 5")
                    .font(.footnote).foregroundStyle(.ink72).monospacedDigit()
            }
            StepSlider(value: off ? 0 : value, tint: isANC ? .ancTint : .ambientTint, active: !off) { i in
                let ok = isANC ? buds.setAncLevel(i) : buds.setAmbientLevel(i)
                if !ok { showNotConnected = true }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 6)
        .glass(28)
        .opacity(off ? 0.45 : 1)
        .disabled(off)
        .sensoryFeedback(.selection, trigger: value)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(off ? "Strength, choose ANC or Ambient to adjust" : isANC ? "Noise cancelling strength" : "Ambient sound level")
        .accessibilityValue(off ? "" : "\(value + 1) of 5")
        .accessibilityAdjustableAction { dir in
            guard !off else { return }
            let next = dir == .increment ? value + 1 : value - 1
            _ = isANC ? buds.setAncLevel(next) : buds.setAmbientLevel(next)
        }
    }

}

struct SettingsSheet: View {
    @EnvironmentObject var buds: BudsManager
    @Environment(\.dismiss) private var dismiss
    @Binding var showSetup: Bool
    @State private var confirmForget = false

    var body: some View {
        ZStack {
            SoftBackground(top: .rose)
            VStack(alignment: .leading, spacing: 16) {
                Text("Settings").font(.title2.weight(.medium)).padding(.top, 24)
                HStack(spacing: 8) {
                    Image(systemName: "earbuds")
                    Text("Buds4 Pro").fontWeight(.medium)
                    Text(buds.status.text).foregroundStyle(.ink72)
                    Spacer()
                }
                .font(.subheadline)
                VStack(spacing: 0) {
                    row("Set up Buds again", symbol: "arrow.triangle.2.circlepath") {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { showSetup = true }
                    }
                    Divider().padding(.leading, 52)
                    row("Forget these Buds", symbol: "trash", destructive: true) { confirmForget = true }
                }
                .glass(24)
                Text("Hush keeps a direct Bluetooth link to your Buds for controls. Audio still goes through iPhone Bluetooth as usual.")
                    .font(.footnote).foregroundStyle(.ink72)
                Spacer()
            }
            .padding(.horizontal, 24)
        }
        .foregroundStyle(Color.ink)
        .presentationDetents([.medium])
        .confirmationDialog("Forget these Buds in Hush?", isPresented: $confirmForget, titleVisibility: .visible) {
            Button("Forget", role: .destructive) { buds.forgetSavedBuds() }
        } message: {
            Text("You'll need to run setup again to use controls.")
        }
    }

    private func row(_ title: String, symbol: String, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: symbol).frame(width: 20)
                Text(title)
                Spacer()
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.ink72)
            }
            .foregroundStyle(destructive ? Color.red : Color.ink)
            .padding(.horizontal, 16)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}



/// A glass capsule that fills with colour: red, orange, yellow, then green as the charge rises.
/// When charging, a bolt sits inside the capsule.
struct LiquidBattery: View {
    let label: String
    let level: Int?
    var charging = false

    private var colors: [Color] {
        let v = level ?? 0
        switch v {
        case ...15: return [Color(red: 0.90, green: 0.42, blue: 0.38), Color(red: 0.72, green: 0.26, blue: 0.24)]
        case ...30: return [Color(red: 0.95, green: 0.60, blue: 0.32), Color(red: 0.85, green: 0.44, blue: 0.18)]
        case ...50: return [Color(red: 0.96, green: 0.80, blue: 0.38), Color(red: 0.86, green: 0.64, blue: 0.20)]
        default:    return [Color(red: 0.44, green: 0.70, blue: 0.49), Color(red: 0.25, green: 0.56, blue: 0.35)]
        }
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            ZStack(alignment: .bottom) {
                Capsule().fill(Color.surface.opacity(0.6))
                GeometryReader { geo in
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
                            .frame(height: geo.size.height * CGFloat(level ?? 0) / 100)
                    }
                }
                .clipShape(Capsule())
                if charging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.35), radius: 1.5, y: 0.5)
                        .frame(maxHeight: .infinity)
                }
            }
            .frame(width: 24, height: 50)
            .overlay(Capsule().stroke(Color.white.opacity(0.85), lineWidth: 1))
            .animation(.easeInOut(duration: 0.4), value: level)

            VStack(alignment: .leading, spacing: 0) {
                Text(level.map { "\($0)%" } ?? "—")
                    .font(.system(.title3, weight: .semibold)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text(label).font(.caption).foregroundStyle(.ink72)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) battery \(level.map { "\($0) percent" } ?? "unknown")\(charging ? ", charging" : "")")
    }
}

/// A track with 5 stops and a white knob; tap a stop or drag the knob.
struct StepSlider: View {
    let value: Int
    let tint: Color
    var active = true
    let onPick: (Int) -> Void
    private let steps = 5

    var body: some View {
        GeometryReader { geo in
            let knob: CGFloat = 30
            let w = geo.size.width - knob
            let x = { (i: Int) in knob / 2 + w * CGFloat(i) / CGFloat(steps - 1) }
            ZStack(alignment: .leading) {
                Capsule().fill(Color.ink.opacity(0.12)).frame(height: 6)
                    .padding(.horizontal, knob / 2)
                Capsule().fill(tint).frame(width: max(0, x(value) - knob / 2), height: 6)
                    .offset(x: knob / 2)
                ForEach(0..<steps, id: \.self) { i in
                    Circle().fill(i <= value && active ? tint : Color.ink.opacity(0.25))
                        .frame(width: 10, height: 10)
                        .position(x: x(i), y: geo.size.height / 2)
                }
                if active {
                    Circle().fill(Color.white)
                        .overlay(Circle().stroke(tint, lineWidth: 2.5))
                        .shadow(color: .shadowTint.opacity(0.25), radius: 6, y: 3)
                        .frame(width: knob, height: knob)
                        .position(x: x(value), y: geo.size.height / 2)
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                let i = Int(((g.location.x - knob / 2) / w * CGFloat(steps - 1)).rounded())
                let c = min(max(i, 0), steps - 1)
                if c != value { onPick(c) }
            })
            .animation(.spring(duration: 0.3), value: value)
        }
        .frame(height: 44)
    }
}

extension NoiseMode {
    var tileIcon: String {
        switch self {
        case .anc: return "minus.circle"
        case .ambient: return "waveform.path"
        case .off: return "circle.slash"
        }
    }
    var tagline: String {
        switch self {
        case .anc: return "Quiet the\nworld"
        case .ambient: return "Hear\naround you"
        case .off: return "Natural\nsound"
        }
    }
}

extension Color {
    static let ancTint = Color(red: 0.37, green: 0.62, blue: 0.42)
    static let ambientTint = Color(red: 0.78, green: 0.47, blue: 0.56)
}

extension EQPreset {
    /// Approximate shape of each Samsung preset, for display only (dB per band, 62 Hz–16 kHz).
    var gains: [Double] {
        switch self {
        case .off: return [0, 0, 0, 0, 0, 0, 0, 0, 0]
        case .bassBoost: return [6, 5, 3, 1, 0, 0, 0, 0, 0]
        case .soft: return [1, 1, 0, 0, 0, -1, -2, -3, -3]
        case .dynamic: return [4, 3, 0, -1, 0, 1, 2, 3, 3]
        case .clear: return [-1, -1, 0, 1, 2, 3, 3, 2, 1]
        case .trebleBoost: return [0, 0, 0, 0, 0, 1, 3, 5, 6]
        }
    }
}
