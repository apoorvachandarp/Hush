// SPDX-FileCopyrightText: 2026 apoorvachandarp
// SPDX-License-Identifier: GPL-3.0-only

import AVFoundation
import MediaPlayer
import UIKit
import UniformTypeIdentifiers

/// Plays songs the user adds from Files (MP3, FLAC, AAC/M4A).
/// 360 mode sends the song through iOS's 3D audio engine as an "ambience bed": the left and right
/// channels become virtual speakers in front of the listener, with a little room reverb.
final class MusicPlayer: ObservableObject {
    struct Track: Identifiable, Hashable {
        let id: UUID
        var url: URL?
        var title: String
        var artist: String?
        var duration: TimeInterval
        var artwork: Data?
        var problem: Problem?
        var isPlayable: Bool { problem == nil && url != nil }
    }

    /// Why a song in the queue can't be played any more. Such songs stay in the queue, dimmed, and are skipped.
    enum Problem: Hashable {
        case removed
        case moved(to: String)
        case changed

        var title: String {
            switch self {
            case .removed: return "Song not found"
            case .moved: return "Song was moved or renamed"
            case .changed: return "Song file was changed"
            }
        }

        var detail: String {
            switch self {
            case .removed:
                return "This file was deleted, or moved somewhere Hush can't reach. It's skipped while the queue plays. Add it again from its new place to play it."
            case .moved(let to):
                return "This file is now at “\(to)”. It's skipped while the queue plays. Add it again from its new place to keep playing it."
            case .changed:
                return "This file was edited or replaced after you added it. It's skipped while the queue plays. Add it again to play the new version."
            }
        }
    }

    /// What Hush remembers about each song. Songs are played from where they are in Files,
    /// through a saved reference (bookmark); songs copied in by older versions live in Documents/Music.
    private struct Entry: Codable {
        var id = UUID()
        var bookmark: Data?
        var localName: String?
        var place: String
        var size: Int?
        var modified: Date?
        var title: String
        var artist: String?
        var duration: TimeInterval = 0
    }

    static let didStart = Notification.Name("hush.music.didStart")
    static let fileTypes: [UTType] = [.mp3, .mpeg4Audio, UTType("public.aac-audio"), UTType("org.xiph.flac")]
        .compactMap { $0 }
    private static let extensions: Set<String> = ["mp3", "flac", "aac", "m4a"]

    @Published private(set) var library: [Track] = []
    @Published private(set) var current: Track?
    @Published private(set) var isPlaying = false
    @Published private(set) var position: TimeInterval = 0
    @Published var surround = UserDefaults.standard.bool(forKey: "music360") {
        didSet {
            UserDefaults.standard.set(surround, forKey: "music360")
            reroute()
        }
    }
    @Published var errorMessage: String?

    enum RepeatMode: Int { case off, all, one }
    @Published var repeatMode = RepeatMode(rawValue: UserDefaults.standard.integer(forKey: "musicRepeat")) ?? .off {
        didSet { UserDefaults.standard.set(repeatMode.rawValue, forKey: "musicRepeat") }
    }
    @Published var shuffle = UserDefaults.standard.bool(forKey: "musicShuffle") {
        didSet {
            UserDefaults.standard.set(shuffle, forKey: "musicShuffle")
            rebuildShuffle()
        }
    }
    /// Play order while shuffling (the current song first, the rest random).
    private var shuffled: [UUID] = []
    private var entries: [Entry] = []
    /// The file being played, kept open while Hush has permission to read it.
    private var openURL: URL?

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let environment = AVAudioEnvironmentNode()
    private var file: AVAudioFile?
    private var segmentStart: AVAudioFramePosition = 0
    private var scheduleToken = 0
    private var timer: Timer?

