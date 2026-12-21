import AVFAudio
import Foundation

enum HomeShelf: String, CaseIterable {
    case scenes = "日常间奏"
    case plans = "舒展计划"
    case articles = "放松笔记"

    var entries: [HomeEntry] {
        switch self {
        case .scenes:
            DailyAudio.scenes.map { track in
                HomeEntry(
                    title: track.rawValue,
                    caption: track.scenario,
                    summary: track.summary,
                    artwork: track.artwork,
                    paragraphs: track.descriptionParagraphs,
                    audio: track
                )
            }
        case .plans: HomeCatalog.plans
        case .articles: HomeCatalog.articles
        }
    }
}

struct HomeEntry: Hashable, Identifiable {
    let title: String
    let caption: String
    let summary: String
    let artwork: String
    var detailArtwork: String? = nil
    var articleID: String? = nil
    var paragraphs: [String] = []
    var source: HomeSource? = nil
    var linksToPractice = false
    var audio: DailyAudio? = nil

    var id: String { articleID ?? title }

    var shareText: String {
        ([title] + paragraphs + [source?.url?.absoluteString].compactMap { $0 })
            .joined(separator: "\n\n")
    }

    func matches(_ term: String) -> Bool {
        ([title, caption, summary] + paragraphs).contains { $0.localizedStandardContains(term) }
    }
}

struct SavedFavorites: RawRepresentable {
    private enum Collection: String {
        case articles = "favorites"
        case audio
    }

    private var groups: [String: Set<String>]

    init() { groups = [:] }

    init?(rawValue: String) {
        guard let groups = try? JSONDecoder().decode([String: Set<String>].self, from: Data(rawValue.utf8)) else {
            return nil
        }
        self.groups = groups
    }

    var rawValue: String {
        guard let data = try? JSONEncoder().encode(groups) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }

    func contains(_ article: HomeEntry) -> Bool {
        groups[Collection.articles.rawValue]?.contains(article.id) ?? false
    }

    func contains(_ track: DailyAudio) -> Bool {
        groups[Collection.audio.rawValue]?.contains(track.favoriteID) ?? false
    }

    mutating func toggle(_ article: HomeEntry) {
        toggle(article.id, in: .articles)
    }

    mutating func toggle(_ track: DailyAudio) {
        toggle(track.favoriteID, in: .audio)
    }

    private mutating func toggle(_ id: String, in collection: Collection) {
        if groups[collection.rawValue, default: []].remove(id) == nil {
            groups[collection.rawValue, default: []].insert(id)
        }
    }
}

enum DailyAudio: String, CaseIterable, Identifiable {
    case training = "极光回声"
    case eyes = "离屏片刻"
    case afterWork = "收工余音"
    case quiet = "静域微澜"
    case midday = "午间留白"
    case windowSeat = "车窗片刻"
    case betweenMeetings = "两场会议之间"

    var id: Self { self }

    fileprivate var favoriteID: String {
        switch self {
        case .training: "training"
        case .eyes: "eyes"
        case .afterWork: "after-work"
        case .quiet: "quiet"
        case .midday: "midday"
        case .windowSeat: "window-seat"
        case .betweenMeetings: "between-meetings"
        }
    }

    static let shelfTitle = "今日声场"
    static let featured: [Self] = [.training, .eyes, .afterWork, .quiet]
    static let scenes: [Self] = [.midday, .windowSeat, .betweenMeetings]

    var caption: String { "四向寻声" }

    var artwork: String {
        switch self {
        case .training: "cover-singularity"
        case .eyes: "cover-some-kind-of-peace"
        case .afterWork: "cover-oceans"
        case .quiet: "cover-weightless"
        case .midday: "cover-dive"
        case .windowSeat: "cover-epoch"
        case .betweenMeetings: "cover-kiasmos-ii"
        }
    }

    var summary: String {
        switch self {
        case .training: "戴上耳机，跟着四个方向的声源活动肩颈。"
        case .eyes: "让视线离开屏幕，听几声轻柔的提示音。"
        case .afterWork: "用一段渐缓的音色，给今天的工作收个尾。"
        case .quiet: "细微的气流声和缓慢的和弦，留给安静独处的片刻。"
        case .midday: "给下午留一点空白"
        case .windowSeat: "把手机收起来一会儿"
        case .betweenMeetings: "在下一场会议前换个姿势"
        }
    }

