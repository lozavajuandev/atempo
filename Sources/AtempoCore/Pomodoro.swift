import Foundation

public enum SessionKind: String, Codable, Sendable { case focus, shortBreak, longBreak
    public var title: String { switch self { case .focus: return "Focus"; case .shortBreak: return "Short break"; case .longBreak: return "Long break" } }
}
public enum TimerPhase: String, Codable, Sendable { case ready, running, paused }
public struct TimerConfiguration: Codable, Equatable, Sendable {
    /// Zero has no limit: focus counts up until the person ends it.
    public var focus: TimeInterval
    public var shortBreak: TimeInterval
    public var longBreak: TimeInterval
    /// Focus sessions in a cycle. The last one leads to the long break. Zero only takes short breaks.
    public var rounds: Int
    public static let roundRange = 0...12
    public init(focus: TimeInterval = 25 * 60, shortBreak: TimeInterval = 5 * 60, longBreak: TimeInterval = 15 * 60, rounds: Int = 4) {
        self.focus = focus == 0 ? 0 : max(1, focus); self.shortBreak = max(1, shortBreak); self.longBreak = max(1, longBreak)
        self.rounds = min(Self.roundRange.upperBound, max(0, rounds))
    }
    private enum CodingKeys: String, CodingKey { case focus, shortBreak, longBreak, rounds }
    /// Settings, profiles and sessions saved before cycles could change always took four.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        focus = try values.decode(TimeInterval.self, forKey: .focus)
        shortBreak = try values.decode(TimeInterval.self, forKey: .shortBreak)
        longBreak = try values.decode(TimeInterval.self, forKey: .longBreak)
        rounds = try values.decodeIfPresent(Int.self, forKey: .rounds) ?? 4
    }
    /// One whole cycle, or nil when focus has no limit or there is no long break to end it.
    public var cycle: TimeInterval? {
        guard focus > 0, rounds > 0 else { return nil }
        return focus * Double(rounds) + shortBreak * Double(rounds - 1) + longBreak
    }
    public func duration(for kind: SessionKind) -> TimeInterval {
        switch kind { case .focus: return focus; case .shortBreak: return shortBreak; case .longBreak: return longBreak }
    }
}
public struct FocusSession: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var kind: SessionKind
    public var startedAt: Date
    public var endedAt: Date?
    public var plannedDuration: TimeInterval
    public var segments: [TimeSpan]
    public var completed: Bool
    public var profile: FocusProfile?
    /// Minutes the person added near the end. The planned length stays as it was.
    public var extra: TimeInterval?
    public var elapsed: TimeInterval { segments.reduce(0) { $0 + $1.duration } }
    /// An open session has no planned length. Ending it is finishing it.
    public var isOpen: Bool { plannedDuration == 0 }
    /// A forgotten open session stops here, so it cannot fill several days or keep apps blocked.
    public static let openLimit: TimeInterval = 12 * 3600
    public var limit: TimeInterval { isOpen ? Self.openLimit : target }
    /// What the clock counts down to. Zero has no limit.
    public var target: TimeInterval { isOpen ? 0 : plannedDuration + (extra ?? 0) }
    public init(id: UUID = UUID(), kind: SessionKind, startedAt: Date, plannedDuration: TimeInterval,
                segments: [TimeSpan] = [], endedAt: Date? = nil, completed: Bool = false, profile: FocusProfile? = nil) {
        self.id = id; self.kind = kind; self.startedAt = startedAt; self.plannedDuration = plannedDuration
        self.segments = segments; self.endedAt = endedAt; self.completed = completed
        self.profile = profile
    }
}
extension FocusSession {
    /// The time of day when this much of the session had passed, or will have passed by carrying on from `now`.
    public func moment(at elapsed: TimeInterval, now: Date) -> Date {
        var left = max(0, elapsed)
        for span in segments {
            if left <= span.duration { return span.start.addingTimeInterval(left) }
            left -= span.duration
        }
        return now.addingTimeInterval(left)
    }
}
public struct TimerSnapshot: Codable, Sendable {
    public var session: FocusSession?
    public var completedFocusCount: Int
    public var nextKind: SessionKind
    // Absent from checkpoints saved before cycles could change.
    var round: Int? = nil
    var rounds: Int? = nil
    var absence: Absence? = nil
    var lastLunch: Date? = nil
    private enum CodingKeys: String, CodingKey {
        case session, completedFocusCount, nextKind, round, rounds, lastLunch
        // Lunch was the only way to leave at first.
        case absence = "lunch"
    }
}

