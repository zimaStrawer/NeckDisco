import AVFAudio

enum TrackingMode: String, CaseIterable {
    case automatic = "系统头部追踪", manual = "校准姿态驱动"

    static var availableModes: [Self] {
        #if NECKDISCO_MANUAL_HEAD_TRACKING
        [.manual]
        #else
        allCases
        #endif
    }
}

@MainActor
final class SpatialAudioService {
    private let engine = AVAudioEngine()
    private let guide = AVAudioPlayerNode()
    private let feedback = AVAudioPlayerNode()
    private let environment = AVAudioEnvironmentNode()
    private var file: AVAudioFile?
    private var chime: AVAudioPCMBuffer?
    private var offset: TimeInterval = 0
    private(set) var mode: TrackingMode?
    private(set) var renderer = "—"
    var isRunning: Bool { engine.isRunning }

    func matchesEngine(_ sender: Any?) -> Bool {
        (sender as? AVAudioEngine) === engine
    }

    var duration: TimeInterval {
        guard let file else { return 0 }
        return Double(file.length) / file.processingFormat.sampleRate
    }

    var playbackTime: TimeInterval? {
        guard guide.isPlaying, let time = guide.lastRenderTime, let position = guide.playerTime(forNodeTime: time)
        else { return nil }
        return offset + max(0, Double(position.sampleTime) / position.sampleRate)
    }

    func start(url: URL, source: SIMD3<Double>, mode: TrackingMode?, headphones: Bool,
               volume: Float, offset: TimeInterval,
               onEnd: @escaping @MainActor @Sendable () -> Void) throws {
        if file == nil { try prepare(url) }
        self.mode = mode
        configureOutput(headphones: headphones)
        if mode == .automatic {
            environment.isListenerHeadTrackingEnabled = true
        } else {
            resetListener()
        }
        setSourcePosition(source)
        setVolume(volume)
        try engine.start()
        try schedulePlayback(from: offset, onEnd: onEnd)
    }

    func seek(to position: TimeInterval, source: SIMD3<Double>,
              onEnd: @escaping @MainActor @Sendable () -> Void) throws {
        guide.stop()
        feedback.stop()
        setSourcePosition(source)
        try schedulePlayback(from: position, onEnd: onEnd)
    }

    private func schedulePlayback(from position: TimeInterval,
                                  onEnd: @escaping @MainActor @Sendable () -> Void) throws {
        guard let file else { throw AudioError.invalidAsset }
        let sampleRate = file.processingFormat.sampleRate
        let frame = min(file.length - 1, AVAudioFramePosition(max(0, min(position, duration)) * sampleRate))
        self.offset = Double(frame) / sampleRate
        guide.scheduleSegment(file, startingFrame: frame, frameCount: AVAudioFrameCount(file.length - frame),
                              at: nil, completionCallbackType: .dataPlayedBack) { _ in
            Task { @MainActor in onEnd() }
        }
        guide.play()
    }

    func stop() {
        guide.stop()
        feedback.stop()
        engine.stop()
        if mode == .automatic { environment.isListenerHeadTrackingEnabled = false }
    }

    func setSourcePosition(_ position: SIMD3<Double>) { guide.position = point(position) }

    func configureOutput(headphones: Bool) {
        environment.outputType = headphones ? .headphones : .auto
        let available = environment.applicableRenderingAlgorithms.map(\.intValue)
        let headphoneAlgorithm = [AVAudio3DMixingRenderingAlgorithm.HRTFHQ, .HRTF]
            .first { available.contains($0.rawValue) }
        let algorithm = headphones ? headphoneAlgorithm ?? .auto : .auto
        guide.renderingAlgorithm = algorithm
        renderer = switch algorithm {
        case .HRTFHQ: "耳机 · HRTF HQ"
        case .HRTF: "耳机 · HRTF"
        default: headphones ? "耳机 · 系统自动选择" : "系统自动选择"
        }
    }

    func resetListener() {
        guard mode != .automatic else { return }
        environment.listenerVectorOrientation = .init(forward: .init(x: 0, y: 0, z: -1), up: .init(x: 0, y: 1, z: 0))
    }

    func updateListener(_ pose: HeadPose) {
        guard mode == .manual else { return }
        environment.listenerVectorOrientation = .init(forward: point(pose.forward), up: point(pose.up))
    }

    func confirm() {
        guard engine.isRunning, let chime else { return }
        feedback.scheduleBuffer(chime)
        feedback.play()
    }

    func setVolume(_ volume: Float) { engine.mainMixerNode.outputVolume = volume }

    private func point(_ v: SIMD3<Double>) -> AVAudio3DPoint {
        .init(x: Float(v.x), y: Float(v.y), z: Float(v.z))
    }

    private func prepare(_ url: URL) throws {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        guard format.channelCount == 1, file.length > 0, file.length <= Int64(UInt32.max),
              let stereo = AVAudioFormat(standardFormatWithSampleRate: format.sampleRate, channels: 2),
              let chime = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(format.sampleRate * 0.16)),
              let samples = chime.floatChannelData?[0] else { throw AudioError.invalidAsset }
        chime.frameLength = chime.frameCapacity
        for index in 0..<Int(chime.frameLength) {
            let t = Double(index) / format.sampleRate
            let envelope = pow(sin(.pi * Double(index) / Double(chime.frameLength - 1)), 2)
            samples[index] = Float(0.24 * envelope * (sin(2 * .pi * 880 * t) + 0.25 * sin(2 * .pi * 1320 * t)))
        }
        engine.attach(guide)
        engine.attach(environment)
        engine.attach(feedback)
        engine.connect(guide, to: environment, format: format)
        engine.connect(environment, to: engine.mainMixerNode, format: stereo)
        engine.connect(feedback, to: engine.mainMixerNode, format: format)
        environment.reverbParameters.enable = false
        guide.sourceMode = .spatializeIfMono
        guide.reverbBlend = 0
        self.file = file
        self.chime = chime
        engine.prepare()
    }

    enum AudioError: LocalizedError {
        case invalidAsset
        var errorDescription: String? { "无法加载本地单声道引导音。" }
    }
}
