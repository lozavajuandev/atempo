import SwiftUI
import Security

extension TimeInterval {
    /// Minutes and seconds, with hours once there are any.
    var clock: String {
        let total = Int(self), hours = total / 3600
        return hours == 0 ? String(format: "%02d:%02d", total / 60, total % 60)
            : String(format: "%d:%02d:%02d", hours, total / 60 % 60, total % 60)
    }
}

/// Shared with WidgetKit. No activity, identifiers, profile names, or history.
struct TimerDisplay: Codable, Equatable {
    static let widgetKind = "org.atempo.timer"
    let title: String
    /// Zero counts up without a limit. `remaining` then holds the time so far.
    let duration: TimeInterval
    let remaining: TimeInterval
    let deadline: Date?
    let paused: Bool
    var appearance: Appearance? = nil // Earlier snapshots follow the system.
    /// When a running session without a limit would have started, leaving out its pauses.
    var since: Date? = nil

    static var file: URL? {
        guard let task = SecTaskCreateFromSelf(nil),
              let groups = SecTaskCopyValueForEntitlement(task, "com.apple.security.application-groups" as CFString, nil) as? [String],
              let group = groups.first(where: { $0.hasSuffix(".org.atempo.shared") }) else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appendingPathComponent("timer.json")
    }

    func seconds(at date: Date) -> TimeInterval {
        if duration == 0 { return max(0, since.map { date.timeIntervalSince($0) } ?? remaining) }
        return max(0, min(duration, deadline?.timeIntervalSince(date) ?? remaining))
    }

    func progress(at date: Date) -> Double {
        AscentTrail.climbed(duration == 0 ? seconds(at: date) : duration - seconds(at: date), planned: duration)
    }

    func matches(_ other: Self) -> Bool {
        guard title == other.title, duration == other.duration, paused == other.paused,
              appearance == other.appearance else { return false }
        if let running = deadline ?? since, let next = other.deadline ?? other.since { return abs(running.timeIntervalSince(next)) < 1 }
        return deadline == other.deadline && since == other.since && remaining == other.remaining
    }
}

struct TimerWidgetFace: View {
    let state: TimerDisplay?
    let date: Date
    let wide: Bool
    var liveCountdown = false

    var body: some View {
        let seconds = state?.seconds(at: date) ?? 0
        let progress = state?.progress(at: date) ?? 0
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(state?.title ?? "Sielio Focus").font(.system(size: 17, design: .serif))
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 2)
                if state?.paused == true { Image(systemName: "pause.fill").font(.caption2) }
            }
            if let state {
                Group {
                    if liveCountdown, let end = state.deadline, end > date {
                        Text(timerInterval: date...end, countsDown: true)
                    } else if liveCountdown, let since = state.since {
                        Text(timerInterval: since...since.addingTimeInterval(86400), countsDown: false)
                    } else {
                        Text((state.duration == 0 ? seconds : ceil(seconds)).clock)
                    }
                }
                .font(.system(size: wide ? 36 : 29, weight: .light)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.65)
            } else {
                Text("Open timer").font(.caption)
            }
            if !wide { Spacer(minLength: 0) }
        }
        .foregroundStyle(AtempoTheme.ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(15)
        .background(alignment: .bottomTrailing) {
            GeometryReader { proxy in
                let width = proxy.size.width * (wide ? 0.58 : 0.95)
                let height = min(proxy.size.height * (wide ? 0.82 : 0.51), width * 0.57)
                let x = AscentTrail.start + (AscentTrail.summit - AscentTrail.start) * progress
                ZStack {
                    MountainBackdrop()
                    Hiker(elapsed: 0, walking: false, x: x, terrainSize: CGSize(width: width, height: height))
                        .frame(width: height * 0.19, height: height * 0.228)
                        .position(x: width * x, y: height * (AscentTrail.altitudeY(x) - 0.095))
                }
                .frame(width: width, height: height)
                .position(x: proxy.size.width - width / 2, y: proxy.size.height - height / 2 - 6)
                .accessibilityHidden(true)
            }
        }
    }
}
