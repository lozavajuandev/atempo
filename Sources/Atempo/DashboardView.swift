import SwiftUI
import AtempoCore

enum Destination: String, CaseIterable, Identifiable {
    case today = "Today", reports = "Reports", settings = "Settings"
    var id: String { rawValue }
    var icon: String { switch self { case .today: return "sun.max"; case .reports: return "chart.bar.xaxis"; case .settings: return "gearshape" } }
}

struct DashboardView: View {
    @FocusState private var focusedDestination: Destination?
    @EnvironmentObject private var model: AppModel
    var body: some View {
        NavigationSplitView {
            VStack(spacing: 4) {
                ForEach(Destination.allCases) { item in
                    let selected = (model.destination ?? .today) == item
                    Button { model.destination = item } label: {
                        Label(item.rawValue, systemImage: item.icon)
                            .font(.system(size: 13, weight: selected ? .medium : .regular))
                            .foregroundStyle(selected ? AtempoTheme.ink : AtempoTheme.muted)
                            .padding(.horizontal, 12).padding(.vertical, 10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(selected ? AtempoTheme.line.opacity(0.56) : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 6))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .focused($focusedDestination, equals: item)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
                Spacer()
            }
            .onMoveCommand { direction in
                guard direction == .up || direction == .down else { return }
                let choices = Destination.allCases
                let index = choices.firstIndex(of: focusedDestination ?? model.destination ?? .today) ?? 0
                let next = min(choices.count - 1, max(0, index + (direction == .down ? 1 : -1)))
                focusedDestination = choices[next]
                model.destination = choices[next]
            }
            .padding(.horizontal, 12)
            .background(AtempoTheme.paper)
            .safeAreaInset(edge: .top) {
                HStack(spacing: 9) {
                    AtempoMark().foregroundStyle(AtempoTheme.accent).frame(width: 32, height: 22)
                    Text("Sielio Focus").font(AtempoTheme.heading(22)).tracking(-0.6)
                        .lineLimit(1).minimumScaleFactor(0.78)
                }.foregroundStyle(AtempoTheme.ink).padding(.top, 18).padding(.bottom, 24)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20)
            }
            .navigationSplitViewColumnWidth(min: 175, ideal: 200, max: 240)
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 8) {
                    if model.development {
                        Label("Dev · Local", systemImage: "hammer")
                            .foregroundStyle(AtempoTheme.accent)
                        Text(rhythmText("Sin registro de actividad", "Activity tracking disabled")).font(.caption)
                    } else {
                        HStack(spacing: 7) {
                            Circle().fill(model.preferences.trackingEnabled ? AtempoTheme.accent : AtempoTheme.muted).frame(width: 5, height: 5)
                            Text(model.preferences.trackingEnabled ? "Tracking enabled" : "Tracking paused").font(.caption)
                        }.foregroundStyle(AtempoTheme.muted)
                        if model.preview { Text("Sample data preview").font(.caption).foregroundStyle(AtempoTheme.amber) }
                        Text("App details stay local").font(.caption).foregroundStyle(AtempoTheme.muted)
                    }
                }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            }
        } detail: {
            Group {
                switch model.destination ?? .today {
                case .today: TodayView()
                case .reports: ReportsView()
                case .settings: SettingsView()
                }
            }
            .background(AtempoTheme.paper)
            .foregroundStyle(AtempoTheme.ink)
            .navigationTitle((model.destination ?? .today).rawValue)
            .toolbar {
                if model.development {
                    ToolbarItem {
                        Menu {
                            Button(rhythmText("Repetir onboarding desde cero", "Restart onboarding")) {
                                model.resetDevelopment()
                                DesktopPresentation.shared.apply(model)
                            }.keyboardShortcut("r", modifiers: [.command, .shift])
                            Button(rhythmText("Revisar mi ritmo", "Review my rhythm")) { model.showOnboarding = true }
                            #if ATEMPO_DEV
                            Button(rhythmText("Ver la pausa de una app", "See the pause for an app")) {
                                AppBlocker.shared.rehearse(model.preferences.blocking.apps.first ?? BlockedApp(id: "com.apple.Music", name: rhythmText("Música", "Music")))
                            }
                            #endif
                            Button(rhythmText("Probar informes con ejemplos", "Try sample reports")) {
                                model.resetDevelopment(samples: true)
                                DesktopPresentation.shared.apply(model)
                                model.destination = .reports
                            }
                        } label: { Text("Dev") }
                    }
                } else {
                    ToolbarItem {
                        Button {
                            model.changePreferences { $0.trackingEnabled.toggle() }
                        } label: {
                            Label(model.preferences.trackingEnabled ? "Pause tracking" : "Resume tracking",
                                systemImage: model.preferences.trackingEnabled ? "pause.circle" : "play.circle")
                        }.help(model.trackingStatus)
                        .disabled(model.preview)
                    }
                }
            }
        }
        .sheet(isPresented: $model.showOnboarding) {
            RhythmSetup(initial: model.preferences.rhythm, reviewing: model.preferences.onboardingCompleted,
                        hasProfile: model.preferences.selectedProfile != nil,
                        websiteDetails: !model.preferences.enabledBrowsers.isEmpty, save: model.finishOnboarding)
        }
        .alert("Sielio Focus needs attention", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            if model.storageFailed { Button("Retry storage") { model.retryStorage() } }
            Button("Dismiss", role: .cancel) { model.errorMessage = nil }
        } message: { Text(model.errorMessage ?? "") }
    }
}

