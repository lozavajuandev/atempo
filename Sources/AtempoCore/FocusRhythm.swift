import Foundation

/// Something a person wants help with. Each one maps to a real setting and to the steps the guide shows.
public enum FocusAid: String, CaseIterable, Sendable {
    /// Name one task before starting.
    case task
    /// Pause chosen apps during focus.
    case apps
    /// Open every session with a guided breath.
    case calm
    /// Adjust how long sessions last.
    case timer
    /// See where time goes. Offered on Mac, where Atempo records the app in front.
    case usage
}

/// Draft only. Neither changing steps nor picking an aid writes user preferences.
public struct FocusRhythm: Equatable, Sendable {
    /// One tap each. Any other length in `range` is a choice too, and zero has no limit.
    public static let sessions = [25, 30, 45]
    public static let range = 5...180
    public static let step = 5
    /// The next length up or down, landing on multiples of five even from an older setting.
    public static func adjusted(_ minutes: Int, by direction: Int) -> Int {
        let next = direction > 0 ? (minutes / step + 1) * step : (minutes - 1) / step * step
        return min(range.upperBound, max(range.lowerBound, next))
    }
    public var minutes: Int
    public var rest: Int
    public var daily: Int
    public var aids: Set<FocusAid>
    /// Apps picked in the guide on Mac. iPhone uses the system picker after saving.
    public var blocked: [BlockedApp]

    public init(minutes: Int = 25, rest: Int = 5, daily: Int = 0, aids: Set<FocusAid> = [], blocked: [BlockedApp] = []) {
        self.minutes = minutes
        self.rest = rest
        self.daily = daily
        self.aids = aids
        self.blocked = blocked
    }
}

/// A slow breath, separate from the focus timer. Nothing about it is recorded.
public struct BreathGuide: Equatable, Sendable {
    public enum Phase: Equatable, Sendable { case settle, inhale, exhale, done }

    /// Two unhurried breaths to open the guide.
    public static let welcome = BreathGuide(settle: 3.5, inhale: 4, exhale: 6, breaths: 2)
    /// One breath in place of a paused app. The landscape settles before the first words.
    public static let pause = BreathGuide(settle: 1.8, inhale: 4, exhale: 5, breaths: 1)
    /// One breath before a session.
    public static let session = BreathGuide(settle: 0, inhale: 4, exhale: 4, breaths: 1)

    public let settle: TimeInterval
    public let inhale: TimeInterval
    public let exhale: TimeInterval
    public let breaths: Int
    public var duration: TimeInterval { settle + (inhale + exhale) * Double(breaths) }

    public func phase(at elapsed: TimeInterval) -> Phase {
        if elapsed < settle { return .settle }
        if elapsed >= duration { return .done }
        return position(elapsed) < inhale ? .inhale : .exhale
    }

    /// 0 with empty lungs and 1 with full lungs. It slows down before each change of direction.
    public func fullness(at elapsed: TimeInterval) -> Double {
        let part: Double
        switch phase(at: elapsed) {
        case .settle, .done: return 0
        case .inhale: part = position(elapsed) / inhale
        case .exhale: part = 1 - (position(elapsed) - inhale) / exhale
        }
        return (1 - cos(.pi * part)) / 2
    }

    private func position(_ elapsed: TimeInterval) -> TimeInterval {
        (elapsed - settle).truncatingRemainder(dividingBy: inhale + exhale)
    }
}

/// How much focus someone sets aside for a day. Zero has no limit: the day is counted without a target.
/// The date lets devices on the same account agree on the latest choice.
public struct DailyGoal: Codable, Equatable, Sendable {
    public static let range = 30...720
    public static let step = 30
    public static let choices = [60, 120, 240, 360, 480, 0]
    public let minutes: Int
    public let changed: Date

    /// A goal saved before dates existed still wins over a device where nobody chose one.
    public init(minutes: Int = 0, changed: Date? = nil) {
        self.minutes = minutes
        self.changed = changed ?? Date(timeIntervalSince1970: minutes == 0 ? 0 : 1)
    }

    public static func isValid(_ minutes: Int) -> Bool { minutes == 0 || range.contains(minutes) }

    /// Whole seconds survive the trip between devices. A new choice always follows the one it replaces,
    /// even if another device's clock runs ahead.
    public func changing(to minutes: Int, at date: Date) -> DailyGoal {
        guard minutes != self.minutes, Self.isValid(minutes) else { return self }
        let now = date.timeIntervalSince1970.rounded(.down)
        return DailyGoal(minutes: minutes, changed: Date(timeIntervalSince1970: max(now, changed.timeIntervalSince1970 + 1)))
    }

    public static func latest(_ goals: [DailyGoal]) -> DailyGoal? {
        goals.filter { isValid($0.minutes) }.max { $0.changed < $1.changed }
    }
}

/// Focus timer time since midnight, independent of foreground tracking or Screen Time.
/// Time that overlaps on two devices counts once.
public struct DailyFocus: Equatable, Sendable {
    public let minutes: Int
    /// What other devices add to the time on this one.
    public let elsewhere: Int
    /// Zero when the day has no limit.
    public let reference: Int
    public var here: Int { minutes - elsewhere }
    public var reached: Bool { reference > 0 && minutes >= reference }

    public init(sessions: [FocusSession], others: [DeviceMetrics] = [], reference: Int, now: Date, calendar: Calendar = .current) {
        let range = DateInterval(start: calendar.startOfDay(for: now), end: now)
        let local = DeviceMetrics(activity: [], sessions: sessions, rules: [], range: range)
        let total = others.isEmpty ? local : DeviceMetrics.combined([local] + others, in: range)
        minutes = Int(total.focusSeconds / 60)
        elsewhere = minutes - Int(local.focusSeconds / 60)
        self.reference = reference
    }
}
