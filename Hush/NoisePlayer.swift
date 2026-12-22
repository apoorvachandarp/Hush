// SPDX-FileCopyrightText: 2026 apoorvachandarp
// SPDX-License-Identifier: GPL-3.0-only

import AVFoundation

/// Calm sounds generated live, so there is no loop point at all: the sound never repeats.
/// Nature recordings (rain, fire, ocean) can be added later as crossfaded buffers.
final class NoisePlayer: ObservableObject {
    enum Kind: Int32, CaseIterable, Identifiable {
        case brown, pink, white, fire, thunder, wind
        var id: Int32 { rawValue }
        var title: String {
            switch self {
            case .brown: return "Brown"
            case .pink: return "Pink"
            case .white: return "White"
            case .fire: return "Fire"
            case .thunder: return "Thunder"
            case .wind: return "Wind"
            }
        }
        /// Name shown in the big card.
        var longTitle: String {
            switch self {
            case .brown, .pink, .white: return title + " noise"
            case .fire: return "Crackling fire"
            case .thunder: return "Distant storm"
            case .wind: return "Soft wind"
            }
        }
        var detail: String {
            switch self {
            case .brown: return "Deep, like distant waves or a waterfall"
            case .pink: return "Balanced, like steady rain"
            case .white: return "Bright, like a fan. Masks chatter"
            case .fire: return "A low fire with gentle crackles"
            case .thunder: return "Rain with slow, rolling thunder"
            case .wind: return "Gusts that rise and fall"
            }
        }
        var symbol: String {
            switch self {
            case .brown: return "water.waves"
            case .pink: return "cloud.rain"
            case .white: return "fan"
            case .fire: return "flame"
            case .thunder: return "cloud.bolt.rain"
            case .wind: return "wind"
            }
        }
    }

    @Published private(set) var isPlaying = false
    @Published var kind: Kind = .brown {
        didSet { ([generator] + surroundGenerators).forEach { $0.kind = kind.rawValue } }
    }
    /// 360 sound: independent sources placed around the listener with iOS's 3D audio (HRTF).
    /// Fixed in space; no head tracking.
    @Published var surround = UserDefaults.standard.bool(forKey: "calm360") {
        didSet { UserDefaults.standard.set(surround, forKey: "calm360"); applySurround() }
    }
    @Published var volume: Float = 0.8 { didSet { if !fading { engine.mainMixerNode.outputVolume = volume } } }
    /// 0 means no timer.
    @Published var sleepMinutes = 30
    @Published private(set) var endsAt: Date?

    private let engine = AVAudioEngine()
    private let generator = NoiseGenerator()
    private let surroundGenerators = (1...4).map { NoiseGenerator(seed: UInt32($0) &* 0x9E37_79B9) }
    private let environment = AVAudioEnvironmentNode()
    private var stereoSource: AVAudioSourceNode!
    private var sleepTimer: Timer?
    private var fadeTimer: Timer?
    private var fading = false

    static let didStart = Notification.Name("hush.calm.didStart")

    init() {
        let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
        let gen = generator
        let source = AVAudioSourceNode(format: format) { _, _, frameCount, bufferList in
            let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
            for frame in 0..<Int(frameCount) {
                let sample = gen.next()
                for buffer in buffers {
                    buffer.mData?.assumingMemoryBound(to: Float.self)[frame] = sample
                }
            }
            return noErr
        }
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        stereoSource = source

        // 360: four mono sources around the listener, about 2 m away, slightly above ear level.
        let mono = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
        engine.attach(environment)
        environment.listenerPosition = AVAudio3DPoint(x: 0, y: 0, z: 0)
        environment.reverbParameters.enable = true
        environment.reverbParameters.loadFactoryReverbPreset(.mediumRoom)
        environment.reverbParameters.level = -8
        let spots = [AVAudio3DPoint(x: -1.6, y: 0.3, z: -1.4), AVAudio3DPoint(x: 1.6, y: 0.3, z: -1.4),
                     AVAudio3DPoint(x: -1.4, y: 0.2, z: 1.6), AVAudio3DPoint(x: 1.4, y: 0.2, z: 1.6)]
        for (gen, spot) in zip(surroundGenerators, spots) {
            let node = AVAudioSourceNode(format: mono) { _, _, frameCount, bufferList in
                let out = UnsafeMutableAudioBufferListPointer(bufferList)[0].mData!.assumingMemoryBound(to: Float.self)
                for frame in 0..<Int(frameCount) { out[frame] = gen.next() }
                return noErr
            }
            engine.attach(node)
            engine.connect(node, to: environment, format: mono)
            node.renderingAlgorithm = .HRTFHQ
            node.sourceMode = .pointSource
            node.position = spot
            node.reverbBlend = 0.25
        }
        engine.connect(environment, to: engine.mainMixerNode, format: format)
        applySurround()
        NotificationCenter.default.addObserver(forName: MusicPlayer.didStart, object: nil, queue: .main) { [weak self] _ in
            if self?.isPlaying == true { self?.stop() }
        }
    }

    private func applySurround() {
        stereoSource.volume = surround ? 0 : 1
        environment.outputVolume = surround ? 1.4 : 0   // four quieter sources; roughly match loudness
    }

