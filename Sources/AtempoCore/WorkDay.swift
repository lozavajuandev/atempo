import Foundation

/// The hours of one weekday, in minutes since midnight. An end before the start falls on the next day.
public struct WorkHours: Codable, Equatable, Sendable {
    public var start: Int
    public var end: Int
    public init(start: Int = 8 * 60, end: Int = 17 * 60) { self.start = start; self.end = end }
    public var isValid: Bool { (0..<1440).contains(start) && (0..<1440).contains(end) && start != end }
    public var overnight: Bool { end < start }
    public var minutes: Int { end - start + (overnight ? 1440 : 0) }
}

/// The hours someone set for their week. It only suggests when to check in and out. Nothing is recorded because of it.
public struct WorkSchedule: Codable, Equatable, Sendable {
    public var enabled: Bool
    /// By weekday as Calendar counts them, where 1 is Sunday. A missing one is a free day.
    public var days: [Int: WorkHours]
    /// Asks at the start and at the end.
    public var reminds: Bool
    public init(enabled: Bool = false, days: [Int: WorkHours] = Dictionary(uniqueKeysWithValues: (2...6).map { ($0, WorkHours()) }), reminds: Bool = true) {
        self.enabled = enabled; self.days = days; self.reminds = reminds
    }
    public var isValid: Bool { days.allSatisfy { (1...7).contains($0.key) && $0.value.isValid } }

    /// The hours that begin on this day.
    public func shift(beginning day: Date, calendar: Calendar = .current) -> DateInterval? {
        guard let hours = days[calendar.component(.weekday, from: day)] else { return nil }
        func moment(_ minutes: Int, _ day: Date) -> Date? { calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day) }
        guard let start = moment(hours.start, day), let last = hours.overnight ? calendar.date(byAdding: .day, value: 1, to: day) : day,
              let end = moment(hours.end, last), end > start else { return nil }
        return DateInterval(start: start, end: end)
    }
    /// The hours this moment belongs to: a night that has not ended yet, or the ones of its own day.
    public func shift(at date: Date, calendar: Calendar = .current) -> DateInterval? {
        if let before = calendar.date(byAdding: .day, value: -1, to: date), let night = shift(beginning: before, calendar: calendar), date < night.end { return night }
        return shift(beginning: date, calendar: calendar)
    }
}

/// From a check in to its check out. A day has several when someone comes back later.
public struct WorkDay: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var start: Date
    public var end: Date?
    /// Lunch and time AFK, which do not count as work.
    public internal(set) var pauses: [TimeSpan]
    /// When the Mac was last used. It answers for a check out that never came.
    public internal(set) var seen: Date
    /// Nobody checked out, so `end` is only when the Mac was last used.
    public var estimated: Bool

    public init(id: UUID = UUID(), start: Date, end: Date? = nil, pauses: [TimeSpan] = [], estimated: Bool = false) {
        self.id = id; self.start = start; self.end = end; self.pauses = pauses; self.seen = max(start, end ?? start); self.estimated = estimated
    }

    /// Time at work, without the pauses. The clock stops at `away` while the person is out.
    public func spans(until now: Date, away: Date? = nil) -> [TimeSpan] {
        let stop = end ?? min(now, away ?? now)
        var result: [TimeSpan] = [], from = start
        for pause in MetricsAggregator.union(pauses) where pause.end > from && pause.start < stop {
            if pause.start > from { result.append(TimeSpan(start: from, end: pause.start)) }
            from = pause.end
        }
        if stop > from { result.append(TimeSpan(start: from, end: stop)) }
        return result
    }

    /// Past this, one check in can no longer be the same day of work.
    static let limit: TimeInterval = 24 * 3600
    /// A Mac left alone this long into another day means the person went home, and what follows is another day.
    static let rest: TimeInterval = 4 * 3600
    func isForgotten(at date: Date, calendar: Calendar) -> Bool {
        end == nil && (date.timeIntervalSince(start) >= Self.limit ||
            date.timeIntervalSince(seen) >= Self.rest && !calendar.isDate(seen, inSameDayAs: date))
    }
}

/// A question about the day, when it is time for it.
public enum WorkPrompt: Equatable, Sendable { case checkIn(DateInterval), checkOut(DateInterval) }

/// Every check in and check out on this Mac, oldest first. Dates come from the caller.
public struct WorkLog: Equatable, Sendable {
    public private(set) var days: [WorkDay]
    public init(_ days: [WorkDay] = []) { self.days = days.sorted { $0.start < $1.start } }

