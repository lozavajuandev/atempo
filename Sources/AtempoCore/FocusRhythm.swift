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
    public static let sessions = [20, 25, 45, 60]
    public static let dailyChoices = [0, 30, 60, 90, 120]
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
