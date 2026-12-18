import AtempoCore
import DeviceActivity
import FamilyControls
import ManagedSettings
import SwiftUI

@main struct AtempoMobile: App {
    @StateObject private var account = AccountSession()
    var body: some Scene {
        WindowGroup { FocusView(account: account) }
    }
}

struct FocusView: View {
    @ObservedObject var account: AccountSession
    @ObservedObject private var authorization = AuthorizationCenter.shared
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selection = FamilyActivitySelection()
    @State private var showPicker = false
    @State private var confirmStop = false
    @AppStorage("focusMinutes") private var minutes = 25
    @AppStorage("rhythmCompleted") private var rhythmCompleted = false
    @AppStorage("guidedStart") private var guidedStart = true
    @AppStorage("dailyFocusMinutes") private var dailyFocusMinutes = 0
    @State private var showingSetup = false
    @State private var chooseAfterSetup = false
    @State private var requestingAccess = false
    @State private var breath: Date?
    @State private var running: FocusWindow?
    @State private var history: [FocusSession] = []
    @State private var error: String?
    @State private var loaded = false
    @AppStorage("focusHistory") private var stored = Data()
    @AppStorage("shieldIndex") private var shieldIndex = 0

    private var authorized: Bool { authorization.authorizationStatus == .approved }
    private var count: Int { selection.applicationTokens.count }
    private var hasSelection: Bool { count > 0 || !selection.categoryTokens.isEmpty || !selection.webDomainTokens.isEmpty }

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
                            Text(timerInterval: running.start...running.end, countsDown: true)
                                .font(.system(size: 62, weight: .light)).monospacedDigit()
                            Text(running.shield == nil ? "Focus timer" : "Distractions paused")
                            Button("End early") { confirmStop = true }
                                .confirmationDialog("End focus and unblock apps?", isPresented: $confirmStop) {
                                    Button("End focus", role: .destructive) { finish(at: Date()) }
                                }
                        } else if let breath {
                            TimelineView(.periodic(from: breath, by: 0.25)) { tick in
                                let elapsed = max(0, tick.date.timeIntervalSince(breath))
                                Image(systemName: "sunrise").font(.largeTitle)
                                    .scaleEffect(reduceMotion ? 1 : 1 + 0.18 * sin(.pi * min(elapsed, 8) / 8))
                                Text(elapsed < 4 ? rhythmText("Inhala", "Breathe in") : rhythmText("Exhala", "Breathe out")).font(.title2)
                            }
                            Button("Cancel") { self.breath = nil }
                        } else {
                            Text(rhythmText("Un momento para ti", "A moment to focus")).font(.system(.title, design: .serif))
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
                            Button(rhythmText("Elegir apps, categorías y sitios", "Choose apps, categories and sites")) { showPicker = true }
                            Text("\(count) apps · \(selection.categoryTokens.count) categories · \(selection.webDomainTokens.count) sites")
                                .font(.footnote).foregroundStyle(.secondary)
                        } else {
                            Button(rhythmText("Permitir Tiempo en pantalla", "Allow Screen Time access")) {
                                requestAccessAndChoose()
                            }.disabled(requestingAccess)
                            Text(rhythmText("Es opcional. Tú eliges qué pausar y cuándo terminar.", "Optional. Choose what to pause during focus. You can end a session at any time."))
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    if authorized {
                        Section("Screen Time today · private on this device") {
                            DeviceActivityReport(.init("Atempo.today"), filter: DeviceActivityFilter(
                                segment: .daily(during: MetricsAggregator.day(containing: Date())), devices: .init([.iPhone])))
                                .frame(height: 52)
                        }
                    }
                    AccountSection(session: account, capture: snapshot).disabled(!loaded)
                }
            }
            .navigationTitle("Atempo")
            .familyActivityPicker(isPresented: $showPicker, selection: $selection)
            .fullScreenCover(isPresented: $showingSetup, onDismiss: {
                guard chooseAfterSetup else { return }
                chooseAfterSetup = false
                requestAccessAndChoose()
            }) {
                RhythmSetup(initial: FocusRhythm(minutes: minutes, daily: dailyFocusMinutes, guided: guidedStart,
                                                 activity: authorized && hasSelection),
                            reviewing: rhythmCompleted) { draft in
                    if let draft {
                        minutes = draft.minutes
                        dailyFocusMinutes = draft.daily
                        guidedStart = draft.guided
                        chooseAfterSetup = draft.activity
                        if !draft.activity { selection = FamilyActivitySelection() }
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
                do { try await Task.sleep(for: .seconds(8)) } catch { return }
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
        if authorized { showPicker = true; return }
        requestingAccess = true
        Task { @MainActor in
            defer { requestingAccess = false }
            do {
                try await authorization.requestAuthorization(for: .individual)
                error = nil
                showPicker = true
            } catch {
                self.error = rhythmText("Sin acceso a Tiempo en pantalla. Puedes usar el temporizador sin bloquear apps.",
                                        "Screen Time access unavailable. You can still focus without blocking.")
            }
        }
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
            if let name = window.shield {
                let parts: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
                let schedule = DeviceActivitySchedule(intervalStart: Calendar.current.dateComponents(parts, from: now),
                    intervalEnd: Calendar.current.dateComponents(parts, from: window.end), repeats: false)
                try DeviceActivityCenter().startMonitoring(.init(name), during: schedule)
            }
            running = window
            try save()
            if let name = window.shield {
                let store = ManagedSettingsStore(named: .init(name))
                store.shield.applications = selection.applicationTokens
                store.shield.applicationCategories = .specific(selection.categoryTokens)
                store.shield.webDomains = selection.webDomainTokens
            }
        } catch {
            clear(window)
            running = nil
            self.error = "Couldn’t start focus. Check Screen Time access or try without blocking."
        }
    }

    private func clear(_ window: FocusWindow) {
        guard let name = window.shield else { return }
        ManagedSettingsStore(named: .init(name)).clearAllSettings()
        DeviceActivityCenter().stopMonitoring([.init(name)])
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
