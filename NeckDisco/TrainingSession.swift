import AVFAudio
import Combine
import CoreMotion
import simd

@MainActor
final class TrainingSession: NSObject, ObservableObject, CMHeadphoneMotionManagerDelegate {
    enum State { case ready, waitingForMotion, calibrating, searching, confirmed, preview, paused, previewPaused, finished, previewEnded }
    enum CalibrationStage: Equatable {
        case ready, preparing, holding, complete, unavailable(String)

        var isRunning: Bool { self == .preparing || self == .holding }
    }

    @Published private(set) var track = DailyAudio.training
    @Published private(set) var state: State = .ready
    @Published private(set) var pose: HeadPose?
    @Published private var previewTargetIndex = 0
    @Published private var guideDirection = Direction.up
    @Published private(set) var clipTime: TimeInterval = 0
    @Published private(set) var clipDuration: TimeInterval = 0
    @Published private var message = "戴好耳机后点击播放。"
    @Published private(set) var routeName = "尚未播放"
    @Published private(set) var renderer = "—"
    @Published private(set) var trackingMode: TrackingMode = TrackingMode.availableModes.first ?? .manual
    @Published private(set) var calibrationStage: CalibrationStage = .ready
    @Published var volume: Float = 0.35 { didSet { audio.setVolume(volume) } }
    @Published var errorMessage: String?

    let relaxationHistory = RelaxationHistory()
    private(set) var isStepPreview = false
    private var relaxationRunID = UUID()
    private var pendingRelaxationDuration: TimeInterval = 0
    private var motion: CMHeadphoneMotionManager?
    private var audio = SpatialAudioService()
    private var evaluator = AlignmentEvaluator()
    private var source = SessionPath.source(at: 0, duration: 0)
    private var matchedSteps = Set<Int>()
    private var isScrubbing = false
    private var reference: simd_quatd?
    private var stillSince: TimeInterval?
    private var calibrationDeadline: TimeInterval = 0
    private var calibrationCaptureAfter: TimeInterval?
    private let calibrationSpeech = AVSpeechSynthesizer()
    private var lastSample: (timestamp: TimeInterval, receivedAt: TimeInterval)?
    private var confirmedAt: TimeInterval?
    private var lastDisplay: TimeInterval = 0
    private var motionRetryAt: TimeInterval = 0
    private var playbackGeneration = 0
    private var routeIDs: [String] = []
    private var wasHeadphoneRoute = false
    private var timer: Task<Void, Never>?
    private var observers = Set<AnyCancellable>()
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    private var outputs: [AVAudioSessionPortDescription] { AVAudioSession.sharedInstance().currentRoute.outputs }
    private var headphoneRoute: Bool {
        outputs.contains { [.headphones, .bluetoothA2DP, .bluetoothLE, .bluetoothHFP].contains($0.portType) }
    }
    private var motionAccessBlocked: Bool {
        let status = CMHeadphoneMotionManager.authorizationStatus()
        return status == .denied || status == .restricted
    }
    private let motionAccessMessage = "请在「设置 → 隐私与安全性 → 运动与健身」中允许 NeckDisco 访问"
    var previewTarget: Target { SessionPath.targets[previewTargetIndex] }
    private var sourcePosition: SIMD3<Double> { isStepPreview ? previewTarget.vector : source.position }
    var highlightedDirection: Direction? {
        guard isActive else { return nil }
        return isPreview ? previewTarget.direction : guideDirection
    }
    var isActive: Bool {
        switch state {
        case .waitingForMotion, .calibrating, .searching, .confirmed, .preview: true
        default: false
        }
    }
    var isPreview: Bool { state == .preview || state == .previewPaused || state == .previewEnded }
    private var isTraining: Bool { isActive && !isPreview }
    var instruction: String {
        switch state {
        case .ready: "面向正前方"
        case .calibrating: "保持正前方"
        case .waitingForMotion, .searching: guideDirection.instruction
        case .confirmed: "已跟上声源"
        case .preview: "正在试听\(previewTarget.direction.rawValue)方声源"
        case .paused: "训练已暂停"
        case .previewPaused: "试听已暂停"
        case .finished: "练习结束"
        case .previewEnded: "试听结束"
        }
    }

    var instructionDetail: String {
        switch state {
        case .calibrating: "放松肩膀，头部保持平稳。"
        case .searching: guideDirection.guidance
        case .confirmed: "放松一下，准备跟随下一个方向。"
        case .preview: "从右侧菜单选择要试听的方位。"
        default: message
        }
    }

