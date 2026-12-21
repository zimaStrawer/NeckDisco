import Combine
import Foundation

struct RelaxationRecord: Codable, Identifiable {
    let id: UUID
    let runID: UUID
    let day: Int
    let trackName: String
    var duration: TimeInterval
    var updatedAt: Date
}

@MainActor
final class RelaxationHistory: ObservableObject {
    static let dailyGoal: TimeInterval = 5 * 60

    private static let storageKey = "relaxationHistory"
    private let defaults: UserDefaults
    private var unsavedDuration: TimeInterval = 0

    @Published private(set) var records: [RelaxationRecord]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        records = defaults.data(forKey: Self.storageKey)
            .flatMap { try? JSONDecoder().decode([RelaxationRecord].self, from: $0) } ?? []
    }

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "zh-Hans")
        calendar.timeZone = .autoupdatingCurrent
        calendar.firstWeekday = 2
        return calendar
    }

    static func dayKey(for date: Date, calendar: Calendar) -> Int {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return ((parts.year ?? 0) * 100 + (parts.month ?? 0)) * 100 + (parts.day ?? 0)
    }

    /// Called with a continuous interval of validated training samples.
    func add(_ duration: TimeInterval, endingAt end: Date, runID: UUID, trackName: String) {
        let calendar = Self.calendar
        let start = end.addingTimeInterval(-duration)
        var cursor = start
        var remaining = duration
        var updated = records

        while cursor < end, let day = calendar.dateInterval(of: .day, for: cursor) {
            let segmentEnd = min(end, day.end)
            let dayKey = Self.dayKey(for: cursor, calendar: calendar)
            let segmentDuration = segmentEnd == end ? remaining : segmentEnd.timeIntervalSince(cursor)
            if let index = updated.firstIndex(where: { $0.runID == runID && $0.day == dayKey }) {
                updated[index].duration += segmentDuration
                updated[index].updatedAt = segmentEnd
            } else {
                updated.append(RelaxationRecord(id: UUID(), runID: runID, day: dayKey, trackName: trackName,
                                                duration: segmentDuration, updatedAt: segmentEnd))
            }
            remaining -= segmentDuration
            cursor = segmentEnd
        }

        records = updated
        unsavedDuration += duration
        if unsavedDuration >= 5 { save() }
    }

    func save() {
        guard unsavedDuration > 0, let data = try? JSONEncoder().encode(records) else { return }
        defaults.set(data, forKey: Self.storageKey)
        unsavedDuration = 0
    }
}
