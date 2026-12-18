import Foundation

/// Draft only. Neither changing steps nor selecting a rhythm writes user preferences.
public struct FocusRhythm: Equatable, Sendable {
    public enum Pace: Int, CaseIterable, Sendable {
        case gentle = 20, balanced = 25, deep = 45
        public var rest: Int { self == .deep ? 10 : 5 }
    }

    public static let sessions = [20, 25, 45, 60]
    public static let dailyChoices = [0, 30, 60, 90, 120]
    public var minutes: Int
    public var rest: Int
    public var daily: Int
    public var guided: Bool
    public var activity: Bool

    public init(minutes: Int = 25, rest: Int = 5, daily: Int = 0, guided: Bool = true, activity: Bool = false) {
        self.minutes = minutes
        self.rest = rest
        self.daily = daily
        self.guided = guided
        self.activity = activity
    }

    public mutating func choose(_ pace: Pace) {
        minutes = pace.rawValue
        rest = pace.rest
    }
}

/// Running focus time on this device, independent of foreground tracking or Screen Time.
public struct DailyFocus: Equatable, Sendable {
    public let minutes: Int
    public let reference: Int
    public var reached: Bool { minutes >= reference }

    public init?(sessions: [FocusSession], reference: Int, now: Date, calendar: Calendar = .current) {
        guard reference > 0 else { return nil }
        let range = DateInterval(start: calendar.startOfDay(for: now), end: now)
        let metrics = DeviceMetrics(activity: [], sessions: sessions, rules: [], range: range)
        minutes = Int(metrics.focusSeconds / 60)
        self.reference = reference
    }
}
