import AtempoCore
#if !ATEMPO_DEV
import DeviceActivity
import FamilyControls
import ManagedSettings
#endif
import SwiftUI

@main struct AtempoMobile: App {
    #if ATEMPO_DEV
    @StateObject private var account = AccountSession(remembers: false)
    #else
    @StateObject private var account = AccountSession(remembers: true)
    #endif
    var body: some Scene {
        #if ATEMPO_DEV
        WindowGroup { DevelopmentPhone(account: account) }
        #if targetEnvironment(macCatalyst)
        .defaultSize(width: 393, height: 815)
        #endif
        #else
        WindowGroup { FocusView(account: account) }
        #endif
    }
}

struct FocusView: View {
    @ObservedObject var account: AccountSession
    @Environment(\.scenePhase) private var phase
    @State private var showPicker = false
    @State private var confirmStop = false
    #if ATEMPO_DEV
    var previewHome = false
    @State private var minutes = 25
    @State private var rhythmCompleted = false
    @State private var guidedStart = true
    @State private var dailyFocusMinutes = 0
    @State private var dailyFocusChanged = 0.0
    @State private var taskEnabled = false
    @State private var task = ""
    @State private var stored = Data()
    @State private var shieldIndex = 0
    @State private var authorized = false
    @State private var selection = Set<String>()
    @Environment(\.restartDevelopment) private var restart
    private var hasSelection: Bool { !selection.isEmpty }
    #else
    @ObservedObject private var authorization = AuthorizationCenter.shared
    @State private var selection = FamilyActivitySelection()
    @AppStorage("focusHistory") private var stored = Data()
    @AppStorage("shieldIndex") private var shieldIndex = 0
    @AppStorage("focusMinutes") private var minutes = 25
    @AppStorage("rhythmCompleted") private var rhythmCompleted = false
    @AppStorage("guidedStart") private var guidedStart = true
    @AppStorage("dailyFocusMinutes") private var dailyFocusMinutes = 0
    @AppStorage("dailyFocusChanged") private var dailyFocusChanged = 0.0
    @AppStorage("focusTaskEnabled") private var taskEnabled = false
    @AppStorage("focusTask") private var task = ""
    private var authorized: Bool { authorization.authorizationStatus == .approved }
    private var count: Int { selection.applicationTokens.count }
    private var hasSelection: Bool { count > 0 || !selection.categoryTokens.isEmpty || !selection.webDomainTokens.isEmpty }
    #endif
    @State private var showingSetup = false
    @State private var chooseAfterSetup = false
    @State private var requestingAccess = false
    @State private var breath: Date?
    @State private var running: FocusWindow?
    @State private var history: [FocusSession] = []
    @State private var error: String?
    @State private var loaded = false

    private var currentRhythm: FocusRhythm {
        var aids: Set<FocusAid> = []
        if taskEnabled { aids.insert(.task) }
        if authorized && hasSelection { aids.insert(.apps) }
        if guidedStart { aids.insert(.calm) }
        return FocusRhythm(minutes: minutes, daily: dailyFocusMinutes, aids: aids)
    }

    private var goal: DailyGoal {
        get { DailyGoal(minutes: dailyFocusMinutes, changed: dailyFocusChanged > 0 ? Date(timeIntervalSince1970: dailyFocusChanged) : nil) }
        nonmutating set { dailyFocusMinutes = newValue.minutes; dailyFocusChanged = newValue.changed.timeIntervalSince1970 }
    }
    private func setGoal(_ minutes: Int) {
        goal = goal.changing(to: minutes, at: Date())
        shareSoon()
    }
    private func shareSoon() {
        account.syncSoon()
        account.keepInSync(every: 60, snapshot)
    }