    var descriptionParagraphs: [String] {
        switch self {
        case .training:
            [
                "适合在工位短休时练习。音乐会依次在四个方位停留。戴好耳机，坐稳并面向正前方，等校准完成再跟着声音轻轻转头。",
                "大致朝向声音时会听到确认音。错过一个方向也可以继续跟随，整轮随音频播放结束。"
            ]
        case .eyes:
            [
                "适合连续看屏幕后留一点离屏时间。坐稳后把视线移开，听轻柔的提示音出现在不同方向。",
                "面向前方完成校准后，跟随移动的声音缓慢抬头、低头或转向左右。跟上时会听到确认音。"
            ]
        case .afterWork:
            [
                "适合下班前，放下键鼠，给自己留一段从工作切换到休息的时间。渐缓的音色会随着练习出现在四个方向。",
                "校准后，按自己的节奏跟随移动的声音。音频播完时，本轮练习结束。"
            ]
        case .quiet:
            [
                "适合在安静的位置坐下来听。柔和的电钢琴和贝斯会成为四向练习的声源。",
                "校准后，留意声音如何移动，再缓慢转头跟随。跟上时会听到确认音。"
            ]
        case .midday:
            [
                "午饭后可以短暂离开屏幕，去接杯水或走一小段路。",
                "回到座位后戴好耳机，面向正前方。随着声音移动缓慢转头，跟上时会听到确认音。"
            ]
        case .windowSeat:
            [
                "通勤路上可以放下手机，看看窗外，留意广播与到站信息。",
                "下车后找一个安静、固定的位置坐好，再戴上耳机开始四向寻声。"
            ]
        case .betweenMeetings:
            [
                "两场会议之间，离开屏幕走几步，或者先做一件无需看电脑的小事。",
                "回到座位后让肩膀自然放松，戴上耳机，跟着四个方向的引导音做一轮短练习。"
            ]
        }
    }

    var scenario: String {
        switch self {
        case .training: "工位休息"
        case .eyes: "离屏小憩"
        case .afterWork: "下班前"
        case .quiet: "安静独处"
        case .midday: "午休 · 工位"
        case .windowSeat: "通勤后 · 休息"
        case .betweenMeetings: "开会前 · 工位"
        }
    }

    var preparation: String {
        switch self {
        case .training:
            "坐稳后戴上耳机，放松肩膀。"
        case .eyes:
            "坐稳戴好耳机，把视线从屏幕移开。"
        case .afterWork:
            "放下键鼠，戴好耳机，让双手自然放松。"
        case .quiet:
            "坐好后戴上耳机，把音量调到舒服的位置。"
        case .midday:
            "放下手机，坐稳后戴上耳机。"
        case .windowSeat:
            "下车后找一个安静、固定的位置坐稳，再戴上耳机。"
        case .betweenMeetings:
            "坐稳戴好耳机，让双手和肩膀自然放松。"
        }
    }

    var relatedTracks: [Self] {
        let shelf = Self.scenes.contains(self) ? Self.scenes : Self.featured
        return shelf.filter { $0 != self }
    }

    var clipDuration: TimeInterval { Self.durations[self] ?? 0 }

    private static let durations: [Self: TimeInterval] = Dictionary(uniqueKeysWithValues: allCases.compactMap { track in
        guard let url = track.fileURL, let file = try? AVAudioFile(forReading: url) else { return nil }
        let duration = Double(file.length) / file.processingFormat.sampleRate
        return (track, duration)
    })

    static let recordingArtist = "Kevin MacLeod"

    var musicRecording: (title: String, resource: String, isrc: String) {
        switch self {
        case .training, .betweenMeetings: ("Dream Culture", "dream-culture", "USUAN1300046")
        case .eyes, .midday: ("Meditation Impromptu 01", "meditation-impromptu-01", "USUAN1100163")
        case .afterWork: ("Floating Cities", "floating-cities", "USUAN1600018")
        case .quiet, .windowSeat: ("Clean Soul", "clean-soul", "USUAN1300033")
        }
    }

    var fileURL: URL? {
        Bundle.main.url(forResource: musicRecording.resource, withExtension: "m4a")
    }
}

enum HomeSource: Hashable {
    case monitor, workstation, breakRoutine

    var title: String {
        switch self {
        case .monitor: "OSHA 显示器摆放指南"
        case .workstation: "OSHA 电脑工位指南"
        case .breakRoutine: "HSE 屏幕工作与休息指南"
        }
    }

    var url: URL? {
        let address: String
        switch self {
        case .monitor: address = "https://www.osha.gov/etools/computer-workstations/components/monitors/"
        case .workstation: address = "https://www.osha.gov/etools/computer-workstations/"
        case .breakRoutine: address = "https://www.hse.gov.uk/msd/dse/work-routine.htm"
        }
        return URL(string: address)
    }
}