struct TimerView: View {
    @EnvironmentObject private var model: AppModel
    var compact = false
    var cycleProgress: Int { model.timer.nextKind == .longBreak || model.timer.session?.kind == .longBreak ? 4 : model.timer.completedFocusCount % 4 }
    private var rhythm: TimerConfiguration {
        model.timer.session?.profile?.timer ?? model.preferences.timerConfiguration
    }
    private var choosesLength: Bool { model.timer.phase == .ready && model.timer.nextKind == .focus && model.breath == nil }
    private var spokenTime: String {
        guard let left = model.remaining else {
            return rhythmText("\(model.timer.elapsed(at: model.monotonic).minutes) minutos de foco, sin límite",
                              "\(model.timer.elapsed(at: model.monotonic).minutes) minutes of focus, no limit")
        }
        return "\(model.timerTitle), \(Int(ceil(left / 60))) minutes remaining"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 12 : 20) {
            if model.preferences.taskEnabled { TaskLine(compact: compact) }
            VStack(alignment: .leading, spacing: compact ? 10 : 16) {
                if let breath = model.breath {
                    BreathCue(start: breath, height: compact ? 88 : 132, font: AtempoTheme.heading(compact ? 21 : 29), alignment: .leading)
                    HStack(spacing: 16) {
                        Button(rhythmText("Empezar ya", "Start now")) { model.startFocus() }.buttonStyle(BrandedActionStyle())
                        Button(rhythmText("Cancelar", "Cancel")) { model.cancelBreath() }.buttonStyle(.borderless)
                    }
                } else {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(model.timerTitle).font(AtempoTheme.heading(compact ? 21 : 29))
                    Text(model.timer.phase == .running ? "In progress" : model.timer.phase == .paused ? "Paused" : "Ready")
                        .font(.caption).foregroundStyle(AtempoTheme.muted)
                }
                Text(model.timerLabel)
                    .font(.system(size: compact ? 52 : 80, weight: .light)).monospacedDigit().tracking(-2)
                    .lineLimit(1).minimumScaleFactor(0.65)
                    .frame(maxWidth: compact ? 136 : 218, alignment: .leading)
                    .accessibilityLabel(spokenTime)
                HStack(spacing: 16) {
                    if model.timer.phase == .ready {
                        Button { model.start() } label: {
                            Label("Start \(model.timerTitle.lowercased())", systemImage: "play.fill")
                        }.buttonStyle(BrandedActionStyle())
                        if model.timer.nextKind != .focus { Button("Focus instead") { model.startFocus() }.buttonStyle(.borderless) }
                    } else {
                        if model.timer.phase == .running {
                            Button("Pause") { model.pause() }.buttonStyle(BrandedActionStyle())
                        } else {
                            Button("Resume") { model.resume() }.buttonStyle(BrandedActionStyle())
                        }
                        Button(model.timer.session?.isOpen == true ? rhythmText("Terminar", "Finish") : "End early") { model.end() }.buttonStyle(.borderless)
                    }
                }
                if !compact {
                    let length = (model.timer.session?.kind == .focus ? model.timer.session?.plannedDuration : nil) ?? rhythm.focus
                    Text((length == 0 ? rhythmText("Sin límite", "No limit") : "\(length.minutes) min focus")
                         + " · \(rhythm.shortBreak.minutes) min break")
                        .font(.subheadline).foregroundStyle(AtempoTheme.muted)
                }
                }
            }
            .padding(compact ? 0 : 24)
            .frame(maxWidth: .infinity, minHeight: compact ? nil : 250, alignment: .leading)
            .background(alignment: .topTrailing) {
                if model.timer.session?.kind == .focus || model.timer.phase == .ready {
                    AscentView(timer: model.timer, compact: compact)
                        .frame(height: compact ? 104 : nil)
                } else if !compact {
                    QuietLandscape()
                }
            }
            BlockingLine(compact: compact)
            if choosesLength {
                SessionLengthControl(minutes: Binding(get: { rhythm.focus.minutes }, set: model.setFocus))
                    .font(compact ? .callout : .body).frame(maxWidth: compact ? nil : 480)
            }
            if model.timer.phase == .ready {
                ProfileSelectionView(compact: compact)
            } else {
                HStack {
                    Text(model.timer.session?.profile?.name ?? "Custom timer").lineLimit(1)
                    Spacer()
                    Text("\(model.timer.elapsed(at: model.monotonic).durationLabel) elapsed").monospacedDigit()
                }.font(.subheadline).foregroundStyle(AtempoTheme.muted)
                if let left = model.remaining {
                    ProgressView(value: 1 - left / max(model.timer.session?.plannedDuration ?? 1, 1))
                        .accessibilityLabel("Session progress")
                }
            }
            if !compact {
                HStack(spacing: 9) {
                    ForEach(0..<4) { index in
                        Circle().fill(index < cycleProgress ? AtempoTheme.accent : AtempoTheme.line)
                            .frame(width: 7, height: 7).accessibilityHidden(true)
                    }
                    Text("\(cycleProgress) of 4 sessions")
                    Spacer()
                    Text("\(rhythm.longBreak.minutes) min break after four")
                }.font(.caption).foregroundStyle(AtempoTheme.muted)
            }
        }.foregroundStyle(AtempoTheme.ink)
    }
}

