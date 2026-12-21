import SwiftUI
import UIKit
import simd

private enum TrainingTab { case home, player, profile }
enum AppRoute: Hashable {
    case search
    case shelf(HomeShelf)
    case item(HomeEntry)
    case audio(DailyAudio)
    case playback
    case settings
}

struct TrainingView: View {
    @State private var selectedTab = TrainingTab.home
    @State private var path: [AppRoute] = []
    @State private var bottomBarHeight: CGFloat = 0
    @State private var showsCalibration = false
    @State private var scrubPosition: TimeInterval?
    // Keep the original storage key so existing article favorites carry over.
    @AppStorage("savedArticles") private var savedFavorites = SavedFavorites()
    @StateObject private var session = TrainingSession()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        NavigationStack(path: $path) {
            rootPage
                .safeAreaBar(edge: .bottom, spacing: 0) { bottomBarSpace }
                .navigationDestination(for: AppRoute.self) { route in
                    destination(for: route)
                        .safeAreaBar(edge: .bottom, spacing: 0) { bottomBarSpace }
                }
        }
        .overlay(alignment: .bottom) {
            bottomBar.onGeometryChange(for: CGFloat.self, of: \.size.height) { bottomBarHeight = $0 }
        }
        .preferredColorScheme(.dark)
        .alert("暂时无法播放", isPresented: Binding(
            get: { session.errorMessage != nil },
            set: { if !$0 { session.errorMessage = nil } }
        )) {
            Button("知道了", role: .cancel) {}
        } message: { Text(session.errorMessage ?? "") }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                session.pause("回到训练页后可继续")
            }
        }
        .task { AudioTheme.prepare() }
    }

    private var bottomBarSpace: some View {
        Color.clear.frame(height: bottomBarHeight)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func destination(for route: AppRoute) -> some View {
        switch route {
        case .search:
            TrainingHome(page: .search, savedFavorites: $savedFavorites)
        case .shelf(let shelf):
            TrainingHome(page: .shelf(shelf), savedFavorites: $savedFavorites)
        case .item(let entry):
            HomeEntryDetail(entry: entry, openPractice: openPractice)
        case .audio(let track):
            AudioDetailView(track: track, previewStep: { previewStepFromDetail(track, index: $0) })
        case .playback:
            trainingPage
        case .settings:
            settings
        }
    }

    private var rootPage: some View {
        let isPlayer = selectedTab == .player
        let title = switch selectedTab {
        case .home: "NeckDisco"
        case .player: session.track.rawValue
        case .profile: "我的"
        }

        return ZStack {
            switch selectedTab {
            case .home:
                TrainingHome(savedFavorites: $savedFavorites)
            case .profile:
                RelaxationProfile(history: session.relaxationHistory, savedFavorites: savedFavorites)
            case .player:
                trainingContent
            }
        }
        .rootPageTitle(title, large: !isPlayer)
        .toolbar {
            if isPlayer {
                ToolbarItem(placement: .topBarLeading) {
                    Button("返回", systemImage: "chevron.backward") { selectTab(.home) }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                topBarAction(for: selectedTab)
            }
        }
    }

    private var trainingPage: some View {
        trainingContent
            .inlinePageTitle(session.track.rawValue)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    topBarAction(for: .player)
                }
            }
            .toolbarColorScheme(.dark, for: .navigationBar)
    }

    private func topBarAction(for tab: TrainingTab) -> some View {
        let track = session.track
        let isFavorite = tab == .player && savedFavorites.contains(track)
        let (symbol, label): (String, String) = switch tab {
        case .home: ("magnifyingglass", "搜索")
        case .player: (isFavorite ? "star.fill" : "star", isFavorite ? "取消收藏" : "收藏曲目")
        case .profile: ("slider.horizontal.3", "播放设置")
        }

        // Keep the toolbar button and its image in place while the symbol changes.
        return Button {
            switch tab {
            case .home: path.append(.search)
            case .player: savedFavorites.toggle(track)
            case .profile: path.append(.settings)
            }
        } label: {
            Image(systemName: symbol)
                .foregroundStyle(isFavorite ? Color(.aquaSplash) : .primary)
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                .animation(reduceMotion ? nil : .default, value: symbol)
        }
        .accessibilityLabel(label)
        .accessibilityAddTraits(isFavorite ? .isSelected : [])
    }

    private var trainingContent: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    PoseDial(
                        pose: session.pose,
                        highlightedDirection: session.highlightedDirection
                    )
                        .frame(maxWidth: min(380, max(215, geometry.size.height * 0.47)))
                        .accessibilityHidden(true)
                    angleReadout.padding(.top, ContentPageLayout.itemSpacing)
                    Spacer(minLength: ContentPageLayout.sectionSpacing)
                    VStack(spacing: 4) {
                        Text(session.instruction)
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(
                                session.state == .confirmed || session.state == .finished ? Color(.aquaSplash) : .white
                            )
                        Text(session.instructionDetail)
                            .font(.subheadline).foregroundStyle(.white.opacity(0.8))
                    }
                    .multilineTextAlignment(.center)
                    .accessibilityElement(children: .combine)
                    Spacer(minLength: ContentPageLayout.sectionSpacing)
                    player
                }
                .contentScrollPadding()
                .contentColumn()
                .frame(minHeight: geometry.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(AudioTheme.forTrack(session.track).pageBackground)
        .foregroundStyle(.white)
    }

    private var angleReadout: some View {
        HStack(spacing: ContentPageLayout.itemSpacing) {
            angleComponent(session.pose?.pitch, axis: "上下", positive: "抬头", negative: "低头")
            angleComponent(session.pose?.yaw, axis: "左右", positive: "右转", negative: "左转")
        }
        .accessibilityElement(children: .contain)
    }

    private func angleComponent(_ angle: Double?, axis: String, positive: String, negative: String) -> some View {
        let rounded = angle?.rounded()
        let direction = switch rounded {
        case .some(let value) where value > 0: positive
        case .some(let value) where value < 0: negative
        default: axis
        }
        let degrees = rounded.map { abs($0).formatted(.number.precision(.fractionLength(0))) }
        let readout = degrees.map { "\($0)°" } ?? "—"

        return VStack(spacing: 4) {
            Text(direction)
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.7))
            Text(verbatim: readout)
                .font(.caption.monospacedDigit())
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(direction)
        .accessibilityValue(degrees.map { "\($0) 度" } ?? "暂无姿态数据")
    }

    private func selectTab(_ tab: TrainingTab) {
        path.removeAll()
        selectedTab = tab
    }

    private func openPractice() {
        session.selectTrack(.training)
        path.append(.playback)
    }

    private func startAudioFromDetail(_ track: DailyAudio) {
        session.play(track)
        path.append(.playback)
    }

    private func previewStepFromDetail(_ track: DailyAudio, index: Int) {
        session.playStepPreview(track, index: index)
        path.append(.playback)
    }

    private func openPlayer() {
        if path.isEmpty {
            selectTab(.player)
        } else {
            path.append(.playback)
        }
    }

    private var playbackIcon: some View {
        Image(systemName: session.isActive ? "pause.fill" : "play.fill")
            .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
            .animation(reduceMotion ? nil : .default, value: session.isActive)
            .accessibilityHidden(true)
    }

    private var bottomBar: some View {
        let track: DailyAudio? = if case .audio(let track) = path.last { track } else { nil }
        let isPlayer = path.last == .playback || (path.isEmpty && selectedTab == .player)

        return ZStack {
            if let track {
                audioDetailButton(for: track).transition(.opacity)
            } else {
                playbackBar(isPlayer: isPlayer)
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .default, value: track != nil)
    }

    private func audioDetailButton(for track: DailyAudio) -> some View {
        let isPlaying = session.isActive && !session.isStepPreview && session.track == track
        return Button {
            startAudioFromDetail(track)
        } label: {
            Label(isPlaying ? "返回播放" : "开始放松", systemImage: "music.note")
                .font(.headline)
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .tint(.white)
        .contentBottomBar()
    }

    private func playbackBar(isPlayer: Bool) -> some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                destinationButton("主页", icon: "house.fill", tab: .home, isPlayer: isPlayer)
                ZStack {
                    if isPlayer {
                        Button(action: session.togglePlayback) {
                            playbackIcon
                                .font(.title2.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 52)
                                .contentShape(.capsule)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(playbackAction)
                        .accessibilityAddTraits(.isSelected)
                        .transition(.opacity)
                    } else {
                        miniPlayer
                            .transition(.opacity)
                    }
                }
                .animation(reduceMotion ? nil : .default, value: isPlayer)
                .glassEffect(.regular.interactive(), in: .capsule)
                destinationButton("我的", icon: "person.crop.circle.fill", tab: .profile, isPlayer: isPlayer)
            }
        }
        .contentBottomBar()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("底部导航")
    }

    private func destinationButton(_ title: String, icon: String, tab: TrainingTab, isPlayer: Bool) -> some View {
        let isSelected = !isPlayer && selectedTab == tab

        return Button {
            if tab == .home || selectedTab != tab || isPlayer { selectTab(tab) }
        } label: {
            Label(title, systemImage: icon)
                .font(.title3.weight(.semibold))
                .labelStyle(.iconOnly)
                .frame(width: 52, height: 52)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .foregroundStyle(isSelected ? Color(.aquaSplash) : .primary)
        .animation(reduceMotion ? nil : .default, value: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var miniPlayer: some View {
        let track = session.track
        let title = track.rawValue
        let status = session.state == .ready ? "尚未播放" : session.instruction
        return HStack(spacing: 0) {
            Button(action: openPlayer) {
                HStack(spacing: 9) {
                    HomeArtwork(name: track.artwork)
                        .frame(width: 34, height: 34)
                        .clipShape(.rect(cornerRadius: 7))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.subheadline.weight(.semibold))
                        Text(status)
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                }
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .padding(.leading, 10)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("播放页，\(title)")
            .accessibilityValue(status)

            Button(action: session.togglePlayback) {
                playbackIcon
                    .font(.headline)
                    .frame(width: 48, height: 52)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(playbackAction)
        }
    }

    private var player: some View {
        let track = session.track
        return VStack(spacing: 16) {
            HStack(spacing: 12) {
                HomeArtwork(name: track.artwork)
                    .frame(width: 54, height: 54)
                    .clipShape(.rect(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 4) {
                    Text(track.rawValue).font(.title3.weight(.semibold))
                    Text("\(track.musicRecording.title) · \(DailyAudio.recordingArtist)")
                        .font(.subheadline).foregroundStyle(.white.opacity(0.75))
                        .lineLimit(textSize.isAccessibilitySize ? nil : 1)
                        .minimumScaleFactor(0.85)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                if session.isPreview {
                    Menu {
                        ForEach(SessionPath.targets.indices, id: \.self) { index in
                            Button("\(SessionPath.targets[index].direction.rawValue)方") { session.selectPreview(index) }
                        }
                    } label: {
                        Label("\(session.previewTarget.direction.rawValue)方", systemImage: "speaker.wave.2")
                    }
                    .accessibilityLabel("选择试听方向")
                    .accessibilityValue("\(session.previewTarget.direction.rawValue)方")
                }
            }
            audioProgress
        }
    }

    private var audioProgress: some View {
        let position = scrubPosition ?? session.clipTime
        let duration = session.clipDuration
        let progress = duration > 0 ? min(1, max(0, position / duration)) : 0
        let markers = session.isPreview ? [] : SessionPath.orbitMarkers(duration: duration)
        let isDragging = scrubPosition != nil
        return ZStack {
            PlaybackProgressTrack(progress: progress, markers: markers, highlighted: isDragging)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            PlaybackScrubber(
                progress: progress,
                duration: duration,
                markers: markers,
                spokenValue: "\(spokenTime(position))，共 \(spokenTime(duration))",
                onDrag: { value in
                    if scrubPosition == nil { session.setScrubbing(true) }
                    scrubPosition = value
                },
                onCommit: { value in
                    session.seek(to: value)
                    endScrubbing()
                },
                onCancel: endScrubbing
            )
        }
        .frame(height: 44)
        .overlay(alignment: .bottom) {
            if isDragging {
                HStack {
                    Text(clock(position))
                    Spacer()
                    Text(clock(duration))
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.white.opacity(0.8))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .onChange(of: session.track) { _, _ in endScrubbing() }
        .onDisappear(perform: endScrubbing)
    }

    private func endScrubbing() {
        scrubPosition = nil
        session.setScrubbing(false)
    }

    private var playbackAction: String {
        switch session.state {
        case .ready: return "播放"
        case .paused, .previewPaused: return "继续播放"
        case .finished: return "再练一次"
        case .previewEnded: return "重新播放"
        default: return "暂停"
        }
    }

    private func clock(_ time: TimeInterval) -> String {
        let seconds = Int(time)
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    private func spokenTime(_ time: TimeInterval) -> String {
        let seconds = Int(time)
        return seconds < 60 ? "\(seconds) 秒" : "\(seconds / 60) 分 \(seconds % 60) 秒"
    }

    private var settings: some View {
        Form {
            ContentListSection(title: "使用说明") {
                Text("戴好耳机，面向正前方保持片刻完成校准。音乐会依次停在上、右、下、左，当前方位的文字会亮起。朝对应方向轻轻转动，跟上时会听到提示音。")
                Text("仅试听时可选择四个方位。")
            }
            ContentListSection(title: "播放") {
                LabeledContent("输出", value: session.routeName)
                LabeledContent("渲染", value: session.renderer)
                Slider(value: $session.volume, in: 0...1) { Text("播放音量") } minimumValueLabel: {
                    Image(systemName: "speaker.fill")
                } maximumValueLabel: { Image(systemName: "speaker.wave.3.fill") }
                .tint(Color(.aquaSplash))
            }
            ContentListSection(title: "头部追踪") {
                if TrackingMode.availableModes.count > 1 {
                    Picker("模式", selection: Binding(get: { session.trackingMode }, set: session.setMode)) {
                        ForEach(TrackingMode.availableModes, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Text("切换模式后，面向正前方重新开始校准。")
                        .foregroundStyle(.secondary)
                } else {
                    LabeledContent("模式", value: session.trackingMode.rawValue)
                }
                Button("姿态校准", systemImage: "scope") {
                    showsCalibration = true
                }
            }
        }
        .contentListLayout()
        .inlinePageTitle("播放设置")
        .sheet(isPresented: $showsCalibration, onDismiss: session.dismissCalibration) {
            calibrationSheet
        }
    }

    private var calibrationSheet: some View {
        NavigationStack {
            Form {
                let stage = session.calibrationStage
                let step: Int? = switch stage {
                case .ready, .preparing: 1
                case .holding, .complete: 2
                case .unavailable: nil
                }
                Section {
                    if let step {
                        ProgressView(value: stage == .complete ? 2.0 : Double(step - 1), total: 2) {
                            Text("第 \(step) 步，共 2 步")
                        }
                        .tint(Color(.aquaSplash))
                    }

                    switch stage {
                    case .ready:
                        Text("戴好支持头部追踪的耳机。点击开始后，抬眼目视正前方。")
                        Button("开始校准", action: session.beginCalibration)
                    case .preparing:
                        Text("目视正前方")
                            .font(.headline)
                        Text("听到提示后保持片刻。")
                            .foregroundStyle(.secondary)
                    case .holding:
                        Text("保持头部平稳")
                            .font(.headline)
                        Text("校准完成时会有声音提示。")
                            .foregroundStyle(.secondary)
                    case .complete:
                        Label("校准完成", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(Color(.aquaSplash))
                        Text("当前朝向已设为 0°。")
                    case .unavailable(let reason):
                        Text(reason)
                        Button("重试", action: session.beginCalibration)
                    }
                }
            }
            .inlinePageTitle("姿态校准")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(session.calibrationStage == .complete ? "完成" : "关闭") {
                        showsCalibration = false
                    }
                }
            }
        }
    }
}

private struct PlaybackProgressTrack: View {
    let progress: Double
    let markers: [Double]
    let highlighted: Bool

    var body: some View {
        Canvas { context, size in
            let height: CGFloat = highlighted ? 4 : 2
            let track = CGRect(x: 0, y: (size.height - height) / 2, width: size.width, height: height)
            context.fill(Capsule().path(in: track), with: .color(.white.opacity(highlighted ? 0.3 : 0.15)))
            if progress > 0 {
                let fill = CGRect(x: 0, y: track.minY, width: track.width * progress, height: height)
                context.fill(Capsule().path(in: fill), with: .color(.white.opacity(highlighted ? 1 : 0.44)))
            }

            for marker in markers {
                let center = CGPoint(x: track.width * marker, y: track.midY)
                let rect = CGRect(x: center.x - 2, y: center.y - 2, width: 4, height: 4)
                let color = highlighted && marker <= progress ? Color.black.opacity(0.45) : .white.opacity(0.75)
                context.fill(Path(ellipseIn: rect), with: .color(color))
            }
        }
    }
}

private struct PlaybackScrubber: UIViewRepresentable {
    let progress: Double
    let duration: TimeInterval
    let markers: [Double]
    let spokenValue: String
    let onDrag: (TimeInterval) -> Void
    let onCommit: (TimeInterval) -> Void
    let onCancel: () -> Void

    func makeUIView(context: Context) -> Slider { Slider(configuration: self) }

    func updateUIView(_ slider: Slider, context: Context) {
        slider.update(configuration: self)
    }

    final class Slider: UISlider {
        private var configuration: PlaybackScrubber
        private var lastDragProgress: Double?
        private lazy var feedback = UISelectionFeedbackGenerator(view: self)

        init(configuration: PlaybackScrubber) {
            self.configuration = configuration
            super.init(frame: .zero)
            accessibilityLabel = "播放进度"
            semanticContentAttribute = .forceLeftToRight

            // The drawn rail and touch locations share the full width. UISlider keeps VoiceOver adjustment.
            let clearImage = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { _ in }
            for state: UIControl.State in [.normal, .highlighted, .disabled] {
                setMinimumTrackImage(clearImage, for: state)
                setMaximumTrackImage(clearImage, for: state)
                setThumbImage(clearImage, for: state)
            }
            addTarget(self, action: #selector(adjustFromAccessibility), for: .valueChanged)
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        func update(configuration: PlaybackScrubber) {
            self.configuration = configuration
            isEnabled = configuration.duration > 0
            accessibilityValue = configuration.spokenValue
            if lastDragProgress == nil { value = Float(configuration.progress) }
        }

        override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
            guard isEnabled, bounds.width > 0 else { return false }
            if !configuration.markers.isEmpty { feedback.prepare() }
            updateDrag(touch)
            return true
        }

        override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
            updateDrag(touch)
            return true
        }

        override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
            if let touch { updateDrag(touch) }
            guard let lastDragProgress else { return }
            self.lastDragProgress = nil
            configuration.onCommit(lastDragProgress * configuration.duration)
        }

        override func cancelTracking(with event: UIEvent?) {
            lastDragProgress = nil
            configuration.onCancel()
        }

        private func updateDrag(_ touch: UITouch) {
            guard bounds.width > 0 else { return }
            let progress = Double(min(1, max(0, touch.location(in: self).x / bounds.width)))
            if let previous = lastDragProgress {
                let lower = min(previous, progress)
                let upper = max(previous, progress)
                if let marker = configuration.markers.first(where: { lower < $0 && $0 <= upper }) {
                    feedback.selectionChanged(at: CGPoint(x: bounds.width * marker, y: bounds.midY))
                    feedback.prepare()
                }
            }
            lastDragProgress = progress
            value = Float(progress)
            configuration.onDrag(progress * configuration.duration)
        }

        @objc private func adjustFromAccessibility() {
            configuration.onCommit(Double(value) * configuration.duration)
        }
    }
}

private struct PoseDial: View {
    let pose: HeadPose?
    let highlightedDirection: Direction?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let forward = pose?.forward ?? SIMD3<Double>(0, 0, -1)
        let direction = SIMD2(forward.x, forward.y)

        PoseDialArtwork(
            deformation: reduceMotion ? .zero : PoseDotField.displacement(toward: direction),
            highlightedDirection: highlightedDirection
        )
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: direction)
        .aspectRatio(1, contentMode: .fit)
    }
}

private struct PoseDialArtwork: View, Animatable {
    var deformation: SIMD2<Double>
    let highlightedDirection: Direction?

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(deformation.x, deformation.y) }
        set { deformation = SIMD2(newValue.first, newValue.second) }
    }

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let rim = side * 0.38
            let radius = rim * 0.83
            let targetColor = Color(.aquaSplash)

            func point(_ x: Double, _ y: Double, scale: CGFloat) -> CGPoint {
                CGPoint(x: center.x + x * scale, y: center.y - y * scale)
            }

            func circle(_ point: CGPoint, _ radius: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius,
                                      width: radius * 2, height: radius * 2))
            }

            context.stroke(circle(center, rim), with: .color(.white.opacity(0.8)), lineWidth: 1.25)
            for tick in 0..<96 {
                let angle = Double(tick) * .pi / 48
                let position = point(sin(angle), cos(angle), scale: rim * 1.06)
                context.fill(circle(position, tick.isMultiple(of: 12) ? 1.9 : 0.85),
                             with: .color(.white.opacity(0.7)))
            }

            let unitCircle = Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2))
            for dot in PoseDotField.dots {
                let projected = dot.projected(displacement: deformation)
                let position = point(projected.center.x, projected.center.y, scale: radius)
                let transform = CGAffineTransform(
                    a: projected.radial.x * radius, b: -projected.radial.y * radius,
                    c: projected.tangent.x * radius, d: -projected.tangent.y * radius,
                    tx: position.x, ty: position.y
                )
                context.fill(unitCircle.applying(transform), with: .color(.white.opacity(dot.opacity)))
            }

            let labels: [(Direction, Double, Double)] = [
                (.up, 0, 1), (.down, 0, -1), (.left, -1, 0), (.right, 1, 0)
            ]
            for (direction, x, y) in labels {
                let isHighlighted = direction == highlightedDirection
                let color: Color = isHighlighted ? targetColor : .white.opacity(0.6)
                context.draw(Text(direction.rawValue).font(.subheadline.weight(isHighlighted ? .bold : .medium))
                    .foregroundStyle(color), at: point(x, y, scale: side * 0.465))
            }
        }
    }
}

