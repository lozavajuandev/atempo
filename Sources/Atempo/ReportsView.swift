import SwiftUI
import Charts
import AtempoCore

struct ReportsView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(spacing: 8) {
                    DatePicker("Report date", selection: $model.reportDate, in: ...model.now, displayedComponents: .date)
                        .labelsHidden().frame(width: 132)
                    Picker("Report interval", selection: $model.reportPeriod) {
                        ForEach(ReportPeriod.allCases) { Text($0.rawValue).tag($0) }
                    }.labelsHidden().pickerStyle(.segmented).frame(width: 180)
                    Button("Today") { model.reportDate = model.now }.help("Jump to the current period")
                    Spacer(minLength: 0)
                    Button("Export CSV") { model.exportHistory() }.disabled(model.storageFailed)
                }
                if model.storageFailed {
                    Label("History is unavailable. Retry storage to refresh reports.", systemImage: "exclamationmark.triangle")
                    Button("Retry storage") { model.retryStorage() }
                }
                if let analytics = model.analytics { report(analytics) }
                SharedTotals(session: model.devices)
            }.padding(32)
        }
    }

    @ViewBuilder private func report(_ analytics: AnalyticsReport) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(analytics.window.current.start.formatted(date: .abbreviated, time: .omitted)) – \(analytics.window.current.end.formatted(date: .abbreviated, time: .shortened))")
                .font(.subheadline)
            Text("Previous: \(analytics.window.previous.start.formatted(date: .abbreviated, time: .shortened)) – \(analytics.window.previous.end.formatted(date: .abbreviated, time: .shortened)) · \(analytics.window.isPartial ? "equal elapsed time" : "full periods")")
                .font(.caption).foregroundStyle(AtempoTheme.muted)
            if analytics.window.comparisonCurrent.end < analytics.window.current.end {
                Text("Comparison capped at \(analytics.window.comparisonCurrent.end.formatted(date: .abbreviated, time: .shortened)); the prior period is shorter.")
                    .font(.caption).foregroundStyle(AtempoTheme.muted)
            }
        }
        MetricSummary(report: analytics.current, comparisonCurrent: analytics.comparisonCurrent, previous: analytics.previous)
        Text("\(analytics.focusShare.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "No") active focus share of measured screen time")
            .font(.caption).foregroundStyle(AtempoTheme.muted)
        if analytics.current.screenSeconds == 0 {
            ContentUnavailableView("No activity recorded", systemImage: "chart.bar", description:
                Text("Choose another date or enable tracking. Timer-only sessions appear below."))
        } else {
            Text(model.reportPeriod == .day ? "Activity by hour" : "Activity by day").font(AtempoTheme.heading(24))
            if model.reportPeriod == .day {
                Chart(analytics.hours) { hour in
                    BarMark(x: .value("Hour", Int(hour.id) ?? 0), y: .value("Minutes", hour.seconds / 60))
                        .foregroundStyle(AtempoTheme.cyan)
                        .accessibilityLabel(hour.name).accessibilityValue(hour.seconds.durationLabel)
                }.chartXScale(domain: 0...23).chartYAxisLabel("Minutes").frame(height: 200)
            } else {
                CategoryActivityChart(days: analytics.days)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), alignment: .leading)], alignment: .leading, spacing: 10) {
                    ForEach(analytics.current.categories) { category in
                        HStack(spacing: 6) {
                            Circle().fill(AtempoTheme.categoryColor(category.name)).frame(width: 8, height: 8)
                            Text(category.name)
                        }.font(.caption)
                    }
                    Label("Active focus", systemImage: "line.diagonal").font(.caption).foregroundStyle(AtempoTheme.focus)
                }
            }
            HStack(alignment: .top, spacing: 28) {
                UsageList(title: "Apps", rows: analytics.current.apps, kind: .apps)
                UsageList(title: "Websites", rows: analytics.current.sites, kind: .websites)
            }
            UsageList(title: "Categories", rows: analytics.current.categories, kind: .categories)
            DisclosureGroup("Daily totals & hourly distribution") { totals(analytics) }
        }
        WorkReport()
        Divider()
        Text("Focus by profile").font(AtempoTheme.heading(24))
        if analytics.profiles.isEmpty { Text("Start a focus session to see results here.").foregroundStyle(AtempoTheme.muted) }
        ForEach(analytics.profiles) { profile in
            HStack(alignment: .top, spacing: 12) {
                Circle().fill(AtempoTheme.dataColor(profile.id)).frame(width: 10, height: 10).padding(.top, 4).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    Text(profile.name).font(.body.weight(.semibold))
                    HStack(spacing: 20) {
                        Text("\(profile.timerSeconds.durationLabel) timer")
                        Text("\(profile.activeFocusSeconds.durationLabel) active focus")
                        Text("\(profile.completedPomodoros) completed")
                    }.font(.subheadline).foregroundStyle(AtempoTheme.muted).monospacedDigit()
                }
            }.padding(.vertical, 4)
        }
        Text("Timer time excludes pauses. Active focus also excludes idle and untracked time.")
            .font(.caption).foregroundStyle(AtempoTheme.muted)
        DisclosureGroup("Session history") { history(analytics.window.current) }
        DisclosureGroup("How time is measured") {
            Text("Screen time counts foreground activity once; websites are part of browser time. Active focus is the overlap with running focus sessions. No recorded time can mean tracking was off. Categories use your current rules. Profiles retain their saved names, and older sessions appear as No profile.")
                .font(.caption).foregroundStyle(AtempoTheme.muted).padding(.top, 8)
        }
    }

    private func totals(_ analytics: AnalyticsReport) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(analytics.days) { day in
                HStack { Text(day.date, format: .dateTime.weekday().month().day()); Spacer()
                    Text("\(day.screenSeconds.durationLabel) screen · \(day.focusSeconds.durationLabel) focus").monospacedDigit() }
            }
            Divider()
            ForEach(analytics.hours) { hour in
                HStack { Text(hour.name); Spacer(); Text(hour.seconds.durationLabel).monospacedDigit() }
            }
        }.font(.subheadline).padding(.top, 12)
    }
    @ViewBuilder private func history(_ range: DateInterval) -> some View {
        let sessions = model.liveSessions.filter { $0.startedAt < range.end && ($0.endedAt ?? model.now) >= range.start }
            .sorted { $0.startedAt > $1.startedAt }
        if sessions.isEmpty { Text("No sessions in this period.").foregroundStyle(AtempoTheme.muted) }
        ForEach(sessions.prefix(50)) { session in
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(session.startedAt, format: .dateTime.month().day().hour().minute())
                    Text("\(session.profile?.name ?? "No profile") · \(session.kind.title)").font(.caption).foregroundStyle(AtempoTheme.muted)
                }
                Spacer()
                Text(session.elapsed.durationLabel).monospacedDigit()
                Text(session.completed ? "Completed" : session.endedAt == nil ? "In progress" : "Ended early")
                    .font(.caption).foregroundStyle(AtempoTheme.muted)
            }.padding(.vertical, 6)
        }
        if sessions.count > 50 { Text("Latest 50 sessions. Export CSV for full history.").font(.caption).foregroundStyle(AtempoTheme.muted) }
    }
}

private struct CategoryActivityChart: View {
    var days: [AnalyticsPoint]
    var body: some View {
        Chart {
            ForEach(days) { day in
                ForEach(day.categories) { category in
                    BarMark(x: .value("Day", day.date, unit: .day), y: .value("Hours", category.seconds / 3600))
                        .foregroundStyle(AtempoTheme.categoryColor(category.name))
                        .accessibilityLabel("\(day.date.formatted(date: .abbreviated, time: .omitted)), \(category.name)")
                        .accessibilityValue(category.seconds.durationLabel)
                }
                RuleMark(x: .value("Day", day.date, unit: .day), yStart: .value("Zero", 0), yEnd: .value("Focus hours", day.focusSeconds / 3600))
                    .lineStyle(StrokeStyle(lineWidth: 3, dash: [4, 2])).foregroundStyle(AtempoTheme.focus)
            }
        }.chartYAxisLabel("Hours").frame(height: 210)
    }
}