/// Time away from the Mac, for lunch or anything else. It follows the clock on the wall, so it goes on while the Mac sleeps.
/// Nothing about it reaches the history.
public struct Absence: Codable, Equatable, Sendable {
    public enum Reason: String, Codable, CaseIterable, Sendable {
        case lunch, afk
        /// Minutes offered beside the button.
        public var choices: [Int] { self == .lunch ? [30, 45, 60, 90] : [5, 15, 30, 60] }
    }
    public static let range = 5...240
    /// Someone who never said they were back is not away any more.
    public static let limit: TimeInterval = 4 * 3600
    /// Back sooner than this, lunch has not happened yet.
    public static let meal: TimeInterval = 10 * 60
    public let reason: Reason
    public let start: Date
    public private(set) var planned: TimeInterval
    public init(_ reason: Reason, start: Date, planned: TimeInterval) {
        self.reason = reason; self.start = start; self.planned = min(Self.limit, max(60, planned))
    }
    private enum CodingKeys: String, CodingKey { case reason, start, planned }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        reason = try values.decodeIfPresent(Reason.self, forKey: .reason) ?? .lunch
        start = try values.decode(Date.self, forKey: .start)
        planned = try values.decode(TimeInterval.self, forKey: .planned)
    }

    public var back: Date { start.addingTimeInterval(planned) }
    public func away(at date: Date) -> TimeInterval { max(0, date.timeIntervalSince(start)) }
    public func isOver(at date: Date) -> Bool { date >= back }
    public func isForgotten(at date: Date) -> Bool { away(at: date) >= Self.limit }
    /// More time counts from now once the first plan has passed.
    mutating func extend(by seconds: TimeInterval, at date: Date) {
        planned = min(Self.limit, max(planned, away(at: date)) + max(0, seconds))
    }
}

/// What happens when focus ends, and when its break does.
public struct RestPlan: Codable, Equatable, Sendable {
    public enum Style: String, Codable, CaseIterable, Sendable {
        /// The break starts by itself and covers the screen.
        case screen
        /// The break starts by itself and stays in the menu bar.
        case quiet
        /// The person starts it.
        case manual
    }
    public static let notices = [0, 10, 30, 60]
    public var style: Style
    /// Seconds of warning before the screen is covered. Zero gives none.
    public var notice: Int
    /// The next focus session follows the break by itself.
    public var continues: Bool
    public init(style: Style = .screen, notice: Int = 30, continues: Bool = false) {
        self.style = style; self.notice = notice; self.continues = continues
    }
    public var isValid: Bool { (0...600).contains(notice) }

    /// Seconds left before the screen is covered, once it is time to say so.
    public func warning(for timer: PomodoroEngine, at monotonic: TimeInterval) -> TimeInterval? {
        guard style == .screen, notice > 0, timer.phase == .running, let session = timer.session,
              session.kind == .focus, !session.isOpen, session.target > Double(notice) else { return nil }
        let left = session.target - timer.elapsed(at: monotonic)
        return left > 0 && left <= Double(notice) ? left : nil
    }
}