/// A symmetric sphere projection whose open central spacing travels with the head.
/// The center moves as a patch and the remaining rows compress or stretch into the rim.
private enum PoseDotField {
    struct Dot {
        let center: SIMD2<Double>
        let radial: SIMD2<Double>
        let tangent: SIMD2<Double>
        let opacity: Double
        let displacementWeight: Double
        let weightGradient: SIMD2<Double>

        func projected(displacement: SIMD2<Double>) -> (
            center: SIMD2<Double>, radial: SIMD2<Double>, tangent: SIMD2<Double>
        ) {
            // Apply the local derivative of the point displacement to each ellipse axis.
            // Preserve the prominence of the central dots when the trailing rows stretch.
            let areaScale = 1 + simd_dot(weightGradient, displacement)
            let sizeScale = 1 / sqrt(max(1, areaScale))
            return (
                center + displacement * displacementWeight,
                (radial + displacement * simd_dot(weightGradient, radial)) * sizeScale,
                (tangent + displacement * simd_dot(weightGradient, tangent)) * sizeScale
            )
        }
    }

    static func displacement(toward direction: SIMD2<Double>) -> SIMD2<Double> {
        let length = simd_length(direction)
        guard length > 0 else { return .zero }
        return direction * (0.40 * tanh(length / 0.36) / length)
    }

