import Foundation

public struct UsageRow: Identifiable, Sendable {
    public var id: String
    public var name: String
    public var seconds: TimeInterval
}
public struct MetricsReport: Sendable {
    public var screenSeconds: TimeInterval
    public var focusSeconds: TimeInterval
    public var completedPomodoros: Int
    public var apps: [UsageRow]
    public var sites: [UsageRow]
    public var categories: [UsageRow]
}

public enum MetricsAggregator {
    public static func report(activity: [ActivityInterval], sessions: [FocusSession], rules: [TrackingRule],
                              range: DateInterval) -> MetricsReport {
        let intervals = activity.filter { !RuleResolver.isExcluded($0.identity, rules: rules) }.compactMap { interval -> ActivityInterval? in
            guard let span = interval.span.clipped(to: range) else { return nil }
            return ActivityInterval(id: interval.id, identity: interval.identity, span: span)
        }
        var apps: [String: UsageRow] = [:], sites: [String: UsageRow] = [:], categories: [String: UsageRow] = [:]
        for interval in intervals {
            add(&apps, id: interval.identity.bundleID, name: interval.identity.appName, seconds: interval.span.duration)
            if let domain = interval.identity.domain { add(&sites, id: domain, name: domain, seconds: interval.span.duration) }
            let category = RuleResolver.category(for: interval.identity, rules: rules).rawValue
            add(&categories, id: category, name: category, seconds: interval.span.duration)
        }
        let active = union(intervals.map(\.span))
        let focus = union(sessions.filter { $0.kind == .focus }.flatMap(\.segments).compactMap { $0.clipped(to: range) })
        let focusSeconds = active.reduce(0.0) { total, span in
            total + focus.reduce(0.0) { subtotal, segment in
                subtotal + max(0, min(span.end, segment.end).timeIntervalSince(max(span.start, segment.start)))
            }
        }
        return MetricsReport(screenSeconds: active.reduce(0) { $0 + $1.duration }, focusSeconds: focusSeconds,
            completedPomodoros: sessions.filter { $0.kind == .focus && $0.completed &&
                ($0.endedAt.map { $0 >= range.start && $0 < range.end } ?? false) }.count,
            apps: sorted(apps), sites: sorted(sites), categories: sorted(categories))
    }
    public static func day(containing date: Date, calendar: Calendar = .current) -> DateInterval {
        calendar.dateInterval(of: .day, for: date)!
    }
    public static func week(containing date: Date, calendar: Calendar = .current) -> DateInterval {
        calendar.dateInterval(of: .weekOfYear, for: date)!
    }
    public static func union(_ spans: [TimeSpan]) -> [TimeSpan] {
        var result: [TimeSpan] = []
        for span in spans.filter({ $0.duration > 0 }).sorted(by: { $0.start < $1.start }) {
            if let last = result.last, span.start <= last.end { result[result.count - 1].end = max(last.end, span.end) }
            else { result.append(span) }
        }
        return result
    }
    private static func add(_ map: inout [String: UsageRow], id: String, name: String, seconds: TimeInterval) {
        map[id] = UsageRow(id: id, name: name, seconds: (map[id]?.seconds ?? 0) + seconds)
    }
    private static func sorted(_ map: [String: UsageRow]) -> [UsageRow] {
        map.values.sorted { $0.seconds == $1.seconds ? $0.name < $1.name : $0.seconds > $1.seconds }
    }
}

public enum CSVExporter {
    public static func activity(_ intervals: [ActivityInterval], rules: [TrackingRule]) -> String {
        let formatter = ISO8601DateFormatter()
        let header = "start,end,app,bundle_id,domain,category,seconds"
        let rows = intervals.filter { !RuleResolver.isExcluded($0.identity, rules: rules) }.sorted { $0.span.start < $1.span.start }.map { item in
            [formatter.string(from: item.span.start), formatter.string(from: item.span.end), item.identity.appName,
             item.identity.bundleID, item.identity.domain ?? "", RuleResolver.category(for: item.identity, rules: rules).rawValue,
             String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), item.span.duration)].map(escape).joined(separator: ",")
        }
        return ([header] + rows).joined(separator: "\r\n") + "\r\n"
    }
    public static func sessions(_ sessions: [FocusSession]) -> String {
        let formatter = ISO8601DateFormatter()
        let rows = sessions.sorted { $0.startedAt < $1.startedAt }.map { session in
            [session.id.uuidString, session.kind.rawValue, formatter.string(from: session.startedAt),
             session.endedAt.map(formatter.string) ?? "", String(session.plannedDuration), String(session.elapsed), String(session.completed),
             session.profile?.id.uuidString ?? "", session.profile?.name ?? ""]
                .map(escape).joined(separator: ",")
        }
        return (["id,kind,start,end,planned_seconds,elapsed_seconds,completed,profile_id,profile_name"] + rows).joined(separator: "\r\n") + "\r\n"
    }
    public static func escape(_ value: String) -> String {
        // Neutralize spreadsheet formulas while retaining correct CSV quoting.
        let safe = ["=", "+", "-", "@", "\t", "\r"].contains(value.first.map(String.init) ?? "") ? "'" + value : value
        return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