private enum HomeCatalog {
    static let plans = [
        HomeEntry(
            title: "给手腕松松劲",
            caption: "3 天 · 键鼠习惯",
            summary: "从键盘位置和手腕受力开始",
            artwork: "cover-copia",
            paragraphs: [
                "第 1 天。把键盘和鼠标移到容易够到的位置，留出手臂活动的空间。",
                "第 2 天。打字时观察手腕和前臂是否大致成一条线，试着减少手腕上翘。",
                "第 3 天。在两项工作之间暂时离开键鼠，回到座位后复查前两天的调整。"
            ],
            source: .workstation
        ),
        HomeEntry(
            title: "肩背舒展练习",
            caption: "14 天 · 办公习惯",
            summary: "从调整工位到安排短休",
            artwork: "cover-asleep-versions",
            paragraphs: [
                "第 1 至 4 天。检查屏幕是否在身体正前方，双脚能否自然踩实。",
                "第 5 至 9 天。在两项工作之间安排离屏时间，换个姿势或站起来走一走。",
                "第 10 至 14 天。观察哪些调整最容易坚持，留下适合自己工作节奏的做法。"
            ],
            source: .breakRoutine
        ),
        HomeEntry(
            title: "重新布置工位",
            caption: "7 天 · 工位设置",
            summary: "每天检查一处常用设置",
            artwork: "cover-living-room-songs",
            paragraphs: [
                "前两天检查椅子高度与屏幕位置，让双脚有支撑，屏幕正对身体。",
                "接下来几天，把键盘、鼠标和常用物品放到方便取用的范围内。",
                "一周结束时，按自己最常用的工作姿势复查。"
            ],
            source: .workstation
        )
    ]

    static let articles = [
        HomeEntry(
            title: "把屏幕调到视线高度",
            caption: "工位设置",
            summary: "从屏幕上沿和坐姿开始",
            artwork: "cover-kiasmos",
            articleID: "screen-height",
            paragraphs: [
                "按平时的姿势坐好，把屏幕放在身体正前方。",
                "屏幕上沿可以调整到眼睛同高或略低。调完后再检查屏幕是否看得清、会不会反光。"
            ],
            source: .monitor
        ),
        HomeEntry(
            title: "午后的短休",
            caption: "休息习惯",
            summary: "离开屏幕，走几步再回来",
            artwork: "cover-sonora-lac",
            articleID: "afternoon-break",
            paragraphs: [
                "手头这段工作收尾后，可以去接杯水、走一小段路，或先做一件无需看屏幕的事。",
                "把短休放在两项任务的交界处，回来时更容易找到下一步。"
            ],
            source: .breakRoutine
        ),
        HomeEntry(
            title: "空调下的肩颈保暖",
            caption: "办公室舒适度",
            summary: "留意出风方向和衣物厚度",
            artwork: "cover-island-songs",
            articleID: "air-conditioning",
            paragraphs: [
                "如果座位正对出风口，可以调整出风方向或换一个座位。",
                "随手备一件轻薄外搭，按自己的体感增减。"
            ]
        ),
        HomeEntry(
            title: "第一次四向寻声",
            caption: "练习指南",
            summary: "从连接、校准到听见提示音",
            artwork: "cover-weight-of-darkness",
            articleID: "first-practice",
            paragraphs: [
                "戴上支持头部追踪的耳机，启动后面向正前方停留片刻。普通耳机和扬声器也可以使用仅试听模式。",
                "根据声源位置缓慢抬头、低头或转向左右。点阵随头部朝向变化，亮起的方向文字提示声源位置。",
                "大致朝向声音时会听到短提示音。错过一个方向也可以继续跟随。"
            ],
            linksToPractice: true
        ),
        HomeEntry(
            title: "键鼠与手腕的位置",
            caption: "工位设置",
            summary: "让手腕和前臂保持自然",
            artwork: "cover-atomos",
            articleID: "keyboard-and-mouse",
            paragraphs: [
                "把鼠标放到键盘附近，选一个手臂自然就能碰到的位置。",
                "输入时，让手腕和前臂大致保持同一方向。给手臂留出足够的活动空间。"
            ],
            source: .workstation
        ),
        HomeEntry(
            title: "留几分钟给离屏休息",
            caption: "休息习惯",
            summary: "在两项工作中间换一件事做",
            artwork: "cover-windswept-adan",
            detailArtwork: "cover-swept",
            articleID: "screen-break",
            paragraphs: [
                "把屏幕工作和不需要屏幕的工作交替安排。以任务结束、会议间隔或午饭后作为离屏的时机。",
                "有条件时可以站起来走走，或换一个舒服的姿势。"
            ],
            source: .breakRoutine
        )
    ]
}
