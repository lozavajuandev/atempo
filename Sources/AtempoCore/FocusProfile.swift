import Foundation

/// A value copy is attached to each session; later edits never rewrite history.
public struct FocusProfile: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var timer: TimerConfiguration

    public init(id: UUID = UUID(), name: String, timer: TimerConfiguration = TimerConfiguration()) {
        self.id = id; self.name = name; self.timer = timer
    }

    public var isValid: Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed.count <= 40 &&
            timer.focus.isFinite && (timer.focus == 0 || (60...10800).contains(timer.focus)) &&
            timer.shortBreak.isFinite && (60...3600).contains(timer.shortBreak) &&
            timer.longBreak.isFinite && (60...7200).contains(timer.longBreak) &&
            TimerConfiguration.roundRange.contains(timer.rounds)
    }
}
