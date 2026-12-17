import Foundation

/// A replaceable snapshot. App identities, websites, profile names and individual events
/// never enter the wire format. Focus here means running timer time, including time away.
public struct DeviceMetrics: Codable, Equatable, Sendable {
    public let active: [TimeSpan]
    public let focus: [TimeSpan]

    public init(activity: [ActivityInterval], sessions: [FocusSession], rules: [TrackingRule], range: DateInterval) {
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
    }

    public var activeSeconds: TimeInterval { active.reduce(0) { $0 + $1.duration } }
    public var focusSeconds: TimeInterval { focus.reduce(0) { $0 + $1.duration } }
}
