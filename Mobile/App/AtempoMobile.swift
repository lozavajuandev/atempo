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
    @State private var minutes = 25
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
                                Text(elapsed < 4 ? "Breathe in" : "Breathe out").font(.title2)
                            }
                            Button("Cancel") { self.breath = nil }
                        } else {
                            Text("A moment to focus").font(.system(.title, design: .serif))
                            Picker("Minutes", selection: $minutes) {
                                ForEach([20, 25, 45, 60], id: \.self) { Text("\($0) min").tag($0) }
                            }.pickerStyle(.segmented)
                            Button(hasSelection && authorized ? "Breathe and block" : "Breathe and focus") {
                                error = nil
                                breath = Date()
                            }.buttonStyle(.borderedProminent).disabled(!loaded)
                            Text("One slow breath, then your timer begins.").font(.footnote).foregroundStyle(.secondary)
                        }
                    }.multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.vertical, 20)
                }.listRowBackground(Color.clear)
                if let error { Text(error).foregroundStyle(.red) }
                if running == nil && breath == nil {
                    Section("Distractions") {
                        if authorized {
                            Button("Choose apps, categories and sites") { showPicker = true }
                            Text("\(count) apps · \(selection.categoryTokens.count) categories · \(selection.webDomainTokens.count) sites")
                                .font(.footnote).foregroundStyle(.secondary)
                        } else {
                            Button("Allow Screen Time access") {
                                Task {
                                    do { try await authorization.requestAuthorization(for: .individual); error = nil }
                                    catch { self.error = "Access unavailable. You can still focus without blocking." }
                                }
                            }
                            Text("Optional. Choose what to pause during focus. You can end a session at any time.")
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
            .onAppear(perform: load)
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
