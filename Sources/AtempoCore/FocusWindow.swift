import Foundation

/// A single, non-repeating mobile focus window. Early exits trim the timer on this device.
public struct FocusWindow: Codable, Hashable, Sendable {
    public let start: Date
    public let end: Date
    public let shield: String?

    public init(start: Date, minutes: Int, shield: String?) {
        self.start = start
        end = start.addingTimeInterval(TimeInterval(60 * minutes))
        self.shield = shield
    }

    public func session(through now: Date) -> FocusSession? {
        let stop = min(end, now)
        guard stop > start else { return nil }
        return FocusSession(kind: .focus, startedAt: start, plannedDuration: end.timeIntervalSince(start),
            segments: [TimeSpan(start: start, end: stop)], endedAt: stop, completed: stop == end)
    }
}