    private var startTitle: String {
        if authorized && hasSelection {
            return guidedStart ? rhythmText("Respirar y bloquear", "Breathe and block") : rhythmText("Empezar y bloquear", "Start and block")
        }
        return guidedStart ? rhythmText("Respirar y empezar", "Breathe and focus") : rhythmText("Empezar", "Start focus")
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var writingTask: Bool

    var body: some View {
        NavigationStack {
            GeometryReader { bounds in
                ScrollView {
                    VStack(spacing: 0) {
                        masthead.padding(.horizontal, 24).padding(.top, 8)
                        if let breath {
                            breathing(breath)
                        } else {
                            Spacer(minLength: 0)
                            FocusLandscape(window: running)
                                .frame(height: min(290, bounds.size.width * 0.53, max(150, bounds.size.height * 0.27)))
                                .padding(.vertical, bounds.size.height < 720 ? 4 : 12)
                            VStack(spacing: 0) {
                                if let running {
                                    countdown(running)
                                } else {
                                    setup
                                }
                                if let error {
                                    Label(error, systemImage: "exclamationmark.circle")
                                        .font(.callout).foregroundStyle(AtempoTheme.accent)
                                        .fixedSize(horizontal: false, vertical: true).padding(.top, 16)
                                }
                                if running == nil { options.padding(.top, 26) }
                                today
                            }.padding(.horizontal, 24)
                            Spacer(minLength: 0)
                        }
                    }
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity, minHeight: max(0, bounds.size.height - 22))
                    .padding(.bottom, 22)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: breath != nil)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: running != nil)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.interactively)
            }
            .foregroundStyle(AtempoTheme.ink)
            .background(AtempoTheme.paper.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            #if ATEMPO_DEV
            .fullScreenCover(isPresented: $showPicker) { DevelopmentPicker(selection: $selection).tint(AtempoTheme.accent) }
            #else
            .familyActivityPicker(isPresented: $showPicker, selection: $selection)
            #endif
            .fullScreenCover(isPresented: $showingSetup, onDismiss: {
                guard chooseAfterSetup else { return }
                chooseAfterSetup = false
                requestAccessAndChoose()
            }) {
                RhythmSetup(initial: currentRhythm, reviewing: rhythmCompleted) { draft in
                    if let draft {
                        minutes = draft.minutes
                        setGoal(draft.daily)
                        guidedStart = draft.aids.contains(.calm)
                        taskEnabled = draft.aids.contains(.task)
                        if !taskEnabled { task = "" }
                        chooseAfterSetup = draft.aids.contains(.apps)
                        if !chooseAfterSetup { selection = .init() }
                    }
                    rhythmCompleted = true
                    showingSetup = false
                    return true
                }
            }
            .onAppear {
                #if ATEMPO_DEV
                if !loaded && previewHome {
                    rhythmCompleted = true
                    dailyFocusMinutes = 120
                    authorized = true
                    selection = ["Instagram", "TikTok", "YouTube"]
                }
                #endif
                load()
                if loaded && !rhythmCompleted && running == nil { showingSetup = true }
            }
            .onChange(of: phase) { _, value in
                if value == .active { reconcile() } else { breath = nil }
            }
            .task(id: breath) {
                guard let breath else { return }
                do { try await Task.sleep(for: .seconds(BreathGuide.session.duration)) } catch { return }
                guard self.breath == breath, phase == .active else { return }
                self.breath = nil
                start()
            }
            .task(id: running) {
                guard let running else { return }
                do { try await Task.sleep(for: .seconds(max(0, running.end.timeIntervalSinceNow))) } catch { return }
                reconcile()
            }
        }
        .tint(AtempoTheme.accent)
        // Outside the stack, so it carries on while another page is open.
        .task(id: phase) {
            while phase == .active, !Task.isCancelled {
                if loaded { account.keepInSync(every: 60, snapshot) }
                try? await Task.sleep(for: .seconds(5))
            }
        }
        .onChange(of: account.sharedGoal, initial: true) { _, shared in
            if let shared, shared.changed > goal.changed { goal = shared }
        }
    }

    private var masthead: some View {
        HStack(spacing: 12) {
            RhythmBrand(font: .title2).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            #if ATEMPO_DEV
            Menu {
                Button(rhythmText("Repetir onboarding desde cero", "Restart onboarding")) { restart() }
                if let running {
                    Button(rhythmText("Saltar a los últimos 5 segundos", "Skip to the last 5 seconds")) {
                        let start = Date().addingTimeInterval(5 - running.end.timeIntervalSince(running.start))
                        self.running = FocusWindow(start: start, minutes: minutes, shield: running.shield)
                    }
                } else if breath == nil {
                    Button(rhythmText("Revisar mi ritmo", "Review my rhythm")) { showingSetup = true }
                    Button(rhythmText("Simular 45 min de foco en tu Mac", "Simulate 45 min of focus on your Mac")) {
                        account.rehearse(minutes: 45)
                    }
                    Button(rhythmText("Simular permiso denegado", "Simulate denied access")) {
                        authorized = false
                        selection = []
                        accessUnavailable()
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Text("Dev").font(.subheadline)
                    Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
                }.foregroundStyle(AtempoTheme.muted).frame(minWidth: 44, minHeight: 44)
            }.buttonStyle(.plain)
            #endif
        }.frame(minHeight: 44)
    }

    private var setup: some View {
        VStack(spacing: 0) {
            if taskEnabled {
                TextField(rhythmText("¿Qué vas a hacer?", "What will you work on?"), text: $task)
                    .focused($writingTask).submitLabel(.done)
                    .font(.system(.title, design: .serif)).multilineTextAlignment(.center)
                    .padding(.bottom, 8)
                    .overlay(alignment: .bottom) { rule }
            } else {
                Text(rhythmText("Un momento para ti", "A moment to focus"))
                    .font(.system(.title, design: .serif)).multilineTextAlignment(.center)
            }
            durationChoices.padding(.top, 18)
            Button {
                writingTask = false
                error = nil
                if guidedStart { breath = Date() } else { start() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: guidedStart ? "wind" : "play.fill").accessibilityHidden(true)
                    Text(startTitle).fontWeight(.semibold).multilineTextAlignment(.center)
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 54)
                .foregroundStyle(AtempoTheme.onAccent)
                .background(AtempoTheme.accent, in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain).disabled(!loaded || requestingAccess)
            .opacity(loaded && !requestingAccess ? 1 : 0.5)
            .padding(.top, 24)
            if guidedStart {
                Text(rhythmText("Primero, 8 segundos para respirar.", "First, 8 seconds to breathe."))
                    .font(.footnote).foregroundStyle(AtempoTheme.muted)
                    .multilineTextAlignment(.center).padding(.top, 12)
            }
        }
    }

    private var durationChoices: some View {
        let columns = typeSize >= .accessibility4 ? 1 : (typeSize.isAccessibilitySize ? 2 : 4)
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: columns), spacing: 10) {
            ForEach(FocusRhythm.sessions, id: \.self) { value in
                let selected = minutes == value
                Button {
                    writingTask = false
                    minutes = value
                } label: {
                    VStack(spacing: 8) {
                        Text("\(value) min").font(.body.weight(selected ? .semibold : .regular))
                            .foregroundStyle(selected ? AtempoTheme.accent : AtempoTheme.muted)
                            .lineLimit(1).minimumScaleFactor(0.76)
                        Capsule().fill(selected ? AtempoTheme.accent : AtempoTheme.line)
                            .frame(height: selected ? 2.5 : 1).frame(height: 3)
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain)
                .accessibilityLabel(rhythmText("\(value) minutos", "\(value) minutes"))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(rhythmText("Duración de la sesión", "Session length"))
        .sensoryFeedback(.selection, trigger: minutes)
    }

    private var selectionSummary: String {
        guard authorized else {
            return rhythmText("Activar Tiempo en pantalla", "Allow Screen Time access")
        }
        #if ATEMPO_DEV
        return selection.isEmpty ? rhythmText("Elegir apps de ejemplo", "Choose sample apps")
                                 : selection.sorted().joined(separator: " · ")
        #else
        if !hasSelection { return rhythmText("Elegir apps, categorías y sitios", "Choose apps, categories and sites") }
        let categories = selection.categoryTokens.count
        let sites = selection.webDomainTokens.count
        return rhythmText("Apps: \(count) · Categorías: \(categories) · Sitios: \(sites)",
                          "Apps: \(count) · Categories: \(categories) · Sites: \(sites)")
        #endif
    }

    private var rule: some View { Rectangle().fill(AtempoTheme.line).frame(height: 1) }

    private var options: some View {
        VStack(spacing: 0) {
            rule
            Button {
                writingTask = false
                requestAccessAndChoose()
            } label: {
                row("hand.raised", rhythmText("Pausar distracciones", "Pause distractions"), subtitle: selectionSummary)
            }.disabled(requestingAccess)
            rule
            Button {
                writingTask = false
                showingSetup = true
            } label: {
                row("slider.horizontal.3", rhythmText("Revisar mi ritmo", "Review my rhythm"))
            }.disabled(!loaded || requestingAccess)
            rule
        }.buttonStyle(.plain)
    }

    private func row(_ icon: String, _ title: String, subtitle: String? = nil) -> some View {
        HStack(spacing: 13) {
            Image(systemName: icon).frame(width: 22).foregroundStyle(AtempoTheme.accent).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.body.weight(.medium))
                if let subtitle { Text(subtitle).font(.subheadline).foregroundStyle(AtempoTheme.muted) }
            }.multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(AtempoTheme.muted).accessibilityHidden(true)
        }.padding(.vertical, 15).frame(minHeight: 52).contentShape(Rectangle())
    }

    @ViewBuilder private var today: some View {
        if loaded {
            NavigationLink { dayPage } label: {
                counting { daily in
                    VStack(alignment: .leading, spacing: 10) {
                        if typeSize.isAccessibilitySize {
                            VStack(alignment: .leading) { dailyTitle; dailyTime(daily) }
                        } else {
                            HStack(spacing: 8) {
                                dailyTitle
                                Spacer()
                                dailyTime(daily)
                                Image(systemName: "chevron.right").font(.footnote).accessibilityHidden(true)
                            }
                        }
                        DayProgress(value: daily, elsewhere: elsewhereName(account.others))
                    }.font(.subheadline).foregroundStyle(AtempoTheme.muted).frame(minHeight: 44).contentShape(Rectangle())
                }
            }
            .buttonStyle(.plain).accessibilityElement(children: .combine)
            .accessibilityHint(rhythmText("Cambia tu foco al día y tu cuenta", "Adjust your daily focus and account"))
            .padding(.top, 16)
        }
        #if ATEMPO_DEV
        if running == nil {
            Text(rhythmText("Dev · Bloqueo simulado y datos de prueba.", "Dev · Simulated blocking and test data."))
                .font(.caption).foregroundStyle(AtempoTheme.muted).multilineTextAlignment(.center).padding(.top, 18)
        }
        #endif
    }

    private func counting<Content: View>(@ViewBuilder _ content: @escaping (DailyFocus) -> Content) -> some View {
        TimelineView(.periodic(from: .now, by: 15)) { tick in
            content(DailyFocus(sessions: sessions(through: tick.date), others: account.others,
                               reference: dailyFocusMinutes, now: tick.date))
        }
    }

    private var dailyTitle: some View {
        Label(rhythmText("Foco de hoy", "Focus today"), systemImage: "sun.horizon")
            .fixedSize(horizontal: false, vertical: true)
    }

    private func dailyTime(_ value: DailyFocus) -> some View {
        Text(value.label).monospacedDigit().fixedSize(horizontal: false, vertical: true)
    }

    private var dayPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                counting { daily in
                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(focusTime(daily.minutes)).font(.system(size: 56, weight: .light)).monospacedDigit()
                                .lineLimit(1).minimumScaleFactor(0.6)
                            Text(daily.reference == 0 ? rhythmText("de foco hoy", "of focus today")
                                 : rhythmText("de foco hoy, de \(focusTime(daily.reference))", "of focus today, of \(focusTime(daily.reference))"))
                                .foregroundStyle(AtempoTheme.muted)
                        }
                        DayProgress(value: daily, elsewhere: elsewhereName(account.others))
                            .font(.subheadline).foregroundStyle(AtempoTheme.muted)
                    }.accessibilityElement(children: .combine)
                }
                Text(rhythmText("¿Cuánto foco quieres al día?", "How much focus feels right each day?"))
                    .font(.system(.title2, design: .serif)).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader).padding(.top, 40).padding(.bottom, 20)
                DailyGoalControl(minutes: Binding(get: { dailyFocusMinutes }, set: setGoal))
                rule.padding(.top, 34)
                NavigationLink {
                    List { AccountSection(session: account, capture: snapshot) }
                        .scrollContentBackground(.hidden).background(AtempoTheme.paper)
                        .navigationTitle(rhythmText("Cuenta Sielio", "Sielio account"))
                        .navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
                } label: {
                    row("laptopcomputer.and.iphone", rhythmText("Cuenta Sielio", "Sielio account"), subtitle: accountStatus(account))
                }.buttonStyle(.plain)
                rule
                #if !ATEMPO_DEV
                if authorized {
                    Text(rhythmText("Tiempo en pantalla de hoy", "Screen Time today")).font(.body.weight(.medium)).padding(.top, 24)
                    DeviceActivityReport(.init("Atempo.today"), filter: DeviceActivityFilter(
                        segment: .daily(during: MetricsAggregator.day(containing: Date())), devices: .init([.iPhone])))
                        .frame(height: 52)
                }
                #endif
            }
            .padding(.horizontal, 24).padding(.vertical, 16)
            .frame(maxWidth: 560).frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(AtempoTheme.ink).background(AtempoTheme.paper.ignoresSafeArea())
        .navigationTitle(rhythmText("Tu día", "Your day"))
        .navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
    }

    private func breathing(_ date: Date) -> some View {
        VStack(spacing: 28) {
            Spacer(minLength: 10)
            BreathCue(start: date, height: 270, font: .system(.largeTitle, design: .serif))
            Spacer(minLength: 12)
            Text(rhythmText("Después, \(minutes) minutos de foco.", "Then, \(minutes) minutes of focus."))
                .foregroundStyle(AtempoTheme.muted).multilineTextAlignment(.center)
            Button(rhythmText("Cancelar", "Cancel")) { breath = nil }
                .frame(minHeight: 44).buttonStyle(.plain).padding(.bottom, 24)
        }.padding(.horizontal, 24)
    }

    private func countdown(_ window: FocusWindow) -> some View {
        VStack(spacing: 12) {
            Group {
                if taskEnabled && !task.isEmpty {
                    Text(task).accessibilityLabel(rhythmText("Tarea: \(task)", "Task: \(task)"))
                } else {
                    Text(rhythmText("Tiempo de foco", "Focus time"))
                }
            }.font(.system(.title, design: .serif)).multilineTextAlignment(.center).lineLimit(3)
            Text(timerInterval: window.start...window.end, countsDown: true)
                .font(.system(size: 76, weight: .light)).monospacedDigit().minimumScaleFactor(0.55)
                .lineLimit(1).multilineTextAlignment(.center)
            if window.shield != nil {
                #if ATEMPO_DEV
                Label(rhythmText("Bloqueo simulado", "Simulated blocking"), systemImage: "hand.raised")
                #else
                Label(rhythmText("Distracciones en pausa", "Distractions paused"), systemImage: "hand.raised")
                #endif
            }
            Button(rhythmText("Terminar antes", "End early")) { confirmStop = true }
                .padding(.horizontal, 24).frame(minHeight: 48)
                .overlay(Capsule().stroke(AtempoTheme.line)).buttonStyle(.plain)
                .padding(.vertical, 26)
                .confirmationDialog(rhythmText("¿Terminar la sesión y desbloquear las apps?", "End focus and unblock apps?"), isPresented: $confirmStop) {
                    Button(rhythmText("Terminar la sesión", "End focus"), role: .destructive) { finish(at: Date()) }
                }
        }
    }

    private func requestAccessAndChoose() {
        guard !requestingAccess, running == nil else { return }
        #if ATEMPO_DEV
        error = nil
        authorized = true
        showPicker = true
        #else
        if authorized { showPicker = true; return }
        requestingAccess = true
        Task { @MainActor in
            defer { requestingAccess = false }
            do {
                try await authorization.requestAuthorization(for: .individual)
                error = nil
                showPicker = true
            } catch {
                accessUnavailable()
            }
        }
        #endif
    }

    private func accessUnavailable() {
        error = rhythmText("Sin acceso a Tiempo en pantalla. Puedes usar el temporizador sin bloquear apps.",
                           "Screen Time access unavailable. You can still focus without blocking.")
    }

    private struct Log: Codable {
        var running: FocusWindow?
        var history: [FocusSession]
    }

    private func load() {
        guard !loaded else { return }
        do {
            if !stored.isEmpty {
                let log = try JSONDecoder().decode(Log.self, from: stored)
                running = log.running
                history = log.history
            }
            loaded = true
            reconcile()
        } catch { self.error = rhythmText("No se pudo leer tu historial. Tus datos se conservaron.", "Couldn’t read your focus history. The original data has been kept.") }
    }

    private func save() throws {
        history.removeAll { ($0.endedAt ?? $0.startedAt) < Date().addingTimeInterval(-604800) }
        stored = try JSONEncoder().encode(Log(running: running, history: history))
    }

    private func start() {
        let now = Date()
        let shouldBlock = authorized && hasSelection
        shieldIndex = (shieldIndex + 1) % 8
        let window = FocusWindow(start: now, minutes: minutes, shield: shouldBlock ? "focus-\(shieldIndex)" : nil)
        do {
            #if !ATEMPO_DEV
            if let name = window.shield {
                let parts: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
                let schedule = DeviceActivitySchedule(intervalStart: Calendar.current.dateComponents(parts, from: now),
                    intervalEnd: Calendar.current.dateComponents(parts, from: window.end), repeats: false)
                try DeviceActivityCenter().startMonitoring(.init(name), during: schedule)
            }
            #endif
            running = window
            try save()
            #if !ATEMPO_DEV
            if let name = window.shield {
                let store = ManagedSettingsStore(named: .init(name))
                store.shield.applications = selection.applicationTokens
                store.shield.applicationCategories = .specific(selection.categoryTokens)
                store.shield.webDomains = selection.webDomainTokens
            }
            #endif
            shareSoon()
        } catch {
            clear(window)
            running = nil
            self.error = rhythmText("No se pudo iniciar la sesión. Revisa Tiempo en pantalla o prueba sin bloqueo.", "Couldn’t start focus. Check Screen Time access or try without blocking.")
        }
    }

    private func clear(_ window: FocusWindow) {
        #if !ATEMPO_DEV
        guard let name = window.shield else { return }
        ManagedSettingsStore(named: .init(name)).clearAllSettings()
        DeviceActivityCenter().stopMonitoring([.init(name)])
        #endif
    }

    private func reconcile() {
        if let running, Date() >= running.end { finish(at: running.end) }
    }

    private func finish(at date: Date) {
        guard let window = running else { return }
        clear(window)
        if let session = window.session(through: date) { history.append(session) }
        running = nil
        do { try save() } catch { self.error = rhythmText("No se pudo guardar la sesión.", "Couldn’t save this session.") }
        shareSoon()
    }

    private func sessions(through date: Date) -> [FocusSession] {
        history + (running?.session(through: date).map { [$0] } ?? [])
    }

    private func snapshot(_ range: DateInterval) throws -> DeviceMetrics {
        guard loaded else { throw CocoaError(.fileReadUnknown) }
        return DeviceMetrics(activity: [], sessions: sessions(through: range.end), rules: [], range: range,
                             goal: goal, platform: "iphone")
    }
}

