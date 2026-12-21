import SwiftUI
import UIKit

struct RelaxationProfile: View {
    @ObservedObject var history: RelaxationHistory
    let savedFavorites: SavedFavorites

    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .largeTitle) private var durationFontSize: CGFloat = 64
    @State private var selectedDate: Date?

    private let brandColor = Color(.aquaSplash)
    private let panel = Color(uiColor: .secondarySystemGroupedBackground)
    private let locale = Locale(identifier: "zh-Hans")

    var body: some View {
        TimelineView(.everyMinute) { context in
            let calendar = RelaxationHistory.calendar
            let today = calendar.startOfDay(for: context.date)
            let selection = min(selectedDate ?? today, today)
            let day = RelaxationHistory.dayKey(for: selection, calendar: calendar)
            let examples = history.records.isEmpty ? Self.exampleRecords(through: today, calendar: calendar) : []
            let byDay = Dictionary(grouping: examples.isEmpty ? history.records : examples, by: \.day)
            let totals = byDay.mapValues { $0.reduce(0) { $0 + $1.duration } }

            ScrollView {
                VStack(spacing: ContentPageLayout.sectionSpacing) {
                    overview(duration: totals[day, default: 0], day: day)

                    VStack(alignment: .leading, spacing: ContentPageLayout.sectionSpacing) {
                        ContentSection("放松足迹") {
                            RelaxationCalendar(
                                calendar: calendar,
                                today: today,
                                selectedDate: selection,
                                dailyTotals: totals,
                                tint: brandColor,
                                panel: panel,
                                selectDate: { selectedDate = $0 }
                            )
                        }
                        dayDetails(selection, records: byDay[day] ?? [])
                        favoriteAudio
                        favoriteArticles
                    }
                    .contentColumn()
                }
                .contentScrollPadding()
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        }
        .background(Color.black.ignoresSafeArea())
    }

    private func overview(duration: TimeInterval, day: Int) -> some View {
        let progress = min(duration / RelaxationHistory.dailyGoal, 1)
        let title = "放松时长"
        let assessment = dailyAssessment(for: duration)
        let arc = RelaxationProgressArc(progress: progress, tint: brandColor).id(day)
        let labels = overviewLabels(duration, title: title, assessment: assessment)

        return Group {
            if textSize.isAccessibilitySize {
                VStack(spacing: ContentPageLayout.itemSpacing) {
                    arc
                    labels
                }
            } else {
                ZStack(alignment: .top) {
                    arc
                    labels.padding(.top, 64)
                }
            }
        }
        .padding(.top, ContentPageLayout.itemSpacing)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(durationText(duration))，\(assessment)")
    }

    private func overviewLabels(_ duration: TimeInterval, title: String, assessment: String) -> some View {
        VStack(spacing: 4) {
            Text(Duration.seconds(Int(duration)).formatted(.time(pattern: .minuteSecond)))
                .font(.system(size: durationFontSize, weight: .semibold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title)
                .font(.headline)
            Text(assessment)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, ContentPageLayout.inset)
    }

    private func dayDetails(_ date: Date, records: [RelaxationRecord]) -> some View {
        let ordered = records.sorted { $0.updatedAt > $1.updatedAt }
        return ContentSection("当日记录 · \(date.formatted(.dateTime.month().day().locale(locale)))") {
            VStack(alignment: .leading, spacing: 0) {
                if ordered.isEmpty {
                    Text("当天暂无放松记录")
                        .foregroundStyle(.secondary)
                        .padding()
                } else {
                    ForEach(Array(ordered.enumerated()), id: \.element.id) { index, record in
                        if index > 0 { Divider() }
                        LabeledContent(record.trackName, value: durationText(record.duration))
                            .padding()
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(panel, in: .rect(cornerRadius: ContentPageLayout.inset))
        }
    }

    private var favoriteAudio: some View {
        favoriteSection("收藏音频", empty: "暂无收藏音频",
                        items: DailyAudio.allCases.filter { savedFavorites.contains($0) },
                        titleFor: \.rawValue, route: AppRoute.audio)
    }

    private var favoriteArticles: some View {
        favoriteSection("收藏文章", empty: "暂无收藏文章",
                        items: HomeShelf.articles.entries.filter { savedFavorites.contains($0) },
                        titleFor: \.title, route: AppRoute.item)
    }

    private func favoriteSection<Item: Identifiable>(
        _ title: String,
        empty: String,
        items: [Item],
        titleFor: KeyPath<Item, String>,
        route: @escaping (Item) -> AppRoute
    ) -> some View {
        ContentSection(title) {
            VStack(alignment: .leading, spacing: 0) {
                if items.isEmpty {
                    Text(empty)
                        .foregroundStyle(.secondary)
                        .padding()
                } else {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        if index > 0 { Divider() }
                        NavigationLink(value: route(item)) {
                            HStack {
                                Text(item[keyPath: titleFor])
                                Spacer()
                                Image(systemName: "chevron.forward")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .accessibilityHidden(true)
                            }
                            .padding()
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(panel, in: .rect(cornerRadius: ContentPageLayout.inset))
        }
    }

    private func dailyAssessment(for duration: TimeInterval) -> String {
        if duration >= RelaxationHistory.dailyGoal { return "做得好，记得劳逸结合" }
        if duration > 0 { return "做得好，坐久了记得起来活动" }
        return "别坐太久，记得起来活动一下"
    }

    private func durationText(_ duration: TimeInterval) -> String {
        Duration.seconds(Int(duration)).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated)
            .locale(locale))
    }

    private static func exampleRecords(through today: Date, calendar: Calendar) -> [RelaxationRecord] {
        #if DEBUG && targetEnvironment(simulator)
        return exampleSessions.enumerated().compactMap { index, session in
            guard let date = calendar.date(byAdding: .day, value: -session.daysAgo, to: today) else { return nil }
            return RelaxationRecord(
                id: session.id,
                runID: session.id,
                day: RelaxationHistory.dayKey(for: date, calendar: calendar),
                trackName: session.track.rawValue,
                duration: session.seconds,
                updatedAt: date.addingTimeInterval(TimeInterval(index))
            )
        }
        #else
        return []
        #endif
    }

    #if DEBUG && targetEnvironment(simulator)
    private struct ExampleSession {
        let id = UUID()
        let daysAgo: Int
        let track: DailyAudio
        let seconds: TimeInterval
    }

    private static let exampleSessions: [ExampleSession] = {
        let dailyDurations: [[TimeInterval]] = [
            [95, 65], [195], [173, 162], [], [302], [132], [215, 103],
            [], [324], [242], [114, 91, 123], [189], [205, 145],
            [], [], [163], [148, 152], [208, 102, 135], [78]
        ]
        let tracks = DailyAudio.allCases

        return (0..<90).flatMap { daysAgo in
            dailyDurations[daysAgo % dailyDurations.count].enumerated().map { index, seconds in
                let track = tracks[(daysAgo + index) % tracks.count]
                return ExampleSession(daysAgo: daysAgo, track: track, seconds: seconds)
            }
        }
    }()
    #endif
}

private struct RelaxationProgressArc: View {
    let progress: Double
    let tint: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasEntered = false

    var body: some View {
        let shownProgress = hasEntered || reduceMotion ? progress : 0

        ArcDrawing(progress: shownProgress, tint: tint)
            .aspectRatio(2.35, contentMode: .fit)
            .clipped()
            .animation(reduceMotion ? nil : .easeOut(duration: 0.7), value: shownProgress)
            .accessibilityHidden(true)
            .task {
                do {
                    try await Task.sleep(for: .milliseconds(40))
                    hasEntered = true
                } catch {}
            }
    }
}

private struct ArcDrawing: View, Animatable {
    var progress: Double
    let tint: Color

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { context, size in
            guard size.width > 0 else { return }
            let thickness = min(size.width * 0.096, 48)
            // The circle is wider than the viewport so both ends run offscreen.
            let radius = size.width * 0.66
            let center = CGPoint(x: size.width / 2, y: radius + thickness / 2)
            let halfSpan = asin(Double((size.width + thickness) / (2 * radius)))
            let peak = 1.5 * Double.pi
            let start = peak - halfSpan
            let sweep = 2 * halfSpan
            let stroke = StrokeStyle(lineWidth: thickness, lineCap: .round)

            func arc(endingAt angle: Double) -> Path {
                Path { path in
                    path.addArc(center: center, radius: radius, startAngle: .radians(start),
                                endAngle: .radians(angle), clockwise: false)
                }
            }

            context.stroke(arc(endingAt: start + sweep), with: .color(tint.opacity(0.18)), style: stroke)
            if progress > 0 {
                let angle = start + sweep * progress
                context.stroke(arc(endingAt: angle), with: .color(tint), style: stroke)
                let x = center.x + radius * cos(angle)
                let y = center.y + radius * sin(angle)
                let dot = thickness * 0.8
                let marker = CGRect(x: x - dot / 2, y: y - dot / 2, width: dot, height: dot)
                context.fill(Path(ellipseIn: marker), with: .color(.white))
            }
        }
    }
}

private struct RelaxationCalendar: View {
    let calendar: Calendar
    let today: Date
    let selectedDate: Date
    let dailyTotals: [Int: TimeInterval]
    let tint: Color
    let panel: Color
    let selectDate: (Date) -> Void

    @State private var visibleMonth: Date?
    @State private var monthToJump = Date()
    @State private var showsMonthPicker = false

    private let locale = Locale(identifier: "zh-Hans")
    private let gridSpacing: CGFloat = 4

    var body: some View {
        let currentMonth = calendar.dateInterval(of: .month, for: today)?.start ?? today
        let month = visibleMonth ?? currentMonth
        let firstWeekday = calendar.firstWeekday - 1
        let leadingDays = (calendar.component(.weekday, from: month) - 1 - firstWeekday + 7) % 7
        let dayCount = calendar.range(of: .day, in: .month, for: month)?.count ?? 0
        let weekdays = calendar.veryShortStandaloneWeekdaySymbols

        VStack(spacing: 16) {
            monthControls(for: month, currentMonth: currentMonth)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: gridSpacing), count: 7), spacing: gridSpacing) {
                ForEach(0..<7, id: \.self) { index in
                    Text(weekdays[(firstWeekday + index) % 7])
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }

                ForEach(0..<(leadingDays + dayCount), id: \.self) { index in
                    if index < leadingDays {
                        Color.clear
                            .frame(height: 44)
                            .accessibilityHidden(true)
                    } else if let date = calendar.date(byAdding: .day, value: index - leadingDays, to: month) {
                        dayCell(date)
                    }
                }
            }
        }
        .padding(16)
        .background(panel, in: .rect(cornerRadius: ContentPageLayout.inset))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("放松热力日历")
        .sheet(isPresented: $showsMonthPicker) {
            NavigationStack {
                MonthWheel(date: $monthToJump, calendar: calendar, latestDate: today)
                    .contentColumn()
                    .inlinePageTitle("选择月份")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("取消", role: .cancel) { showsMonthPicker = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("完成") {
                                visibleMonth = calendar.dateInterval(of: .month, for: monthToJump)?.start
                                showsMonthPicker = false
                            }
                        }
                    }
            }
            .presentationDetents([.medium])
        }
    }

    private func dayCell(_ date: Date) -> some View {
        let selected = calendar.isDate(date, inSameDayAs: selectedDate)
        let seconds = dailyTotals[RelaxationHistory.dayKey(for: date, calendar: calendar), default: 0]
        let reached = seconds >= RelaxationHistory.dailyGoal
        let tile = RoundedRectangle(cornerRadius: gridSpacing * 2)

        return Button {
            selectDate(date)
        } label: {
            Text(calendar.component(.day, from: date), format: .number)
                .font(.subheadline.monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .foregroundStyle(reached ? Color.black : date <= today ? .white : .secondary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(date > today)
        .background {
            if seconds > 0 { tile.fill(reached ? tint : tint.opacity(0.34)) }
        }
        .overlay {
            if selected {
                tile.strokeBorder(reached ? .white : tint, lineWidth: 1.5)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityLabel(date.formatted(.dateTime.month().day().weekday(.wide).locale(locale)))
        .accessibilityValue(reached ? "已达标" : seconds > 0 ? "部分完成" : "未练习")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func monthControls(for month: Date, currentMonth: Date) -> some View {
        HStack(spacing: ContentPageLayout.itemSpacing) {
            monthButton("上个月", icon: "chevron.backward", offset: -1, from: month)

            Button {
                monthToJump = month
                showsMonthPicker = true
            } label: {
                Text(month.formatted(.dateTime.year().month().locale(locale)))
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("选择月份")

            monthButton("下个月", icon: "chevron.forward", offset: 1, from: month)
                .disabled(month >= currentMonth)
        }
    }

    private func monthButton(_ title: String, icon: String, offset: Int, from month: Date) -> some View {
        Button {
            visibleMonth = calendar.date(byAdding: .month, value: offset, to: month)
        } label: {
            Label(title, systemImage: icon)
                .labelStyle(.iconOnly)
                .font(.subheadline.weight(.semibold))
                .frame(width: 32, height: 32)
                .background(.fill.tertiary, in: .circle)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

private struct MonthWheel: UIViewRepresentable {
    @Binding var date: Date
    let calendar: Calendar
    let latestDate: Date

    func makeCoordinator() -> Coordinator {
        Coordinator(date: $date)
    }

    func makeUIView(context: Context) -> UIDatePicker {
        let picker = UIDatePicker()
        picker.preferredDatePickerStyle = .wheels
        picker.datePickerMode = .yearAndMonth
        picker.addTarget(context.coordinator, action: #selector(Coordinator.dateChanged(_:)), for: .valueChanged)
        return picker
    }

    func updateUIView(_ picker: UIDatePicker, context: Context) {
        context.coordinator.date = $date
        picker.calendar = calendar
        picker.locale = calendar.locale
        picker.maximumDate = latestDate
        if !calendar.isDate(picker.date, equalTo: date, toGranularity: .month) {
            picker.setDate(date, animated: false)
        }
    }

    final class Coordinator: NSObject {
        var date: Binding<Date>

        init(date: Binding<Date>) { self.date = date }

        @objc func dateChanged(_ picker: UIDatePicker) {
            date.wrappedValue = picker.date
        }
    }
}