/// One task for this session, written by the person and kept on this Mac.
private struct TaskLine: View {
    @EnvironmentObject private var model: AppModel
    let compact: Bool
    var body: some View {
        let font = AtempoTheme.heading(compact ? 17 : 23)
        if model.timer.phase == .ready && model.timer.nextKind == .focus {
            TextField(rhythmText("¿Qué vas a hacer?", "What will you work on?"), text: $model.task)
                .textFieldStyle(.plain).font(font).padding(.bottom, 8)
                .overlay(alignment: .bottom) { Rectangle().fill(AtempoTheme.line).frame(height: 1) }
                .onSubmit { model.startFocus() }
        } else if !model.task.isEmpty, (model.timer.session?.kind ?? model.timer.nextKind) == .focus {
            Text(model.task).font(font).lineLimit(2).accessibilityLabel(rhythmText("Tarea: \(model.task)", "Task: \(model.task)"))
        }
    }
}

struct TodayView: View {
    @EnvironmentObject private var model: AppModel
    var timeline: [ActivityInterval] {
        let range = MetricsAggregator.day(containing: model.now)
        return model.liveActivity.filter { $0.span.end > range.start && $0.span.start < range.end &&
            !RuleResolver.isExcluded($0.identity, rules: model.preferences.rules) }.sorted { $0.span.start > $1.span.start }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 21) {
                TimerView()
                Divider()
                MetricSummary(report: model.today)
                if !model.storageFailed { DailyFocusLine(devices: model.devices) }
                Divider()
                if model.storageFailed {
                    HStack { Label("Storage unavailable. Tracking stopped.", systemImage: "exclamationmark.triangle")
                        Spacer(); Button("Retry") { model.retryStorage() } }.foregroundStyle(.orange)
                }
                HStack(alignment: .firstTextBaseline) {
                    Text("Activity").font(AtempoTheme.heading(25))
                    Text(model.now, format: .dateTime.month(.abbreviated).day())
                        .font(.caption).foregroundStyle(AtempoTheme.muted)
                    Spacer()
                    Text(model.trackingStatus).font(.caption).foregroundStyle(AtempoTheme.muted)
                        .lineLimit(1).truncationMode(.middle).help(model.trackingStatus)
                }
                if timeline.isEmpty {
                    ContentUnavailableView("Your day starts here", systemImage: "clock", description:
                        Text("Enable tracking to see active app and website time. Idle time and breaks away from your Mac are excluded."))
                } else {
                    VStack(spacing: 0) {
                        ForEach(timeline.prefix(100)) { item in
                            HStack(alignment: .top, spacing: 16) {
                                Text(item.span.start, style: .time).monospacedDigit().font(.caption).foregroundStyle(AtempoTheme.muted).frame(width: 75, alignment: .leading)
                                AppIdentityView(bundleID: item.identity.bundleID, name: item.identity.appName, iconOnly: true)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.identity.domain ?? item.identity.appName).font(.body.weight(.medium))
                                    Text("\(item.identity.appName) · \(RuleResolver.category(for: item.identity, rules: model.preferences.rules).rawValue)")
                                        .font(.caption).foregroundStyle(AtempoTheme.muted)
                                }
                                Spacer()
                                Text(item.span.duration.durationLabel).monospacedDigit().foregroundStyle(AtempoTheme.muted)
                            }.padding(.vertical, 12)
                            Divider()
                        }
                    }
                    if timeline.count > 100 { Text("Showing the latest 100 intervals. Export CSV for full history.").font(.caption).foregroundStyle(AtempoTheme.muted) }
                }
            }.padding(32)
        }
    }
}