    func play() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default)
        try? session.setActive(true)
        if !engine.isRunning {
            engine.mainMixerNode.outputVolume = 0
            do { try engine.start() } catch { return }
        }
        isPlaying = true
        NotificationCenter.default.post(name: Self.didStart, object: nil)
        fade(to: volume, over: 2) {}
        scheduleSleep()
    }

    func stop(fadeOut: TimeInterval = 1.5) {
        sleepTimer?.invalidate()
        endsAt = nil
        isPlaying = false
        fade(to: 0, over: fadeOut) { [weak self] in
            guard let self, !self.isPlaying else { return }
            self.engine.pause()
        }
    }

    func restartSleepTimer() { if isPlaying { scheduleSleep() } }

    private func scheduleSleep() {
        sleepTimer?.invalidate()
        guard sleepMinutes > 0 else { endsAt = nil; return }
        let seconds = TimeInterval(sleepMinutes * 60)
        endsAt = Date().addingTimeInterval(seconds)
        sleepTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            self?.stop(fadeOut: 20)
        }
    }

    private func fade(to target: Float, over duration: TimeInterval, done: @escaping () -> Void) {
        fadeTimer?.invalidate()
        let start = engine.mainMixerNode.outputVolume
        let steps = max(1, Int(duration * 30))
        var step = 0
        fading = true
        fadeTimer = Timer.scheduledTimer(withTimeInterval: duration / Double(steps), repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            step += 1
            self.engine.mainMixerNode.outputVolume = start + (target - start) * Float(step) / Float(steps)
            if step >= steps {
                t.invalidate()
                self.fading = false
                done()
            }
        }
    }
}

/// Runs on the audio thread: no allocation, no locks.
final class NoiseGenerator {
    var kind: Int32 = 0
    private var seed: UInt32

    init(seed: UInt32 = 0x1234_5678) { self.seed = seed }
    private var brown: Float = 0
    private var b0: Float = 0, b1: Float = 0, b2: Float = 0, b3: Float = 0, b4: Float = 0, b5: Float = 0, b6: Float = 0
    // fire
    private var crackle: Float = 0, crackleAmp: Float = 0, fireLow: Float = 0
    // thunder
    private var rumble: Float = 0, rumble2: Float = 0, thunderEnv: Float = 0, thunderTarget: Float = 0
    // wind
    private var windLP: Float = 0, gustPhase: Float = 0, gustPhase2: Float = 0.37

    @inline(__always) private func random01() -> Float { (white() + 1) * 0.5 }

    @inline(__always) private func pinkSample(_ w: Float) -> Float {
        b0 = 0.99886 * b0 + w * 0.0555179
        b1 = 0.99332 * b1 + w * 0.0750759
        b2 = 0.96900 * b2 + w * 0.1538520
        b3 = 0.86650 * b3 + w * 0.3104856
        b4 = 0.55000 * b4 + w * 0.5329522
        b5 = -0.7616 * b5 - w * 0.0168980
        let pink = b0 + b1 + b2 + b3 + b4 + b5 + b6 + w * 0.5362
        b6 = w * 0.115926
        return pink * 0.11
    }

    @inline(__always) private func white() -> Float {
        seed = seed &* 1_664_525 &+ 1_013_904_223
        return Float(Int32(bitPattern: seed)) / Float(Int32.max)
    }

    func next() -> Float {
        let w = white()
        switch kind {
        case 0:
            brown = (brown + 0.02 * w) / 1.02
            return brown * 3.5
        case 1:
            return pinkSample(w)
        case 3:
            // Fire: a soft low roar plus random crackles that start sharp and die away in a few ms.
            brown = (brown + 0.02 * w) / 1.02
            fireLow += 0.002 * (brown - fireLow)
            if random01() < 0.00022 { crackleAmp = 0.25 + random01() * (random01() < 0.15 ? 1.2 : 0.5) }
            crackle = crackleAmp * w
            crackleAmp *= 0.993
            return brown * 1.6 + fireLow * 2 + crackle
        case 4:
            // Thunder: steady rain with an occasional slow, deep rumble (roughly every 15 s).
            let rain = pinkSample(w) * 0.55
            rumble += 0.004 * (w - rumble)
            rumble2 += 0.004 * (rumble - rumble2)
            if thunderTarget == 0, thunderEnv < 0.01, random01() < 0.0000015 { thunderTarget = 0.5 + random01() * 0.5 }
            if thunderTarget > 0 {
                thunderEnv += (thunderTarget - thunderEnv) * 0.00012          // ~0.5 s swell
                if thunderEnv > thunderTarget * 0.95 { thunderTarget = 0 }
            } else {
                thunderEnv *= 0.99996                                          // ~5 s roll-off
            }
            return rain + rumble2 * thunderEnv * 28
        case 5:
            // Wind: noise through a filter that slowly opens and closes, with matching loudness swells.
            gustPhase += 0.0000035; if gustPhase > 1 { gustPhase -= 1 }
            gustPhase2 += 0.0000091; if gustPhase2 > 1 { gustPhase2 -= 1 }
            let gust = 0.5 + 0.3 * sinf(gustPhase * 2 * .pi) + 0.2 * sinf(gustPhase2 * 2 * .pi)
            windLP += (0.004 + 0.03 * gust) * (w - windLP)
            return windLP * (0.5 + gust) * 3.2
        default:
            return w * 0.25
        }
    }
}