/// Durations use monotonic time. Wall-clock spans are metadata for report intersections.
public struct PomodoroEngine: Sendable {
    public private(set) var phase: TimerPhase = .ready
    public private(set) var session: FocusSession?
    public private(set) var completedFocusCount = 0
    public private(set) var nextKind: SessionKind = .focus
    /// Focus sessions completed since the last long break.
    public private(set) var round = 0
    /// How many the current cycle asks for, as set when its latest session began.
    public private(set) var rounds = 4
    /// Set while the person is away. The timer never runs then.
    public private(set) var absence: Absence?
    /// When the latest lunch began. Only this one is kept, to offer lunch once a day.
    public private(set) var lastLunch: Date?
    private var segmentStart: Date?
    private var segmentMonotonic: TimeInterval?
    public init(snapshot: TimerSnapshot? = nil) {
        if let snapshot {
            session = snapshot.session; completedFocusCount = snapshot.completedFocusCount; nextKind = snapshot.nextKind
            phase = session == nil ? .ready : .paused
            rounds = snapshot.rounds ?? 4
            absence = snapshot.absence; lastLunch = snapshot.lastLunch
            round = snapshot.round ?? (nextKind == .longBreak || session?.kind == .longBreak ? 4 : completedFocusCount % 4)
        }
    }
    public func elapsed(at monotonic: TimeInterval) -> TimeInterval {
        guard let session else { return 0 }
        let live = segmentMonotonic.map { max(0, monotonic - $0) } ?? 0
        return min(session.limit, session.elapsed + live)
    }
    /// What this session, or the next one, is set to last. Zero has no limit.
    public func planned(_ configuration: TimerConfiguration) -> TimeInterval {
        session?.target ?? configuration.duration(for: nextKind)
    }
    /// Nil when there is no limit to count down to.
    public func remaining(at monotonic: TimeInterval, configuration: TimerConfiguration) -> TimeInterval? {
        let planned = planned(configuration)
        return planned == 0 ? nil : max(0, planned - elapsed(at: monotonic))
    }
    public mutating func start(kind: SessionKind? = nil, configuration: TimerConfiguration, at date: Date, monotonic: TimeInterval,
                               profile: FocusProfile? = nil) {
        guard phase == .ready else { return }
        let kind = kind ?? nextKind
        let configuration = profile?.timer ?? configuration
        // Going straight to focus instead of the long break starts a new cycle.
        if kind == .focus && nextKind == .longBreak { round = 0 }
        rounds = configuration.rounds
        session = FocusSession(kind: kind, startedAt: date, plannedDuration: configuration.duration(for: kind), profile: profile)
        phase = .running; segmentStart = date; segmentMonotonic = monotonic; endAbsence(at: date)
    }
    public mutating func resume(at date: Date, monotonic: TimeInterval) {
        guard phase == .paused else { return }
        endAbsence(at: date)
        phase = .running; segmentStart = date; segmentMonotonic = monotonic
    }
    @discardableResult public mutating func tick(at date: Date, monotonic: TimeInterval) -> FocusSession? {
        guard phase == .running, let run = session, elapsed(at: monotonic) >= run.limit else { return nil }
        closeSegment(monotonic: monotonic)
        session?.completed = true
        let endedAt = session?.segments.last?.end ?? date
        session?.endedAt = endedAt
        return finish()
    }
    @discardableResult public mutating func pause(at date: Date, monotonic: TimeInterval) -> FocusSession? {
        if let complete = tick(at: date, monotonic: monotonic) { return complete }
        guard phase == .running else { return nil }
        closeSegment(monotonic: monotonic); phase = .paused
        return nil
    }
    public mutating func end(at date: Date, monotonic: TimeInterval) -> FocusSession? {
        if let complete = tick(at: date, monotonic: monotonic) { return complete }
        guard let run = session else { return nil }
        closeSegment(monotonic: monotonic); session?.endedAt = date
        // Stopping during added minutes keeps the session that was already complete.
        // Dates round segments by less than a microsecond.
        if run.isOpen || (session?.elapsed ?? 0) >= run.plannedDuration - 0.001 { session?.completed = true }
        return finish()
    }
    /// Rest a little before the time is up, without losing the session.
    public mutating func wrapUp(at date: Date, monotonic: TimeInterval) -> FocusSession? {
        if let complete = tick(at: date, monotonic: monotonic) { return complete }
        guard phase == .running, session?.kind == .focus else { return nil }
        closeSegment(monotonic: monotonic); session?.endedAt = date; session?.completed = true
        return finish()
    }
    /// A few more minutes for the focus session in progress.
    public mutating func extend(by seconds: TimeInterval) {
        guard let run = session, run.kind == .focus, !run.isOpen, seconds > 0 else { return }
        session?.extra = (run.extra ?? 0) + seconds
    }
    /// Leaves a break and goes back to the session it followed for a few more minutes. Returns the break that was cut short.
    /// The session counts once and the cycle stays where it was, so the same break comes back afterwards.
    public mutating func postpone(to focus: FocusSession, by seconds: TimeInterval, at date: Date, monotonic: TimeInterval) -> FocusSession? {
        guard phase != .ready, session?.kind != .focus, focus.kind == .focus, focus.completed, !focus.isOpen, seconds > 0 else { return nil }
        let round = round
        let interrupted = end(at: date, monotonic: monotonic)
        completedFocusCount = max(0, completedFocusCount - 1)
        self.round = max(0, round - 1)
        nextKind = .focus
        session = focus
        session?.completed = false; session?.endedAt = nil
        session?.extra = focus.elapsed + seconds - focus.plannedDuration
        phase = .running; segmentStart = date; segmentMonotonic = monotonic
        return interrupted
    }
    /// Leaves the Mac. Focus waits where it is, and a break turns into time away. Returns the session that ended, if any did.
    @discardableResult public mutating func leave(_ reason: Absence.Reason, for planned: TimeInterval, at date: Date, monotonic: TimeInterval) -> FocusSession? {
        guard absence == nil else { return nil }
        let finished = session?.kind == .focus ? pause(at: date, monotonic: monotonic) : end(at: date, monotonic: monotonic)
        absence = Absence(reason, start: date, planned: planned)
        return finished
    }
    public mutating func extendAbsence(by seconds: TimeInterval, at date: Date) { absence?.extend(by: seconds, at: date) }
    /// Whether the lunch of this day has already happened.
    public func hadLunch(on date: Date, calendar: Calendar = .current) -> Bool {
        lastLunch.map { calendar.isDate($0, inSameDayAs: date) } ?? false
    }
    /// Back at the Mac. It counts as whichever break it was long enough for, so nobody returns to another break.
    @discardableResult public mutating func comeBack(at date: Date, configuration: TimerConfiguration) -> Absence? {
        guard let absence = endAbsence(at: date) else { return nil }
        let away = absence.away(at: date)
        if away >= configuration.longBreak { round = 0; nextKind = .focus }
        else if nextKind == .shortBreak, away >= configuration.shortBreak { nextKind = .focus }
        return absence
    }
    @discardableResult private mutating func endAbsence(at date: Date) -> Absence? {
        guard let ended = absence else { return nil }
        if ended.reason == .lunch, ended.away(at: date) >= Absence.meal { lastLunch = ended.start }
        absence = nil
        return ended
    }
    /// Time away from a sleeping Mac is still rest. Focus never gains time this way.
    @discardableResult public mutating func creditRest(since start: Date, at date: Date, monotonic: TimeInterval) -> FocusSession? {
        guard phase == .paused, let run = session, run.kind != .focus else { return nil }
        let away = max(0, date.timeIntervalSince(start)), left = max(0, run.limit - run.elapsed)
        let end = start.addingTimeInterval(min(away, left))
        if end > start { session?.segments.append(TimeSpan(start: start, end: end)) }
        if away >= left {
            session?.completed = true; session?.endedAt = end
            return finish()
        }
        phase = .running; segmentStart = date; segmentMonotonic = monotonic
        return nil
    }
    public func snapshot(at date: Date, monotonic: TimeInterval) -> TimerSnapshot {
        var copy = self
        copy.closeSegment(monotonic: monotonic)
        return TimerSnapshot(session: copy.session, completedFocusCount: completedFocusCount, nextKind: nextKind,
                             round: round, rounds: rounds, absence: absence, lastLunch: lastLunch)
    }
    private mutating func closeSegment(monotonic: TimeInterval) {
        if let start = segmentStart, let reference = segmentMonotonic, let run = session {
            let duration = min(max(0, monotonic - reference), max(0, run.limit - run.elapsed))
            if duration > 0 { session?.segments.append(TimeSpan(start: start, end: start.addingTimeInterval(duration))) }
        }
        segmentStart = nil; segmentMonotonic = nil
    }
    private mutating func finish() -> FocusSession? {
        guard let finished = session else { return nil }
        if finished.kind == .focus {
            if finished.completed { completedFocusCount += 1; round += 1 }
            nextKind = !finished.completed ? .focus : rounds > 0 && round >= rounds ? .longBreak : .shortBreak
        } else {
            if finished.kind == .longBreak { round = 0 }
            nextKind = .focus
        }
        session = nil; phase = .ready; segmentStart = nil; segmentMonotonic = nil
        return finished
    }
}
