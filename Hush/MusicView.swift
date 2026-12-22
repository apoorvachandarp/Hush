// SPDX-FileCopyrightText: 2026 apoorvachandarp
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI
import UniformTypeIdentifiers

struct MusicView: View {
    @EnvironmentObject var music: MusicPlayer
    @State private var importing = false
    @State private var dragging: Double?
    @State private var info: MusicPlayer.Track?

    var body: some View {
        ZStack {
            SoftBackground(top: .rose)
            List {
                Group {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Music")
                            .font(.system(.largeTitle, weight: .medium)).tracking(-1)
                        Text("Play songs from your files.")
                            .font(.subheadline).foregroundStyle(.ink72)
                    }
                    .padding(.top, 8)

                    if let track = music.current {
                        nowPlaying(track).padding(.top, 8)
                    }

                    GlassToggleRow(title: "360 sound", detail: "Places the music around you",
                                   isOn: $music.surround)

                    HStack {
                        Text("Queue").font(.subheadline.weight(.medium))
                        if !music.library.isEmpty {
                            Text("· swipe to remove, hold to reorder")
                                .font(.caption).foregroundStyle(.ink72).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        Spacer(minLength: 8)
                        Button { importing = true } label: {
                            Label("Add", systemImage: "plus").font(.subheadline.weight(.medium))
                                .padding(.horizontal, 14).frame(height: 36)
                                .glass(18)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.top, 8)

                    if music.library.isEmpty { emptyState }
                }
                .plainRow()

                ForEach(music.library) { t in
                    row(t)
                        .plainRow(vertical: 4)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) { removeButton(t) }
                        .swipeActions(edge: .leading, allowsFullSwipe: true) { removeButton(t) }
                }
                .onMove { music.move(from: $0, to: $1) }

                Color.clear.frame(height: 80).plainRow()   // room for the tab bar
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(Color.ink)
        .fileImporter(isPresented: $importing, allowedContentTypes: MusicPlayer.fileTypes,
                      allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { music.importFiles(urls) }
        }
        .alert(info?.problem?.title ?? "", isPresented: Binding(get: { info != nil }, set: { if !$0 { info = nil } }),
               presenting: info) { t in
            Button("Remove from queue", role: .destructive) { withAnimation { music.remove(t) } }
            Button("OK", role: .cancel) {}
        } message: { t in
            Text("“\(t.title)”\n\n" + (t.problem?.detail ?? ""))
        }
        .alert("Something went wrong", isPresented: Binding(get: { music.errorMessage != nil },
                                                           set: { if !$0 { music.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(music.errorMessage ?? "")
        }
    }

    private func removeButton(_ t: MusicPlayer.Track) -> some View {
        Button(role: .destructive) {
            withAnimation { music.remove(t) }
        } label: {
            Label("Remove", systemImage: "trash")
        }
    }

    // MARK: Now playing

    private func nowPlaying(_ t: MusicPlayer.Track) -> some View {
        VStack(spacing: 16) {
            HStack(spacing: 16) {
                Artwork(data: t.artwork, size: 88)
                VStack(alignment: .leading, spacing: 4) {
                    Text(t.title).font(.headline).lineLimit(2)
                    Text(t.artist ?? "Unknown artist").font(.subheadline).foregroundStyle(.ink72).lineLimit(1)
                }
                Spacer(minLength: 0)
            }

            VStack(spacing: 4) {
                Slider(value: Binding(get: { dragging ?? music.position }, set: { dragging = $0 }),
                       in: 0...max(1, t.duration)) { editing in
                    if !editing, let d = dragging {
                        music.seek(to: d)
                        dragging = nil
                    }
                }
                .tint(.ink)
                .accessibilityLabel("Position")
                .accessibilityValue("\(time(dragging ?? music.position)) of \(time(t.duration))")
                HStack {
                    Text(time(dragging ?? music.position))
                    Spacer()
                    Text("-" + time(max(0, t.duration - (dragging ?? music.position))))
                }
                .font(.caption).monospacedDigit().foregroundStyle(.ink72)
            }

            HStack {
                Button { music.shuffle.toggle() } label: {
                    modeIcon("shuffle", on: music.shuffle)
                }
                .accessibilityLabel("Shuffle")
                .accessibilityValue(music.shuffle ? "On" : "Off")
                Spacer()
                Button { music.previous() } label: {
                    Image(systemName: "backward.fill").font(.title3).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Previous")
                Spacer()
                Button { music.togglePlay() } label: {
                    Image(systemName: music.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Color.onInk)
                        .frame(width: 64, height: 64)
                        .background(Circle().fill(Color.ink))
                        .shadow(color: .shadowTint.opacity(0.25), radius: 12, y: 8)
                        .contentTransition(.symbolEffect(.replace))
                }
                .accessibilityLabel(music.isPlaying ? "Pause" : "Play")
                Spacer()
                Button { music.next() } label: {
                    Image(systemName: "forward.fill").font(.title3).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Next")
                Spacer()
                Button { music.cycleRepeat() } label: {
                    modeIcon(music.repeatMode == .one ? "repeat.1" : "repeat", on: music.repeatMode != .off)
                }
                .accessibilityLabel("Repeat")
                .accessibilityValue(music.repeatMode == .off ? "Off" : music.repeatMode == .all ? "All songs" : "This song")
            }
            .buttonStyle(.plain)
        }
        .padding(20)
        .glass(32)
    }

    /// Shuffle/repeat icon: filled pill when on.
    private func modeIcon(_ symbol: String, on: Bool) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(on ? Color.onInk : .ink72)
            .frame(width: 36, height: 36)
            .background(Circle().fill(on ? Color.ink : .clear))
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .animation(.easeInOut(duration: 0.2), value: on)
            .contentTransition(.symbolEffect(.replace))
    }

    // MARK: Queue

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "music.note.list").font(.system(size: 32, weight: .light))
            Text("No songs yet").font(.subheadline.weight(.medium))
            Text("Add MP3, FLAC or AAC files from the Files app.")
                .font(.footnote).foregroundStyle(.ink72).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .padding(.horizontal, 16)
        .glass(28)
    }

    private func row(_ t: MusicPlayer.Track) -> some View {
        Group {
            if t.problem != nil { unavailableRow(t) } else { playableRow(t) }
        }
    }

    private func playableRow(_ t: MusicPlayer.Track) -> some View {
        Button { music.play(t) } label: {
            HStack(spacing: 12) {
                trackLabel(t)
                if music.current?.id == t.id {
                    Image(systemName: music.isPlaying ? "speaker.wave.2.fill" : "speaker.fill")
                        .font(.footnote).foregroundStyle(Color.leaf)
                } else {
                    Text(time(t.duration)).font(.caption).monospacedDigit().foregroundStyle(.ink72)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .glass(20)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Plays the song. Swipe to remove it.")
    }

    /// A song whose file went missing or changed: dimmed and blurred, skipped by the queue,
    /// with buttons to see why and to remove it.
    private func unavailableRow(_ t: MusicPlayer.Track) -> some View {
        HStack(spacing: 8) {
            Button { info = t } label: {
                HStack(spacing: 12) {
                    trackLabel(t)
                        .blur(radius: 2.5)
                        .opacity(0.45)
                    Text("Skipped")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.ink72)
                        .padding(.horizontal, 8).frame(height: 22)
                        .background(Capsule().fill(Color.ink.opacity(0.08)))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(t.title), unavailable, skipped. \(t.problem?.title ?? "")")
            .accessibilityHint("Shows why")

            Button { info = t } label: {
                Image(systemName: "info.circle")
                    .font(.system(size: 17, weight: .medium))
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Why \(t.title) is unavailable")

            Button(role: .destructive) { withAnimation { music.remove(t) } } label: {
                Image(systemName: "trash")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.red)
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove \(t.title) from queue")
        }
        .padding(.leading, 12).padding(.trailing, 4).padding(.vertical, 4)
        .glass(20)
    }

    private func trackLabel(_ t: MusicPlayer.Track) -> some View {
        HStack(spacing: 12) {
            Artwork(data: t.artwork, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(t.title).font(.subheadline.weight(.medium)).lineLimit(1)
                Text(t.artist ?? "Unknown artist").font(.caption).foregroundStyle(.ink72).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }

    private func time(_ t: TimeInterval) -> String {
        let s = Int(t.rounded(.down))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

private extension View {
    /// A list row with no background, separator or default insets, matching the other screens' padding.
    func plainRow(vertical: CGFloat = 6) -> some View {
        self
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: vertical, leading: 24, bottom: vertical, trailing: 24))
    }
}

/// Album art, or a soft placeholder when the file has none.
struct Artwork: View {
    let data: Data?
    let size: CGFloat

    var body: some View {
        Group {
            if let data, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                ZStack {
                    LinearGradient(colors: [.rose, .sageLight], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.36, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
        .accessibilityHidden(true)
    }
}