    static let dots: [Dot] = {
        let columns: [Double] = [0, 0.24, 0.445, 0.61, 0.735, 0.83, 0.90, 0.95, 0.98]
        let rows: [Double] = [0.117, 0.333, 0.51, 0.65, 0.77, 0.86, 0.925, 0.967, 0.987]
        let horizontal = columns.dropFirst().reversed().map { -$0 } + columns
        let vertical = rows.reversed().map { -$0 } + rows

        return vertical.flatMap { row in
            horizontal.compactMap { column in
                let latitudeRadiusSquared = 1 - row * row
                let depth = sqrt(latitudeRadiusSquared * (1 - column * column))
                guard depth >= 0.105 else { return nil }

                // Bow the rows toward the equator at the sides while preserving the outline.
                let bend = 0.12
                let y = row * (1 - bend * column * column)
                let x = column * sqrt(latitudeRadiusSquared + bend * row * row * (2 - bend * column * column))
                let center = SIMD2(x, y)
                let radius = simd_length(center)
                let radialDirection = center / radius
                let tangentRadius = 0.040 * pow(depth, 0.65)
                let radialRadius = tangentRadius * pow(depth, 0.8)

                // Move the open center nearly as a unit and anchor the edge.
                // With this exponent the displacement cap keeps the projection one-to-one.
                let falloff = 2.35
                let slope = -falloff * pow(radius, falloff - 1)
                return Dot(
                    center: center,
                    radial: radialDirection * radialRadius,
                    tangent: SIMD2(-radialDirection.y, radialDirection.x) * tangentRadius,
                    opacity: 0.28 + 0.67 * depth,
                    displacementWeight: 1 - pow(radius, falloff),
                    weightGradient: radialDirection * slope
                )
            }
        }
    }()
}
