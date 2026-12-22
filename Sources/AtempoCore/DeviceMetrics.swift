import Foundation

/// A replaceable snapshot. App identities, websites, profile names and individual events
/// never enter the wire format. Focus here means running timer time, including time away.
public struct DeviceMetrics: Codable, Equatable, Sendable {
    public let active: [TimeSpan]
    public let focus: [TimeSpan]
    public let goal: DailyGoal?
    /// "mac" or "iphone". Free text, so a client that does not know a newer platform can still read the rest.
    public let platform: String?

    public init(activity: [ActivityInterval], sessions: [FocusSession], rules: [TrackingRule], range: DateInterval,
                goal: DailyGoal? = nil, platform: String? = nil) {
        self.goal = goal
        self.platform = platform
        active = MetricsAggregator.union(activity.compactMap {
            RuleResolver.isExcluded($0.identity, rules: rules) ? nil : $0.span.clipped(to: range)
        })
        focus = MetricsAggregator.union(sessions.filter { $0.kind == .focus }
            .flatMap(\.segments).compactMap { $0.clipped(to: range) })
    }

    public static func combined(_ devices: [DeviceMetrics], in range: DateInterval) -> DeviceMetrics {
        func merged(_ spans: [TimeSpan]) -> [TimeSpan] {
            MetricsAggregator.union(spans.compactMap { $0.clipped(to: range) })
        }
        return DeviceMetrics(active: merged(devices.flatMap(\.active)), focus: merged(devices.flatMap(\.focus)))
    }

    private init(active: [TimeSpan], focus: [TimeSpan]) {
        self.active = active
        self.focus = focus
        goal = nil
        platform = nil
    }

    public var activeSeconds: TimeInterval { active.reduce(0) { $0 + $1.duration } }
    public var focusSeconds: TimeInterval { focus.reduce(0) { $0 + $1.duration } }
}
