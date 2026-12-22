import SwiftUI
import WidgetKit

struct TimerEntry: TimelineEntry {
    let date: Date
    let state: TimerDisplay?
}

struct TimerProvider: TimelineProvider {
    func placeholder(in context: Context) -> TimerEntry {
        TimerEntry(date: Date(), state: TimerDisplay(title: "Focus", duration: 1500, remaining: 900,
                                                     deadline: nil, paused: false))
    }

    private func current() -> TimerEntry {
        guard let file = TimerDisplay.file, FileManager.default.fileExists(atPath: file.path) else {
            return TimerEntry(date: Date(), state: nil)
        }
        do {
            return TimerEntry(date: Date(), state: try JSONDecoder().decode(TimerDisplay.self, from: Data(contentsOf: file)))
        } catch {
            return TimerEntry(date: Date(), state: nil)
        }
    }

    func getSnapshot(in context: Context, completion: @escaping (TimerEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : current())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TimerEntry>) -> Void) {
        let entry = current()
        var entries = [entry]
        // The clock updates itself. These entries move the walker, for at most twelve hours without a limit.
        if let end = entry.state?.deadline ?? entry.state?.since?.addingTimeInterval(43200), end > entry.date {
            var next = entry.date.addingTimeInterval(300)
            while next < end {
                entries.append(TimerEntry(date: next, state: entry.state))
                next = next.addingTimeInterval(300)
            }
            entries.append(TimerEntry(date: end, state: entry.state))
        }
        completion(Timeline(entries: entries, policy: .never))
    }
}

struct TimerWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var systemScheme
    var entry: TimerEntry
    var body: some View {
        TimerWidgetFace(state: entry.state, date: entry.date, wide: family == .systemMedium, liveCountdown: true)
            .containerBackground(for: .widget) { AtempoTheme.paper }
            .environment(\.colorScheme, entry.state?.appearance?.scheme ?? systemScheme)
    }
}

@main struct AtempoWidgets: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: TimerDisplay.widgetKind, provider: TimerProvider()) { entry in
            TimerWidgetView(entry: entry)
        }
        .configurationDisplayName("Sielio Focus")
        .description("Keep your interval and the mountain in sight.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}
