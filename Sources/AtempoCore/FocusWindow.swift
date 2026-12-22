import Foundation

/// A single, non-repeating mobile focus window. Early exits trim the timer on this device.
public struct FocusWindow: Codable, Hashable, Sendable {
    public let start: Date
    public let end: Date
    public let shield: String?
    // Absent from windows saved before open sessions existed.
    private let open: Bool?
    public var isOpen: Bool { open == true }
    public var planned: TimeInterval { isOpen ? 0 : end.timeIntervalSince(start) }

    /// Zero minutes has no limit. The end is then a safety net for a forgotten session.
    public init(start: Date, minutes: Int, shield: String?) {
        self.start = start
        end = start.addingTimeInterval(minutes == 0 ? FocusSession.openLimit : TimeInterval(60 * minutes))
        self.shield = shield
        open = minutes == 0 ? true : nil
    }

    /// The system rejects monitoring shorter than 15 minutes. A short session starts its schedule in the past.
    public var monitoringStart: Date { min(start, end.addingTimeInterval(-15 * 60)) }

    public func session(through now: Date) -> FocusSession? {
        let stop = min(end, now)
        guard stop > start else { return nil }
        return FocusSession(kind: .focus, startedAt: start, plannedDuration: planned,
            segments: [TimeSpan(start: start, end: stop)], endedAt: stop, completed: isOpen || stop == end)
    }
}