/// Today against the time someone set aside, wherever it happened.
private struct DailyFocusLine: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var devices: AccountSession
    @State private var editing = false

    var body: some View {
        let daily = model.dailyFocus
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Label(rhythmText("Foco de hoy · \(daily.label)", "Focus today · \(daily.label)"), systemImage: "sun.horizon")
                    .monospacedDigit()
                Spacer(minLength: 0)
                Button(rhythmText("Cambiar", "Adjust")) { editing = true }.buttonStyle(.borderless)
                    .accessibilityLabel(rhythmText("Cambiar el foco al día", "Adjust daily focus"))
                    .popover(isPresented: $editing, arrowEdge: .bottom) { editor }
            }.foregroundStyle(AtempoTheme.ink)
            DayProgress(value: daily, elsewhere: elsewhereName(devices.others)).foregroundStyle(AtempoTheme.muted)
        }.font(.callout)
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(rhythmText("¿Cuánto foco quieres hoy?", "How much focus feels right?")).font(AtempoTheme.heading(21))
            DailyGoalControl(minutes: Binding(get: { model.preferences.dailyFocusMinutes }, set: model.setDailyGoal))
            Divider()
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(rhythmText("Cuenta Sielio", "Sielio account"))
                    Text(accountStatus(devices)).font(.callout).foregroundStyle(AtempoTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Button(devices.account == nil ? rhythmText("Conectar…", "Connect…") : rhythmText("Ver…", "View…")) {
                    editing = false
                    model.showSettings(.data)
                }
            }
        }.padding(22).frame(width: 340).background(AtempoTheme.paper).foregroundStyle(AtempoTheme.ink)
    }
}