    static var folder: URL {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Music", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    init() {
        engine.attach(player)
        engine.attach(environment)
        environment.listenerPosition = AVAudio3DPoint(x: 0, y: 0, z: 0)
        environment.reverbParameters.enable = true
        environment.reverbParameters.loadFactoryReverbPreset(.mediumRoom)
        environment.reverbParameters.level = -10
        engine.connect(environment, to: engine.mainMixerNode, format: nil)
        connectPlayer()
        setUpRemoteCommands()
        NotificationCenter.default.addObserver(forName: NoisePlayer.didStart, object: nil, queue: .main) { [weak self] _ in
            if self?.isPlaying == true { self?.pause() }
        }
        entries = Self.loadEntries()
        #if targetEnvironment(simulator)
        // Test helper: -importPaths "/a.mp3|/b.mp3" adds files by path, as if picked in Files.
        if let paths = UserDefaults.standard.string(forKey: "importPaths") {
            entries.removeAll()
            importFiles(paths.split(separator: "|").map { URL(fileURLWithPath: String($0)) })
            return
        }
        #endif
        reloadLibrary()
        observeForeground()
    }

    private func observeForeground() {
        NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil,
                                               queue: .main) { [weak self] _ in self?.recheck() }
    }

    // MARK: Library

    /// Adds songs without copying them: Hush saves a reference and reads the file from where it is.
    func importFiles(_ urls: [URL]) {
        var failed = 0
        for url in urls {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            guard let bookmark = try? url.bookmarkData() else { failed += 1; continue }
            let place = Self.place(of: url)
            if entries.contains(where: { $0.place == place && $0.bookmark != nil }),
               let i = entries.firstIndex(where: { $0.place == place }) {
                entries[i].bookmark = bookmark       // added again: refresh it
                entries[i].size = Self.fileSize(url)
                entries[i].modified = Self.modified(url)
                continue
            }
            entries.append(Entry(bookmark: bookmark, place: place, size: Self.fileSize(url), modified: Self.modified(url),
                                 title: url.deletingPathExtension().lastPathComponent))
        }
        if failed > 0 { errorMessage = "\(failed) file\(failed == 1 ? "" : "s") couldn't be added." }
        saveEntries()
        reloadLibrary()
    }

    /// Takes a song out of the queue. A song added from Files is left untouched there;
    /// only copies made by older versions of Hush are deleted.
    func remove(_ track: Track) {
        if current?.id == track.id { stop(); closeFile(); current = nil; file = nil; updateNowPlaying() }
        if let e = entries.first(where: { $0.id == track.id }), let name = e.localName {
            try? FileManager.default.removeItem(at: Self.folder.appendingPathComponent(name))
        }
        entries.removeAll { $0.id == track.id }
        library.removeAll { $0.id == track.id }
        shuffled.removeAll { $0 == track.id }
        saveEntries()
    }

    func move(from source: IndexSet, to destination: Int) {
        library.move(fromOffsets: source, toOffset: destination)
        let order = library.map(\.id)
        entries.sort { (order.firstIndex(of: $0.id) ?? .max) < (order.firstIndex(of: $1.id) ?? .max) }
        saveEntries()
    }

    func cycleRepeat() {
        repeatMode = RepeatMode(rawValue: (repeatMode.rawValue + 1) % 3) ?? .off
    }

    private func rebuildShuffle() {
        var rest = library.map(\.id).filter { $0 != current?.id }.shuffled()
        if let c = current?.id { rest.insert(c, at: 0) }
        shuffled = rest
    }

    /// The next (or previous) playable song, skipping unavailable ones, following shuffle and repeat-all.
    private func neighbour(_ step: Int) -> Track? {
        let order = shuffle ? shuffled.compactMap { id in library.first { $0.id == id } } : library
        guard order.contains(where: \.isPlayable) else { return nil }
        guard let current, let i = order.firstIndex(where: { $0.id == current.id }) else {
            return order.first(where: \.isPlayable)
        }
        var j = i
        for _ in 0..<order.count {
            j += step
            if !order.indices.contains(j) {
                guard repeatMode == .all else { return nil }
                j = (j + order.count) % order.count
            }
            if order[j].isPlayable { return order[j] }
        }
        return nil
    }

    func reloadLibrary() {
        // Songs dropped into Hush's own folder (Files app or Finder) join the queue too.
        let files = (try? FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: nil)) ?? []
        for url in files where Self.extensions.contains(url.pathExtension.lowercased()) {
            if !entries.contains(where: { $0.localName == url.lastPathComponent }) {
                entries.append(Entry(localName: url.lastPathComponent, place: "Hush/" + url.lastPathComponent,
                                     title: url.deletingPathExtension().lastPathComponent))
            }
        }
        Task { @MainActor in
            var tracks: [Track] = []
            for i in entries.indices {
                let (url, problem) = check(&entries[i])
                var t = Track(id: entries[i].id, url: url, title: entries[i].title, artist: entries[i].artist,
                              duration: entries[i].duration, problem: problem)
                if problem == nil, let url {
                    let access = url.startAccessingSecurityScopedResource()
                    let meta = await Self.loadMetadata(url)
                    if access { url.stopAccessingSecurityScopedResource() }
                    t.title = meta.title ?? t.title
                    t.artist = meta.artist ?? t.artist
                    t.duration = meta.duration > 0 ? meta.duration : t.duration
                    t.artwork = meta.artwork
                    entries[i].title = t.title
                    entries[i].artist = t.artist
                    entries[i].duration = t.duration
                }
                tracks.append(t)
            }
            self.library = tracks
            self.saveEntries()
            if self.shuffle { self.rebuildShuffle() }
            #if targetEnvironment(simulator)
            // Screenshot helper: -autoplay YES starts the first song.
            if UserDefaults.standard.bool(forKey: "autoplay"), self.current == nil, let first = self.library.first(where: \.isPlayable) {
                self.play(first)
            }
            #endif
        }
    }

    /// Looks again at every song (when Hush comes back to the front), marking ones that went missing.
    func recheck() {
        var changed = false
        for i in entries.indices {
            let (url, problem) = check(&entries[i])
            guard let k = library.firstIndex(where: { $0.id == entries[i].id }) else { continue }
            if library[k].problem != problem || library[k].url != url {
                library[k].problem = problem
                library[k].url = url
                changed = true
            }
        }
        if changed { saveEntries() }
    }

    /// Finds a song's file and checks it's still the one that was added.
    private func check(_ e: inout Entry) -> (URL?, Problem?) {
        if let name = e.localName {
            let url = Self.folder.appendingPathComponent(name)
            return FileManager.default.fileExists(atPath: url.path) ? (url, nil) : (nil, .removed)
        }
        guard let bookmark = e.bookmark else { return (nil, .removed) }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: [], relativeTo: nil,
                                 bookmarkDataIsStale: &stale) else { return (nil, .removed) }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard FileManager.default.fileExists(atPath: url.path) else { return (nil, .removed) }
        let place = Self.place(of: url)
        if place != e.place { return (nil, .moved(to: place)) }
        if let size = e.size, let now = Self.fileSize(url), now != size { return (nil, .changed) }
        if let then = e.modified, let now = Self.modified(url), abs(now.timeIntervalSince(then)) > 1 { return (nil, .changed) }
        if stale, let fresh = try? url.bookmarkData() { e.bookmark = fresh }
        return (url, nil)
    }

    // MARK: Saved library

    private static var libraryFile: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("music-library.json")
    }

    private static func loadEntries() -> [Entry] {
        if let data = try? Data(contentsOf: libraryFile), let saved = try? JSONDecoder().decode([Entry].self, from: data) {
            return saved
        }
        // First run after the update: keep songs copied by older versions, in their saved order.
        let order = UserDefaults.standard.stringArray(forKey: "musicOrder") ?? []
        let files = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { extensions.contains($0.pathExtension.lowercased()) }
            .sorted { (order.firstIndex(of: $0.lastPathComponent) ?? .max) < (order.firstIndex(of: $1.lastPathComponent) ?? .max) }
        return files.map { Entry(localName: $0.lastPathComponent, place: "Hush/" + $0.lastPathComponent,
                                 title: $0.deletingPathExtension().lastPathComponent) }
    }

    private func saveEntries() {
        if let data = try? JSONEncoder().encode(entries) { try? data.write(to: Self.libraryFile, options: .atomic) }
    }

    /// "Folder/Song.mp3": enough to tell a move or rename apart from the original place.
    private static func place(of url: URL) -> String {
        url.deletingLastPathComponent().lastPathComponent + "/" + url.lastPathComponent
    }

    private static func fileSize(_ url: URL) -> Int? { try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize }
    private static func modified(_ url: URL) -> Date? {
        try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }

    private static func loadMetadata(_ url: URL) async -> (title: String?, artist: String?, duration: TimeInterval, artwork: Data?) {
        let asset = AVURLAsset(url: url)
        var title: String?, artist: String?, artwork: Data?
        var duration: TimeInterval = 0
        if let d = try? await asset.load(.duration), d.isNumeric { duration = d.seconds }
        if duration == 0, let f = try? AVAudioFile(forReading: url) {
            duration = Double(f.length) / f.processingFormat.sampleRate
        }
        if let items = try? await asset.load(.commonMetadata) {
            for item in items {
                switch item.commonKey {
                case .commonKeyTitle: if let v = try? await item.load(.stringValue), !v.isEmpty { title = v }
                case .commonKeyArtist: artist = try? await item.load(.stringValue)
                case .commonKeyArtwork: artwork = try? await item.load(.dataValue)
                default: break
                }
            }
        }
        return (title, artist, duration, artwork)
    }

    private func closeFile() {
        openURL?.stopAccessingSecurityScopedResource()
        openURL = nil
    }

    // MARK: Playback

    /// Plays a song. Returns false when its file is unavailable (it's then marked in the queue).
    @discardableResult
    func play(_ track: Track) -> Bool {
        guard let ei = entries.firstIndex(where: { $0.id == track.id }) else { return false }
        let (url, problem) = check(&entries[ei])
        if let k = library.firstIndex(where: { $0.id == track.id }) {
            library[k].problem = problem
            library[k].url = url
        }
        guard problem == nil, let url else { return false }
        let access = url.startAccessingSecurityScopedResource()
        do {
            let f = try AVAudioFile(forReading: url)
            player.stop()
            closeFile()
            if access { openURL = url }
            file = f
            current = library.first { $0.id == track.id } ?? track
            if shuffle && !shuffled.contains(track.id) { rebuildShuffle() }
            connectPlayer()
            seek(to: 0, play: true)
            return true
        } catch {
            if access { url.stopAccessingSecurityScopedResource() }
            if (try? url.resourceValues(forKeys: [.isUbiquitousItemKey]).isUbiquitousItem) == true {
                try? FileManager.default.startDownloadingUbiquitousItem(at: url)
                errorMessage = "“\(track.title)” is downloading from iCloud. Try again in a moment."
            } else {
                errorMessage = "Couldn't play \(track.title)."
            }
            return true   // the file is there; don't skip past it silently
        }
    }

    func togglePlay() {
        if isPlaying { pause() } else if current != nil { resume() }
        else { playFirst() }
    }

    private func playFirst() {
        let candidates = library.filter(\.isPlayable)
        for t in shuffle ? candidates.shuffled() : candidates where play(t) { return }
    }

    func pause() {
        position = currentTime()
        player.pause()
        isPlaying = false
        stopTimer()
        updateNowPlaying()
    }

    func resume() {
        guard file != nil else { return }
        guard startEngine() else { return }
        player.play()
        isPlaying = true
        NotificationCenter.default.post(name: Self.didStart, object: nil)
        startTimer()
        updateNowPlaying()
    }

    func stop() {
        scheduleToken += 1
        player.stop()
        isPlaying = false
        position = 0
        stopTimer()
        updateNowPlaying()
    }

    /// Moves on, skipping songs whose files went missing since the last check.
    func next() { advance(1) }

    private func advance(_ step: Int) {
        for _ in 0..<max(library.count, 1) {
            guard let t = neighbour(step) else { stop(); return }
            if play(t) { return }
        }
        stop()
    }

    /// When a song finishes by itself: repeat-one replays it, otherwise move on.
    private func songEnded() {
        if repeatMode == .one { seek(to: 0, play: true) } else { next() }
    }

    func previous() {
        if currentTime() > 3 { seek(to: 0, play: isPlaying); return }
        if neighbour(-1) != nil { advance(-1) } else { seek(to: 0, play: isPlaying) }
    }

    func seek(to time: TimeInterval, play shouldPlay: Bool? = nil) {
        guard let file else { return }
        let rate = file.processingFormat.sampleRate
        let frame = AVAudioFramePosition(max(0, time) * rate)
        let remaining = file.length - frame
        let keepPlaying = shouldPlay ?? isPlaying
        scheduleToken += 1
        let token = scheduleToken
        player.stop()
        guard remaining > 0 else { songEnded(); return }
        segmentStart = frame
        player.scheduleSegment(file, startingFrame: frame, frameCount: AVAudioFrameCount(remaining), at: nil,
                               completionCallbackType: .dataPlayedBack) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, token == self.scheduleToken, self.isPlaying else { return }
                self.songEnded()
            }
        }
        position = Double(frame) / rate
        if keepPlaying { resume() } else { isPlaying = false; updateNowPlaying() }
    }

    func currentTime() -> TimeInterval {
        guard let file else { return 0 }
        if let nodeTime = player.lastRenderTime, let t = player.playerTime(forNodeTime: nodeTime) {
            return Double(segmentStart + t.sampleTime) / file.processingFormat.sampleRate
        }
        return position
    }

    // MARK: Routing

    private func connectPlayer() {
        engine.disconnectNodeOutput(player)
        let format = file?.processingFormat
        if surround {
            engine.connect(player, to: environment, format: format)
            player.sourceMode = .ambienceBed
            player.renderingAlgorithm = .HRTFHQ
            player.reverbBlend = 0.15
        } else {
            engine.connect(player, to: engine.mainMixerNode, format: format)
        }
    }

    /// Switch 360 on/off mid-song: remember the spot, reconnect, carry on.
    private func reroute() {
        let wasPlaying = isPlaying
        let at = currentTime()
        player.stop()
        connectPlayer()
        if file != nil { seek(to: at, play: wasPlaying) }
    }

    private func startEngine() -> Bool {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default)
        try? session.setActive(true)
        if !engine.isRunning {
            do { try engine.start() } catch { errorMessage = "Audio couldn't start."; return false }
        }
        return true
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.position = self.currentTime()
        }
    }

    private func stopTimer() { timer?.invalidate(); timer = nil }

    // MARK: Lock screen and earbud controls

    private func setUpRemoteCommands() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in self?.resume(); return .success }
        c.pauseCommand.addTarget { [weak self] _ in self?.pause(); return .success }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in self?.togglePlay(); return .success }
        c.nextTrackCommand.addTarget { [weak self] _ in self?.next(); return .success }
        c.previousTrackCommand.addTarget { [weak self] _ in self?.previous(); return .success }
        c.changePlaybackPositionCommand.addTarget { [weak self] e in
            guard let e = e as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            self?.seek(to: e.positionTime)
            return .success
        }
    }

    private func updateNowPlaying() {
        guard let current else { MPNowPlayingInfoCenter.default().nowPlayingInfo = nil; return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: current.title,
            MPMediaItemPropertyPlaybackDuration: current.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime(),
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
        if let artist = current.artist { info[MPMediaItemPropertyArtist] = artist }
        if let data = current.artwork, let image = UIImage(data: data) {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}
