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
    public init(focus: TimeInterval = 25 * 60, shortBreak: TimeInterval = 5 * 60, longBreak: TimeInterval = 15 * 60) {
        self.focus = focus == 0 ? 0 : max(1, focus); self.shortBreak = max(1, shortBreak); self.longBreak = max(1, longBreak)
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
    public var elapsed: TimeInterval { segments.reduce(0) { $0 + $1.duration } }
    /// An open session has no planned length. Ending it is finishing it.
    public var isOpen: Bool { plannedDuration == 0 }
    /// A forgotten open session stops here, so it cannot fill several days or keep apps blocked.
    public static let openLimit: TimeInterval = 12 * 3600
    public var limit: TimeInterval { isOpen ? Self.openLimit : plannedDuration }
    public init(id: UUID = UUID(), kind: SessionKind, startedAt: Date, plannedDuration: TimeInterval,
                segments: [TimeSpan] = [], endedAt: Date? = nil, completed: Bool = false, profile: FocusProfile? = nil) {
        self.id = id; self.kind = kind; self.startedAt = startedAt; self.plannedDuration = plannedDuration
        self.segments = segments; self.endedAt = endedAt; self.completed = completed
        self.profile = profile
    }
}
public struct TimerSnapshot: Codable, Sendable {
    public var session: FocusSession?
    public var completedFocusCount: Int
    public var nextKind: SessionKind
}

/// Durations use monotonic time. Wall-clock spans are metadata for report intersections.
public struct PomodoroEngine: Sendable {
    public private(set) var phase: TimerPhase = .ready
    public private(set) var session: FocusSession?
    public private(set) var completedFocusCount = 0
    public private(set) var nextKind: SessionKind = .focus
    private var segmentStart: Date?
    private var segmentMonotonic: TimeInterval?
    public init(snapshot: TimerSnapshot? = nil) {
        if let snapshot {
            session = snapshot.session; completedFocusCount = snapshot.completedFocusCount; nextKind = snapshot.nextKind
            phase = session == nil ? .ready : .paused
        }
    }
    public func elapsed(at monotonic: TimeInterval) -> TimeInterval {
        guard let session else { return 0 }
        let live = segmentMonotonic.map { max(0, monotonic - $0) } ?? 0
        return min(session.limit, session.elapsed + live)
    }
    /// What this session, or the next one, is set to last. Zero has no limit.
    public func planned(_ configuration: TimerConfiguration) -> TimeInterval {
        session?.plannedDuration ?? configuration.duration(for: nextKind)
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
        session = FocusSession(kind: kind, startedAt: date, plannedDuration: configuration.duration(for: kind), profile: profile)
        phase = .running; segmentStart = date; segmentMonotonic = monotonic
    }
    public mutating func resume(at date: Date, monotonic: TimeInterval) {
        guard phase == .paused else { return }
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
        if run.isOpen { session?.completed = true }
        return finish()
    }
    public func snapshot(at date: Date, monotonic: TimeInterval) -> TimerSnapshot {
        var copy = self
        copy.closeSegment(monotonic: monotonic)
        return TimerSnapshot(session: copy.session, completedFocusCount: completedFocusCount, nextKind: nextKind)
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
            if finished.completed { completedFocusCount += 1 }
            nextKind = finished.completed ? (completedFocusCount.isMultiple(of: 4) ? .longBreak : .shortBreak) : .focus
        } else { nextKind = .focus }
        session = nil; phase = .ready; segmentStart = nil; segmentMonotonic = nil
        return finished
    }
}