struct MetricSummary: View {
    var report: MetricsReport
    var comparisonCurrent: MetricsReport? = nil
    var previous: MetricsReport? = nil
    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            metric("Screen time", report.screenSeconds.durationLabel, color: AtempoTheme.accent,
                delta: difference(comparisonCurrent?.screenSeconds, previous?.screenSeconds))
            metric("Active focus", report.focusSeconds.durationLabel, color: AtempoTheme.focus,
                delta: difference(comparisonCurrent?.focusSeconds, previous?.focusSeconds))
            metric("Pomodoros", String(report.completedPomodoros), color: AtempoTheme.violet,
                delta: previous.map { "Previously \($0.completedPomodoros)" })
        }
    }
    private func difference(_ current: TimeInterval?, _ previous: TimeInterval?) -> String? {
        guard let current, let previous else { return nil }
        guard previous > 0 else { return "No prior recorded time" }
        return "\(current >= previous ? "+" : "−")\(abs(current - previous).durationLabel) vs previous"
    }
    private func metric(_ title: String, _ value: String, color: Color, delta: String?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline).foregroundStyle(AtempoTheme.muted)
            Text(value).font(.system(size: 29, weight: .light)).monospacedDigit().foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.75)
            if let delta { Text(delta).font(.caption).foregroundStyle(AtempoTheme.muted) }
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
}

enum UsageKind { case apps, websites, categories }
struct UsageList: View {
    var title: String
    var rows: [UsageRow]
    var kind: UsageKind
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(AtempoTheme.heading(21))
            if rows.isEmpty { Text("No \(title.lowercased()) recorded.").font(.subheadline).foregroundStyle(AtempoTheme.muted) }
            ForEach(rows.prefix(12)) { row in
                HStack {
                    if kind == .apps { AppIdentityView(bundleID: row.id, name: row.name) }
                    else {
                        Circle().fill(color(row)).frame(width: 8, height: 8).accessibilityHidden(true)
                        Text(row.name).lineLimit(1).help(row.name)
                    }
                    Spacer(minLength: 8)
                    Text(row.seconds.durationLabel).monospacedDigit().foregroundStyle(AtempoTheme.muted)
                }
                GeometryReader { geometry in
                    Rectangle().fill(color(row)).frame(width: geometry.size.width * min(1, row.seconds / max(rows.first?.seconds ?? 1, 1)))
                }.frame(height: 2).accessibilityHidden(true)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func color(_ row: UsageRow) -> Color {
        kind == .categories ? AtempoTheme.categoryColor(row.name) : AtempoTheme.dataColor(row.id)
    }
}

struct MenuBarView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            TimerView(compact: true)
            Divider()
            Text("Today: \(model.today.focusSeconds.durationLabel) active focus · \(model.today.completedPomodoros) Pomodoros").font(.caption)
                .foregroundStyle(AtempoTheme.muted)
            HStack(spacing: 16) {
                Button("Today") { open(.today) }
                Button("Reports") { open(.reports) }
                Button("Settings") { open(.settings) }
                Spacer()
                Button { NSApplication.shared.terminate(nil) } label: { Image(systemName: "power") }
                    .help("Quit Sielio Focus").accessibilityLabel("Quit Sielio Focus")
            }.buttonStyle(.borderless)
            Button(model.preferences.trackingEnabled ? "Pause tracking" : "Resume tracking") {
                model.changePreferences { $0.trackingEnabled.toggle() }
            }.buttonStyle(.borderless).disabled(model.preview)
        }
        .padding(20)
        .frame(width: 350)
        // MenuBarExtra proposes a compressed height. Let the complete stack size its panel.
        .fixedSize(horizontal: false, vertical: true)
        .background(AtempoTheme.paper)
        .foregroundStyle(AtempoTheme.ink)
    }
    private func open(_ destination: Destination) {
        model.destination = destination
        openWindow(id: "dashboard"); NSApplication.shared.activate(ignoringOtherApps: true)
    }
}

extension TimeInterval {
    var minutes: Int { Int(self / 60) }
    var durationLabel: String {
        let seconds = max(0, Int(self)), minutes = seconds / 60
        if minutes >= 60 { return "\(minutes / 60)h \(minutes % 60)m" }
        if minutes > 0 { return "\(minutes)m" }
        return "\(seconds)s"
    }
}
