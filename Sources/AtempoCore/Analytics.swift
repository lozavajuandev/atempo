import Foundation

public enum ReportPeriod: String, CaseIterable, Identifiable, Sendable {
    case day = "Day", week = "Week", month = "Month"
    public var id: String { rawValue }
    var component: Calendar.Component {
        switch self { case .day: return .day; case .week: return .weekOfYear; case .month: return .month }
    }
}

public struct ReportWindow: Sendable {
    public var period: DateInterval
    public var current: DateInterval
    public var previous: DateInterval
    public var comparisonCurrent: DateInterval
    public var isPartial: Bool

    /// Calendar defines boundaries; unfinished periods compare equal elapsed durations.
    public init(period: ReportPeriod, containing date: Date, now: Date, calendar: Calendar = .current) {
        let full = calendar.dateInterval(of: period.component, for: date)!
        let prior = calendar.dateInterval(of: period.component, for: full.start.addingTimeInterval(-1))!
        let end = min(full.end, max(full.start, now))
        self.period = full
        current = DateInterval(start: full.start, end: end)
        isPartial = end < full.end
        if isPartial {
            let duration = min(current.duration, prior.duration)
            previous = DateInterval(start: prior.start, duration: duration)
            comparisonCurrent = DateInterval(start: full.start, duration: duration)
        } else { previous = prior; comparisonCurrent = current }
    }
}

public struct AnalyticsPoint: Identifiable, Sendable {
    public var date: Date
    public var screenSeconds: TimeInterval
    public var focusSeconds: TimeInterval
    public var categories: [UsageRow]
    public var id: Date { date }
}

public struct ProfileMetric: Identifiable, Sendable {
    public var id: String
    public var name: String
    public var timerSeconds: TimeInterval
    public var activeFocusSeconds: TimeInterval
    public var completedPomodoros: Int
}

public struct AnalyticsReport: Sendable {
    public var window: ReportWindow
    public var current: MetricsReport
    public var previous: MetricsReport
    public var comparisonCurrent: MetricsReport
    public var days: [AnalyticsPoint]
    public var hours: [UsageRow]
    public var profiles: [ProfileMetric]
    public var focusShare: Double? { current.screenSeconds > 0 ? current.focusSeconds / current.screenSeconds : nil }
}

public enum AnalyticsAggregator {
    public static func report(activity: [ActivityInterval], sessions: [FocusSession], rules: [TrackingRule],
                              window: ReportWindow, calendar: Calendar = .current) -> AnalyticsReport {
        func metrics(_ range: DateInterval, _ subset: [FocusSession]? = nil) -> MetricsReport {
            MetricsAggregator.report(activity: activity, sessions: subset ?? sessions, rules: rules, range: range)
        }
        var days: [AnalyticsPoint] = []
        var date = window.current.start
        while date < window.current.end {
            let end = min(calendar.dateInterval(of: .day, for: date)!.end, window.current.end)
            let value = metrics(DateInterval(start: date, end: end))
            days.append(AnalyticsPoint(date: date, screenSeconds: value.screenSeconds, focusSeconds: value.focusSeconds, categories: value.categories))
            date = end
        }
        // Advance real calendar hours: missing/repeated DST hours remain correctly accounted for.
        var hours = Array(repeating: 0.0, count: 24)
        let active = MetricsAggregator.union(activity.filter { !RuleResolver.isExcluded($0.identity, rules: rules) }
            .compactMap { $0.span.clipped(to: window.current) })
        for span in active {
            date = span.start
            while date < span.end {
                let end = min(calendar.dateInterval(of: .hour, for: date)!.end, span.end)
                hours[calendar.component(.hour, from: date)] += end.timeIntervalSince(date)
                date = end
            }
        }
        let focusSessions = sessions.filter { $0.kind == .focus && $0.startedAt < window.current.end &&
            ($0.endedAt ?? window.current.end) >= window.current.start }
        // Separate historical names for renamed profiles; deleted profiles remain attributable.
        let grouped = Dictionary(grouping: focusSessions) { session in
            session.profile.map { $0.id.uuidString + ":" + $0.name } ?? "unassigned"
        }
        let profiles: [ProfileMetric] = grouped.map { (entry: (key: String, value: [FocusSession])) -> ProfileMetric in
            let key = entry.key, values = entry.value
            let value = metrics(window.current, values)
            let segments: [TimeSpan] = values.flatMap { $0.segments }
            let clipped: [TimeSpan] = segments.compactMap { $0.clipped(to: window.current) }
            let spans = MetricsAggregator.union(clipped)
            return ProfileMetric(id: key, name: values.first?.profile?.name ?? "No profile",
                timerSeconds: spans.reduce(0) { $0 + $1.duration }, activeFocusSeconds: value.focusSeconds,
                completedPomodoros: value.completedPomodoros)
        }.sorted { $0.timerSeconds == $1.timerSeconds ? $0.id < $1.id : $0.timerSeconds > $1.timerSeconds }
        return AnalyticsReport(window: window, current: metrics(window.current), previous: metrics(window.previous),
            comparisonCurrent: metrics(window.comparisonCurrent), days: days,
            hours: hours.enumerated().map { UsageRow(id: String($0.offset), name: String(format: "%02d:00", $0.offset), seconds: $0.element) },
            profiles: profiles)
    }
}