    override init() {
        super.init()
        calibrationSpeech.usesApplicationAudioSession = false
        clipDuration = track.clipDuration
        let center = NotificationCenter.default
        center.publisher(for: AVAudioSession.interruptionNotification).receive(on: DispatchQueue.main)
            .sink { [weak self] note in
                if note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue {
                    self?.pause("播放被中断，面向前方后可继续")
                }
            }.store(in: &observers)
        center.publisher(for: AVAudioSession.routeChangeNotification).receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.handleRouteChange()
            }.store(in: &observers)
        center.publisher(for: .AVAudioEngineConfigurationChange).receive(on: DispatchQueue.main)
            .sink { [weak self] note in
                guard let self, self.isActive, self.audio.matchesEngine(note.object), !self.audio.isRunning else { return }
                self.handleRouteChange()
                if self.isActive, !self.audio.isRunning { self.resumeAudioAfterRouteChange() }
            }.store(in: &observers)
        center.publisher(for: AVAudioSession.mediaServicesWereResetNotification).receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.pause("音频服务已重置，点击继续")
                self?.audio = SpatialAudioService()
            }.store(in: &observers)
    }

    deinit { timer?.cancel() }

    func selectTrack(_ track: DailyAudio) {
        guard self.track != track else { return }
        stop()
        self.track = track
        clipDuration = track.clipDuration
    }

    func play(_ track: DailyAudio) {
        selectTrack(track)
        if isStepPreview { stop() }
        start()
    }

    func playStepPreview(_ track: DailyAudio, index: Int) {
        guard SessionPath.targets.indices.contains(index) else { return }
        if self.track == track {
            stop()
        } else {
            selectTrack(track)
        }
        previewTargetIndex = index
        isStepPreview = true
        startStepPreview()
    }

    func togglePlayback() {
        if isActive {
            pause("点击播放继续")
        } else {
            start()
        }
    }

    func setScrubbing(_ active: Bool) {
        isScrubbing = active
        if active { resetAlignmentHold() }
    }

    func seek(to position: TimeInterval) {
        guard position.isFinite, clipDuration > 0 else { return }
        let destination = min(max(position, 0), clipDuration)
        resetAlignmentHold()
        if destination == clipDuration {
            finishPlayback(preview: isStepPreview)
            return
        }
        if state == .finished { stop() }
        if state == .previewEnded {
            state = .previewPaused
            message = "点击播放继续"
        }
        clipTime = destination
        updateSource(at: destination)
        guard isActive else { return }
        guard audio.isRunning else {
            resumeAudioAfterRouteChange()
            return
        }
        do {
            let onEnd = playbackCompletion()
            try audio.seek(to: destination, source: sourcePosition, onEnd: onEnd)
        } catch { fail(error) }
    }

    private func resetAlignmentHold() {
        evaluator = AlignmentEvaluator()
        confirmedAt = nil
        if state == .confirmed { state = .searching }
    }

    private func stop() {
        if isActive { pause("") }
        relaxationRunID = UUID()
        isStepPreview = false
        previewTargetIndex = 0
        matchedSteps.removeAll()
        isScrubbing = false
        source = SessionPath.source(at: 0, duration: 0)
        guideDirection = source.direction
        clipTime = 0
        state = .ready
        message = "戴好耳机后点击播放。"
    }

    func setMode(_ mode: TrackingMode) {
        guard trackingMode != mode, TrackingMode.availableModes.contains(mode) else { return }
        pause("头追模式已切换，面向前方后继续")
        trackingMode = mode
    }

    func beginCalibration() {
        guard !calibrationStage.isRunning else { return }
        if let lastSample { recordRelaxation(endingAt: lastSample.receivedAt) }
        calibrationStage = .preparing
        calibrationDeadline = now + 15
        calibrationCaptureAfter = nil
        stillSince = nil
        evaluator = AlignmentEvaluator()
        if motion == nil { startMotion() }
        if calibrationStage.isRunning { startClock() }
    }

    func dismissCalibration() {
        if calibrationStage.isRunning {
            calibrationSpeech.stopSpeaking(at: .immediate)
            calibrationCaptureAfter = nil
            stillSince = nil
        }
        calibrationStage = .ready
        releaseUnusedMotion()
    }

    private func releaseUnusedMotion() {
        guard !isTraining, reference == nil, !calibrationStage.isRunning else { return }
        stopMotion()
        if !isActive {
            timer?.cancel()
            timer = nil
        }
    }

    private func interruptCalibration(_ reason: String) {
        guard calibrationStage.isRunning else { return }
        calibrationSpeech.stopSpeaking(at: .immediate)
        calibrationStage = .unavailable(reason)
        calibrationCaptureAfter = nil
        stillSince = nil
        releaseUnusedMotion()
    }

    private func speakCalibration(_ text: String) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "zh-CN")
        calibrationSpeech.speak(utterance)
    }

    private func calibrate(from attitude: simd_quatd, speed: Double, time: TimeInterval, receivedAt: TimeInterval) {
        guard let calibrationCaptureAfter else {
            self.calibrationCaptureAfter = receivedAt + 2.5
            speakCalibration("目视正前方，保持片刻")
            return
        }
        guard receivedAt >= calibrationCaptureAfter else { return }
        if calibrationStage != .holding { calibrationStage = .holding }
        guard isSteady(speed: speed, time: time, maximumSpeed: 5) else { return }

        reference = attitude
        stillSince = nil
        self.calibrationCaptureAfter = nil
        if isTraining {
            let centered = HeadPose(reference: attitude, current: attitude)
            pose = centered
            audio.updateListener(centered)
            if confirmedAt == nil { state = .searching }
        }
        calibrationStage = .complete
        if audio.isRunning {
            audio.confirm()
        } else {
            speakCalibration("校准完成")
        }
    }

    private func isSteady(speed: Double, time: TimeInterval,
                          maximumSpeed: Double = 20) -> Bool {
        guard speed <= maximumSpeed else {
            stillSince = nil
            return false
        }
        if stillSince == nil { stillSince = time }
        return time - (stillSince ?? time) >= 0.5
    }

    func selectPreview(_ index: Int) {
        guard isPreview, SessionPath.targets.indices.contains(index) else { return }
        previewTargetIndex = index
        if state == .preview {
            audio.setSourcePosition(sourcePosition)
        }
    }

    private func start() {
        guard !isActive else { return }
        if isStepPreview {
            startStepPreview()
            return
        }
        if state == .finished || (clipDuration > 0 && clipTime >= clipDuration) { stop() }
        state = .waitingForMotion
        do {
            try preparePlayback()
            try play(mode: trackingMode)
            if !headphoneRoute || motionAccessBlocked { stopMotion() }
            if motion == nil { startMotion() }
        } catch { fail(error) }
    }

    private func startStepPreview() {
        if state == .previewEnded || (clipDuration > 0 && clipTime >= clipDuration) { clipTime = 0 }
        state = .preview
        do {
            try preparePlayback()
            try play(mode: nil)
        } catch { fail(error) }
    }

    private func preparePlayback() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default)
        try session.setActive(true)
        routeIDs = outputs.map(\.uid)
        wasHeadphoneRoute = headphoneRoute
        routeName = outputs.map(\.portName).joined(separator: "、")
        startClock()
    }

    private func play(mode: TrackingMode?) throws {
        guard let url = track.fileURL else { throw SpatialAudioService.AudioError.invalidAsset }
        updateSource(at: clipTime)
        let onEnd = playbackCompletion()
        try audio.start(url: url, source: sourcePosition, mode: mode, headphones: headphoneRoute,
                        volume: volume, offset: clipTime, onEnd: onEnd)
        clipDuration = audio.duration
        renderer = audio.renderer
    }

    private func updateSource(at time: TimeInterval) {
        guard !isStepPreview else { return }
        let next = SessionPath.source(at: time, duration: clipDuration)
        if next.step != source.step {
            evaluator = AlignmentEvaluator()
        }
        source = next
        if next.direction != guideDirection {
            guideDirection = next.direction
            if state == .confirmed { resetAlignmentHold() }
        }
    }

    private func playbackCompletion() -> @MainActor @Sendable () -> Void {
        playbackGeneration += 1
        let token = playbackGeneration
        let preview = isStepPreview
        return { [weak self] in
            guard let self, self.playbackGeneration == token, self.isActive else { return }
            self.finishPlayback(preview: preview)
        }
    }

    private func finishPlayback(preview: Bool) {
        let reason = preview ? "返回详情页可开始完整练习。" : "把头轻轻回到正前方，放松肩膀。"
        if isActive {
            pause(reason, preservingCalibration: preview && (calibrationStage.isRunning || reference != nil))
        }
        clipTime = clipDuration
        state = preview ? .previewEnded : .finished
        message = reason
    }

    private func handleRouteChange() {
        let currentIDs = outputs.map(\.uid)
        routeName = outputs.map(\.portName).joined(separator: "、")
        guard isActive, currentIDs != routeIDs else { return }
        let leftHeadphones = wasHeadphoneRoute && !headphoneRoute
        routeIDs = currentIDs
        wasHeadphoneRoute = headphoneRoute
        if leftHeadphones {
            pause("耳机已断开，点击播放可继续")
            return
        }
        if audio.isRunning {
            audio.configureOutput(headphones: headphoneRoute)
            renderer = audio.renderer
        } else {
            resumeAudioAfterRouteChange()
        }
        guard isTraining || calibrationStage.isRunning || motion != nil else { return }
        stopMotion()
        if isTraining || calibrationStage.isRunning { startMotion() }
    }

    private func resumeAudioAfterRouteChange() {
        audio.stop()
        audio = SpatialAudioService()
        do {
            try play(mode: isPreview ? nil : trackingMode)
            if let pose { audio.updateListener(pose) }
        } catch { fail(error) }
    }

    private func startMotion() {
        motionRetryAt = now + 2
        if motionAccessBlocked {
            waitForMotion(motionAccessMessage)
            interruptCalibration(motionAccessMessage)
            return
        }
        guard headphoneRoute || calibrationStage.isRunning else {
            waitForMotion("请连接支持头部追踪的耳机")
            return
        }
        let manager = CMHeadphoneMotionManager()
        guard manager.isDeviceMotionAvailable else {
            waitForMotion("正在等待耳机提供头部姿态")
            return
        }
        motion = manager
        motionRetryAt = now + 5
        waitForMotion(CMHeadphoneMotionManager.authorizationStatus() == .notDetermined
            ? "请允许访问运动与健身数据" : "正在等待耳机姿态")
        manager.delegate = self
        manager.startConnectionStatusUpdates()
        manager.startDeviceMotionUpdates(to: .main) { [weak self, weak manager] sample, error in
            MainActor.assumeIsolated {
                guard let self, let manager, self.motion === manager else { return }
                if let sample, error == nil {
                    self.receive(sample)
                } else {
                    self.retryMotion()
                }
            }
        }
    }

    private func retryMotion() {
        stopMotion()
        motionRetryAt = now + 2
        if motionAccessBlocked { interruptCalibration(motionAccessMessage) }
        waitForMotion(motionAccessBlocked ? motionAccessMessage : "暂未收到耳机姿态，正在重试")
        releaseUnusedMotion()
    }

    private func waitForMotion(_ reason: String) {
        guard isTraining else { return }
        if state != .waitingForMotion { state = .waitingForMotion }
        if message != reason { message = reason }
    }

    private func clearPose() {
        if let lastSample { recordRelaxation(endingAt: lastSample.receivedAt) }
        if pose != nil { pose = nil }
        reference = nil
        if calibrationStage == .complete {
            calibrationStage = .unavailable("头部追踪已中断，请重新校准")
        }
        stillSince = nil
        lastSample = nil
        lastDisplay = 0
        evaluator = AlignmentEvaluator()
        audio.resetListener()
    }

    private func stopMotion() {
        if let motion {
            self.motion = nil
            motion.delegate = nil
            motion.stopDeviceMotionUpdates()
            motion.stopConnectionStatusUpdates()
        }
        clearPose()
    }

    private func startClock() {
        guard timer == nil else { return }
        timer = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(for: .milliseconds(25))
            }
        }
    }

    private func tick() {
        if isActive, let time = audio.playbackTime, clipDuration > 0 {
            clipTime = min(time, clipDuration)
            if isTraining {
                let previousSource = sourcePosition
                updateSource(at: clipTime)
                if previousSource != sourcePosition { audio.setSourcePosition(sourcePosition) }
            }
        }
        let currentTime = now
        if let confirmedAt, currentTime - confirmedAt >= AlignmentEvaluator.feedbackTime {
            self.confirmedAt = nil
            if state == .confirmed { state = .searching }
        }
        if calibrationStage.isRunning && currentTime >= calibrationDeadline {
            interruptCalibration(calibrationCaptureAfter == nil
                ? "未收到头部姿态，请检查耳机连接后重试。"
                : "未能记录稳定姿态，请面向正前方后重试。")
        }
        if let lastSample, currentTime - lastSample.receivedAt > AlignmentEvaluator.maximumGap {
            clearPose()
            waitForMotion("姿态数据已中断，正在等待恢复")
            releaseUnusedMotion()
        }
        if (isTraining || calibrationStage.isRunning), currentTime >= motionRetryAt {
            if motion == nil {
                startMotion()
            } else if CMHeadphoneMotionManager.authorizationStatus() != .notDetermined {
                retryMotion()
            }
        }
    }

    private func receive(_ sample: CMDeviceMotion) {
        let time = sample.timestamp
        let receivedAt = now
        guard time.isFinite, time > (lastSample?.timestamp ?? -.infinity) else { return }
        if motionAccessBlocked { retryMotion(); return }
        let q = sample.attitude.quaternion
        let attitude = simd_quatd(ix: q.x, iy: q.y, iz: q.z, r: q.w)
        let rate = sample.rotationRate
        let speed = simd_length(SIMD3(rate.x, rate.y, rate.z)) * 180 / .pi
        guard attitude.length.isFinite, attitude.length > 0.99, speed.isFinite else { return }
        if let lastSample {
            let interval = time - lastSample.timestamp
            if interval > AlignmentEvaluator.maximumGap || receivedAt - lastSample.receivedAt > AlignmentEvaluator.maximumGap {
                clearPose()
            } else if isTraining, reference != nil, !calibrationStage.isRunning {
                pendingRelaxationDuration += interval
                if pendingRelaxationDuration >= 1 { recordRelaxation(endingAt: receivedAt) }
            }
        }
        lastSample = (time, receivedAt)
        motionRetryAt = receivedAt + 5
        if calibrationStage.isRunning {
            calibrate(from: attitude, speed: speed, time: time, receivedAt: receivedAt)
            return
        }
        guard isTraining else { return }
        if reference == nil {
            if state != .calibrating {
                state = .calibrating
            }
            guard isSteady(speed: speed, time: time) else { return }
            reference = attitude
            state = .searching
        }
        guard let reference else { return }
        if state == .waitingForMotion || state == .calibrating { state = .searching }
        let current = HeadPose(reference: reference, current: attitude)
        audio.updateListener(current)
        if time - lastDisplay >= 1.0 / 25 {
            pose = current
            lastDisplay = time
        }
        guard !isScrubbing, confirmedAt == nil, audio.playbackTime != nil, clipTime < clipDuration,
              source.isSettled, !matchedSteps.contains(source.step) else { return }
        if evaluator.evaluate(direction: source.direction, pose: current, time: time) {
            matchedSteps.insert(source.step)
            confirmedAt = receivedAt
            state = .confirmed
            audio.confirm()
        }
    }

    func pause(_ reason: String, preservingCalibration: Bool = false) {
        if !preservingCalibration { interruptCalibration("校准已中断，请重试。") }
        guard isActive else {
            timer?.cancel()
            timer = nil
            stopMotion()
            return
        }
        if let played = audio.playbackTime, clipDuration > 0 {
            clipTime = min(played, clipDuration)
        }
        playbackGeneration += 1
        if !preservingCalibration {
            timer?.cancel()
            timer = nil
            stopMotion()
        }
        relaxationHistory.save()
        audio.stop()
        audio = SpatialAudioService()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        state = isPreview ? .previewPaused : .paused
        confirmedAt = nil
        message = reason
    }

    private func recordRelaxation(endingAt uptime: TimeInterval) {
        guard pendingRelaxationDuration > 0 else { return }
        relaxationHistory.add(pendingRelaxationDuration, endingAt: Date().addingTimeInterval(uptime - now),
                              runID: relaxationRunID, trackName: track.rawValue)
        pendingRelaxationDuration = 0
    }

    private func fail(_ error: Error) {
        pause("音频未能启动，请重试")
        errorMessage = error.localizedDescription
    }

    nonisolated func headphoneMotionManagerDidDisconnect(_ manager: CMHeadphoneMotionManager) {
        Task { @MainActor [weak self] in
            guard let self, self.motion === manager else { return }
            self.retryMotion()
        }
    }
}
