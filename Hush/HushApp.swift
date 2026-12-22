// SPDX-FileCopyrightText: 2026 apoorvachandarp
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

@main
struct HushApp: App {
    @StateObject private var buds = BudsManager.shared
    @StateObject private var noise = NoisePlayer()
    @StateObject private var music = MusicPlayer()
    @StateObject private var curves = CustomEQStore()
    @AppStorage("appearance") private var appearance = "system"

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(buds)
                .environmentObject(noise)
                .environmentObject(music)
                .environmentObject(curves)
                .tint(.ink)
                .preferredColorScheme(appearance == "light" ? .light : appearance == "dark" ? .dark : nil)
                .onAppear { buds.startBluetooth() }
        }
    }
}

enum AppTab: String, CaseIterable, Identifiable {
    case sound, calm, music, about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sound: return "Sound"
        case .calm: return "Calm"
        case .music: return "Music"
        case .about: return "About"
        }
    }

    var symbol: String {
        switch self {
        case .sound: return "slider.vertical.3"
        case .calm: return "leaf"
        case .music: return "music.note"
        case .about: return "info.circle"
        }
    }
}

struct RootView: View {
    @EnvironmentObject var buds: BudsManager
    @State private var tab: AppTab = .sound
    @State private var showSetup = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch tab {
                case .sound: HomeView(tab: $tab, showSetup: $showSetup)
                case .calm: CalmView()
                case .music: MusicView()
                case .about: AboutView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            GlassTabBar(tab: $tab, dark: tab == .calm)
                .padding(.horizontal, 12)
                .padding(.bottom, 4)
        }
        .fullScreenCover(isPresented: $showSetup) { SetupView() }
        .onAppear {
            #if DEBUG
            // Screenshot helper: launch with -tab sound|calm|find|setup
            if let t = UserDefaults.standard.string(forKey: "tab") {
                if t == "setup" { showSetup = true } else if let match = AppTab(rawValue: t) { tab = match }
                return
            }
            #endif
            if !buds.hasSavedBuds { showSetup = true }
        }
    }
}

/// Floating glass navigation, like the canvas: round buttons, with the current tab as a labelled pill.
struct GlassTabBar: View {
    @Binding var tab: AppTab
    var dark = false
    @Namespace private var ns

    var body: some View {
        // Labelled pill for the current tab when it fits; a plain filled circle on narrow phones.
        ViewThatFits(in: .horizontal) {
            bar(labelled: true)
            bar(labelled: false)
        }
    }

    private func bar(labelled: Bool) -> some View {
        HStack(spacing: 6) {
            ForEach(AppTab.allCases) { t in
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { tab = t }
                } label: {
                    if t == tab && labelled {
                        HStack(spacing: 8) {
                            Text(t.title).font(.subheadline.weight(.medium))
                                .lineLimit(1).fixedSize()
                            WhiteDisc(symbol: t.symbol, size: 40)
                                .foregroundStyle(Color.ink)
                        }
                        .padding(.leading, 14).padding(.trailing, 4)
                        .frame(height: 52)
                        .glass(26, tint: 0.55, dark: dark)
                        .matchedGeometryEffect(id: "pill", in: ns)
                    } else if t == tab {
                        Image(systemName: t.symbol)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Color.onInk)
                            .frame(width: 46, height: 46)
                            .background(Circle().fill(Color.ink))
                    } else {
                        Image(systemName: t.symbol)
                            .font(.system(size: 16, weight: .medium))
                            .frame(width: 44, height: 44)
                            .glass(22, dark: dark)
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(dark ? Color.white : Color.ink)
                .accessibilityLabel(t.title)
                .accessibilityAddTraits(t == tab ? .isSelected : [])
            }
        }
    }
}

/// Shown when a command can't reach the Buds.
struct NotConnectedAlert: ViewModifier {
    @Binding var isPresented: Bool
    func body(content: Content) -> some View {
        content.alert("Buds not connected", isPresented: $isPresented) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Hush reconnects by itself within about a minute after you take the Buds out of the case.")
        }
    }
}

extension View {
    func notConnectedAlert(_ isPresented: Binding<Bool>) -> some View {
        modifier(NotConnectedAlert(isPresented: isPresented))
    }
}
