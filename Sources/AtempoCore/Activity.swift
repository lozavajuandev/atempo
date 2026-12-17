import Foundation

public struct TimeSpan: Codable, Equatable, Sendable {
    public var start: Date
    public var end: Date
    public init(start: Date, end: Date) { self.start = start; self.end = max(start, end) }
    public var duration: TimeInterval { max(0, end.timeIntervalSince(start)) }
    public func clipped(to range: DateInterval) -> TimeSpan? {
        let a = max(start, range.start), b = min(end, range.end)
        return b > a ? TimeSpan(start: a, end: b) : nil
    }
}

public struct ActivityIdentity: Codable, Equatable, Sendable {
    public var bundleID: String
    public var appName: String
    public var domain: String?
    public init(bundleID: String, appName: String, domain: String? = nil) {
        self.bundleID = bundleID; self.appName = appName; self.domain = domain
    }
    public static func hostname(from rawURL: String) -> String? {
        guard let url = URL(string: rawURL), ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              let host = url.host?.lowercased(), !host.isEmpty else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

public struct ActivityInterval: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var identity: ActivityIdentity
    public var span: TimeSpan
    public init(id: UUID = UUID(), identity: ActivityIdentity, span: TimeSpan) {
        self.id = id; self.identity = identity; self.span = span
    }
    public static func coalesced(_ intervals: [ActivityInterval]) -> [ActivityInterval] {
        var result: [ActivityInterval] = []
        for interval in intervals.sorted(by: { $0.span.start < $1.span.start }) {
            if let last = result.last, last.identity == interval.identity, last.span.end == interval.span.start {
                result[result.count - 1].span.end = interval.span.end
            } else { result.append(interval) }
        }
        return result
    }
}

public enum ActivityCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case work = "Work", communication = "Communication", learning = "Learning"
    case entertainment = "Entertainment", other = "Other", uncategorized = "Uncategorized"
    public var id: String { rawValue }
}

public struct TrackingRule: Codable, Identifiable, Equatable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable { case app, domain }
    public var id: UUID
    public var kind: Kind
    public var value: String
    public var category: ActivityCategory
    public var excluded: Bool
    public init(id: UUID = UUID(), kind: Kind, value: String, category: ActivityCategory, excluded: Bool = false) {
        self.id = id; self.kind = kind; self.value = value.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        self.category = category; self.excluded = excluded
    }
}

public enum RuleResolver {
    public static func category(for identity: ActivityIdentity, rules: [TrackingRule]) -> ActivityCategory {
        if let domain = identity.domain, let rule = rules.last(where: { $0.kind == .domain && $0.value == domain }) {
            return rule.category
        }
        return rules.last(where: { $0.kind == .app && $0.value == identity.bundleID.lowercased() })?.category ?? .uncategorized
    }
    public static func isExcluded(_ identity: ActivityIdentity, rules: [TrackingRule]) -> Bool {
        rules.contains { $0.excluded && (($0.kind == .app && $0.value == identity.bundleID.lowercased()) ||
            ($0.kind == .domain && $0.value == identity.domain)) }
    }
}

/// Keeps one foreground stream. Uncommitted tail remains editable for idle trimming.
public struct ActivityMonitor: Sendable {
    public private(set) var intervals: [ActivityInterval] = []
    private var identity: ActivityIdentity?
    private var lastDate: Date?
    private var lastMonotonic: TimeInterval?
    public init() {}

    public mutating func sample(identity next: ActivityIdentity?, at date: Date, monotonic: TimeInterval,
                                idleSeconds: TimeInterval, idleThreshold: TimeInterval, available: Bool) {
        if let last = lastDate, let lastMono = lastMonotonic, let previous = identity, available {
            let delta = max(0, monotonic - lastMono)
            // A delayed sampler must not invent minutes of activity. Clock jumps create a gap.
            if delta <= 10, abs(date.timeIntervalSince(last) - delta) < 1, date > last {
                append(previous, start: last, end: date)
            }
        }
        if idleSeconds >= idleThreshold {
            trim(after: date.addingTimeInterval(-max(0, idleSeconds)))
            identity = nil
        } else {
            identity = available ? next : nil
        }
        lastDate = date; lastMonotonic = monotonic
    }

    public mutating func stop(at date: Date, monotonic: TimeInterval) {
        sample(identity: nil, at: date, monotonic: monotonic, idleSeconds: 0, idleThreshold: .infinity, available: true)
        identity = nil; lastDate = nil; lastMonotonic = nil
    }

    public mutating func reset() { self = ActivityMonitor() }

    /// Only finalize time older than the idle threshold. Checkpoints may also persist the provisional tail.
    public mutating func drain(before cutoff: Date) -> [ActivityInterval] {
        var ready: [ActivityInterval] = [], tail: [ActivityInterval] = []
        for interval in intervals {
            if interval.span.end <= cutoff { ready.append(interval) }
            else if interval.span.start < cutoff {
                ready.append(ActivityInterval(id: interval.id, identity: interval.identity,
                    span: TimeSpan(start: interval.span.start, end: cutoff)))
                tail.append(ActivityInterval(identity: interval.identity, span: TimeSpan(start: cutoff, end: interval.span.end)))
            } else { tail.append(interval) }
        }
        intervals = tail
        return ready
    }

    private mutating func append(_ identity: ActivityIdentity, start: Date, end: Date) {
        if let last = intervals.last, last.identity == identity, last.span.end == start {
            intervals[intervals.count - 1].span.end = end
        } else { intervals.append(ActivityInterval(identity: identity, span: TimeSpan(start: start, end: end))) }
    }
    private mutating func trim(after cutoff: Date) {
        intervals = intervals.compactMap { interval in
            guard interval.span.start < cutoff else { return nil }
            var result = interval; result.span.end = min(result.span.end, cutoff)
            return result.span.duration > 0 ? result : nil
        }
    }
}
