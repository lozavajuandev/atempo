import AtempoCore
#if !ATEMPO_DEV
import DeviceActivity
import FamilyControls
import ManagedSettings
#endif
import SwiftUI

@main struct AtempoMobile: App {
    @StateObject private var account = AccountSession()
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
    @State private var minutes = 25
    @State private var rhythmCompleted = false
    @State private var guidedStart = true
    @State private var dailyFocusMinutes = 0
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

    private var startTitle: String {
        if authorized && hasSelection {
            return guidedStart ? rhythmText("Respirar y bloquear", "Breathe and block") : rhythmText("Empezar y bloquear", "Start and block")
        }
        return guidedStart ? rhythmText("Respirar y empezar", "Breathe and focus") : rhythmText("Empezar", "Start focus")
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 16) {
                        if let running {
                            if taskEnabled && !task.isEmpty {
                                Text(task).font(.system(.title2, design: .serif)).lineLimit(2)
                                    .accessibilityLabel(rhythmText("Tarea: \(task)", "Task: \(task)"))
                            }
                            Text(timerInterval: running.start...running.end, countsDown: true)
                                .font(.system(size: 62, weight: .light)).monospacedDigit()
                            #if ATEMPO_DEV
                            Text(running.shield == nil ? rhythmText("Concentración", "Focus timer") :
                                    rhythmText("Bloqueo simulado", "Simulated shield"))
                            #else
                            Text(running.shield == nil ? "Focus timer" : "Distractions paused")
                            #endif
                            Button(rhythmText("Terminar antes", "End early")) { confirmStop = true }
                                .confirmationDialog(rhythmText("¿Terminar la sesión y desbloquear las apps?", "End focus and unblock apps?"), isPresented: $confirmStop) {
                                    Button(rhythmText("Terminar la sesión", "End focus"), role: .destructive) { finish(at: Date()) }
                                }
                        } else if let breath {
                            BreathCue(start: breath, height: 210, font: .system(.title, design: .serif))
                            Button(rhythmText("Cancelar", "Cancel")) { self.breath = nil }
                        } else {
                            if taskEnabled {
                                TextField(rhythmText("¿Qué vas a hacer?", "What will you work on?"), text: $task)
                                    .font(.system(.title2, design: .serif)).submitLabel(.done).padding(.bottom, 10)
                                    .overlay(alignment: .bottom) { Rectangle().fill(AtempoTheme.line).frame(height: 1) }
                            } else {
                                Text(rhythmText("Un momento para ti", "A moment to focus")).font(.system(.title, design: .serif))
                            }
                            Picker("Minutes", selection: $minutes) {
                                ForEach(FocusRhythm.sessions, id: \.self) { Text("\($0) min").tag($0) }
                            }.pickerStyle(.segmented)
                            Button(startTitle) {
                                error = nil
                                if guidedStart { breath = Date() } else { start() }
                            }.buttonStyle(.borderedProminent).disabled(!loaded || requestingAccess)
                            if guidedStart {
                                Text(rhythmText("Una respiración y empieza tu sesión.", "One slow breath, then your timer begins."))
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }.multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.vertical, 20)
                }.listRowBackground(Color.clear)
                if let error { Text(error).foregroundStyle(.red) }
                if loaded && dailyFocusMinutes > 0 {
                    TimelineView(.periodic(from: .now, by: 15)) { tick in
                        let current = running?.session(through: tick.date)
                        if let daily = DailyFocus(sessions: history + (current.map { [$0] } ?? []),
                                                  reference: dailyFocusMinutes, now: tick.date) {
                            DailyFocusLine(value: daily)
                        }
                    }
                }
                if running == nil && breath == nil {
                    Section {
                        Button(rhythmText("Revisar mi ritmo", "Review my rhythm")) { showingSetup = true }
                            .disabled(!loaded || requestingAccess)
                    }
                    Section(rhythmText("Distracciones", "Distractions")) {
                        if authorized {
                            #if ATEMPO_DEV
                            Button(rhythmText("Elegir apps de ejemplo", "Choose sample apps")) { showPicker = true }
                            if !selection.isEmpty {
                                Text(selection.sorted().joined(separator: " · ")).font(.footnote).foregroundStyle(.secondary)
                            }
                            #else
                            Button(rhythmText("Elegir apps, categorías y sitios", "Choose apps, categories and sites")) { showPicker = true }
                            Text("\(count) apps · \(selection.categoryTokens.count) categories · \(selection.webDomainTokens.count) sites")
                                .font(.footnote).foregroundStyle(.secondary)
                            #endif
                        } else {
                            Button(rhythmText("Permitir Tiempo en pantalla", "Allow Screen Time access")) {
                                requestAccessAndChoose()
                            }.disabled(requestingAccess)
                            Text(rhythmText("Es opcional. Tú eliges qué pausar y cuándo terminar.", "Optional. Choose what to pause during focus. You can end a session at any time."))
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    #if ATEMPO_DEV
                    Text(rhythmText("Dev · Tiempo en pantalla simulado. No se bloquean apps ni se envían datos.",
                                    "Dev · Screen Time is simulated. No apps are blocked or data sent."))
                        .font(.footnote).foregroundStyle(.secondary)
                    #else
                    if authorized {
                        Section("Screen Time today · private on this device") {
                            DeviceActivityReport(.init("Atempo.today"), filter: DeviceActivityFilter(
                                segment: .daily(during: MetricsAggregator.day(containing: Date())), devices: .init([.iPhone])))
                                .frame(height: 52)
                        }
                    }
                    AccountSection(session: account, capture: snapshot).disabled(!loaded)
                    #endif
                }
            }
            .navigationTitle("Sielio Focus")
            #if ATEMPO_DEV
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("Dev") {
                        Button(rhythmText("Repetir onboarding desde cero", "Restart onboarding")) { restart() }
                        if let running {
                            Button(rhythmText("Saltar a los últimos 5 segundos", "Skip to the last 5 seconds")) {
                                let start = Date().addingTimeInterval(5 - running.end.timeIntervalSince(running.start))
                                self.running = FocusWindow(start: start, minutes: minutes, shield: running.shield)
                            }
                        } else if breath == nil {
                            Button(rhythmText("Revisar mi ritmo", "Review my rhythm")) { showingSetup = true }
                            Button(rhythmText("Simular permiso denegado", "Simulate denied access")) {
                                authorized = false
                                selection = []
                                accessUnavailable()
                            }
                        }
                    }
                }
            }
            .fullScreenCover(isPresented: $showPicker) { DevelopmentPicker(selection: $selection) }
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
                        dailyFocusMinutes = draft.daily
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
        } catch { self.error = "Couldn’t read your focus history. The original data has been kept." }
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
        } catch {
            clear(window)
            running = nil
            self.error = "Couldn’t start focus. Check Screen Time access or try without blocking."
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
        do { try save() } catch { self.error = "Couldn’t save this session." }
    }

    private func snapshot(_ range: DateInterval) throws -> DeviceMetrics {
        guard loaded else { throw CocoaError(.fileReadUnknown) }
        return DeviceMetrics(activity: [], sessions: history, rules: [], range: range)
    }
}