    /// The one still open.
    public var current: WorkDay? { days.last { $0.end == nil } }
    /// The latest one that ended.
    public var last: WorkDay? { days.filter { $0.end != nil }.max { $0.end! < $1.end! } }
    /// What began on this day, whatever is still open and a night that ended a moment ago.
    public func day(of date: Date, calendar: Calendar = .current) -> [WorkDay] {
        days.filter { day in
            guard let end = day.end, !calendar.isDate(day.start, inSameDayAs: date) else { return true }
            return end <= date && date.timeIntervalSince(end) < WorkDay.rest && calendar.isDate(end, inSameDayAs: date)
        }
    }

    /// Checking out by mistake and right back in goes on with the same day.
    static let slip: TimeInterval = 5 * 60
    /// Checking in by mistake and right back out leaves no trace.
    static let least: TimeInterval = 60

    /// An earlier `date` tells when the person really started. It never overlaps what is already there.
    @discardableResult public mutating func checkIn(at date: Date, now: Date) -> WorkDay? {
        guard current == nil else { return nil }
        if let last, let end = last.end, !last.estimated, now >= end, now.timeIntervalSince(end) < Self.slip {
            return change(last.id) { $0.end = nil; $0.seen = now }
        }
        var day = WorkDay(start: max(min(date, now), min(last?.end ?? .distantPast, now)))
        day.seen = now
        put(day)
        return day
    }
    /// Returns the day that ended and whether it was long enough to keep.
    @discardableResult public mutating func checkOut(at date: Date) -> (day: WorkDay, kept: Bool)? {
        guard let current, let ended = change(current.id, { $0.end = max($0.start, date) }) else { return nil }
        let kept = ended.end!.timeIntervalSince(ended.start) >= Self.least
        if !kept { remove(ended.id) }
        return (ended, kept)
    }
    /// Lunch or time AFK that has just ended.
    @discardableResult public mutating func pause(_ span: TimeSpan) -> WorkDay? {
        guard let current, span.end > current.start, span.duration > 0 else { return nil }
        return change(current.id) { $0.pauses = MetricsAggregator.union($0.pauses + [TimeSpan(start: max(span.start, $0.start), end: span.end)]) }
    }
    /// The Mac was in use at this moment.
    public mutating func touch(_ date: Date) {
        guard let current, date > current.seen else { return }
        change(current.id) { $0.seen = date }
    }
    /// Ends a day nobody checked out of when the Mac was last used. Ask before recording a new use.
    @discardableResult public mutating func closeForgotten(at date: Date, calendar: Calendar = .current) -> WorkDay? {
        guard let current, current.isForgotten(at: date, calendar: calendar) else { return nil }
        return change(current.id) { $0.end = max($0.start, $0.seen); $0.estimated = true }
    }

    /// Whether to ask something now. Skipping a check in lasts for the whole shift.
    public func prompt(for schedule: WorkSchedule, at now: Date, skipped: Date? = nil, calendar: Calendar = .current) -> WorkPrompt? {
        guard schedule.enabled, schedule.reminds else { return nil }
        if let current {
            guard let shift = schedule.shift(at: current.start, calendar: calendar), shift.end > current.start, now >= shift.end else { return nil }
            return .checkOut(shift)
        }
        guard let shift = schedule.shift(at: now, calendar: calendar), now >= shift.start, now < shift.end, skipped != shift.start,
              last?.end ?? .distantPast <= shift.start else { return nil }
        return .checkIn(shift)
    }

    /// Adds a day or replaces the one with the same id.
    public mutating func put(_ day: WorkDay) {
        days.removeAll { $0.id == day.id }
        days.append(day)
        days.sort { $0.start < $1.start }
    }
    public mutating func remove(_ id: UUID) { days.removeAll { $0.id == id } }
    @discardableResult private mutating func change(_ id: UUID, _ edit: (inout WorkDay) -> Void) -> WorkDay? {
        guard let index = days.firstIndex(where: { $0.id == id }) else { return nil }
        edit(&days[index])
        return days[index]
    }

    /// Time that overlaps counts once.
    public static func worked(_ days: [WorkDay], until now: Date, away: Date? = nil) -> TimeInterval {
        MetricsAggregator.union(days.flatMap { $0.spans(until: now, away: $0.end == nil ? away : nil) }).reduce(0) { $0 + $1.duration }
    }
}

extension CSVExporter {
    public static func workdays(_ days: [WorkDay], until now: Date) -> String {
        let formatter = ISO8601DateFormatter()
        let rows = days.sorted { $0.start < $1.start }.map { day -> String in
            let worked = WorkLog.worked([day], until: now), whole = (day.end ?? max(now, day.start)).timeIntervalSince(day.start)
            return [formatter.string(from: day.start), day.end.map(formatter.string) ?? "", String(Int(worked.rounded())),
                    String(Int((whole - worked).rounded())), String(day.estimated)].map(escape).joined(separator: ",")
        }
        return (["check_in,check_out,worked_seconds,away_seconds,check_out_estimated"] + rows).joined(separator: "\r\n") + "\r\n"
    }
}