/// Keep the grain static. Only the walker needs animation during a focus window.
private struct FocusLandscape: View {
    let window: FocusWindow?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let moon = SetupMoon.frame(in: CGRect(origin: .zero, size: size))
            MountainBackdrop()
            MoonDust(fullness: 0.7, loose: 0)
                .frame(width: moon.width * MoonDust.reach, height: moon.height * MoonDust.reach)
                .position(x: moon.midX, y: moon.midY)
            if let window {
                let walking = !reduceMotion && phase == .active
                TimelineView(.animation(minimumInterval: walking ? 1.0 / 24 : 1, paused: phase != .active)) { tick in
                    let elapsed = max(0, tick.date.timeIntervalSince(window.start))
                    let fraction = min(1, elapsed / max(1, window.end.timeIntervalSince(window.start)))
                    walker(size, fraction: fraction, elapsed: elapsed, walking: walking && fraction < 1)
                }
            } else {
                walker(size, fraction: 0, elapsed: 0, walking: false)
            }
        }.accessibilityHidden(true).allowsHitTesting(false)
    }

    private func walker(_ size: CGSize, fraction: Double, elapsed: Double, walking: Bool) -> some View {
        let x = AscentTrail.start + fraction * (AscentTrail.summit - AscentTrail.start)
        let height = min(size.height * 0.22, 44)
        return Hiker(elapsed: elapsed, walking: walking, x: x, terrainSize: size)
            .frame(width: height, height: height * 1.2)
            .position(x: size.width * x, y: size.height * AscentTrail.altitudeY(x) - height * 0.5)
    }
}
