import AppKit
import Combine
import CoreGraphics
import AtempoCore
import ServiceManagement
import UserNotifications

@MainActor final class AppModel: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    #if ATEMPO_DEV
    static let shared = AppModel(development: true)
    #else
    static let shared = AppModel(development: false)
    #endif
    let development: Bool
    @Published var preferences = Preferences() {
        didSet {
            if oldValue.sites != preferences.sites || oldValue.rules != preferences.rules ||
                oldValue.blocking != preferences.blocking { siteGeneration += 1 }
        }
    }
    @Published private(set) var timer = PomodoroEngine() {
        didSet { if oldValue.phase != timer.phase { siteGeneration += 1; devices.syncSoon() } }
    }
    @Published private(set) var activity: [ActivityInterval] = []
    @Published private(set) var sessions: [FocusSession] = []
    @Published private(set) var browserStatus: [String: String] = [:]
    @Published private(set) var trackingStatus = "Tracking paused"
    @Published private(set) var now = Date()
    @Published var errorMessage: String?
    @Published var showOnboarding = false
    @Published var task = ""
    /// When the breath before a session began. The timer has not started yet.
    @Published private(set) var breath: Date?
    /// What the break screen shows. Nil leaves the display alone.
    @Published private(set) var rest: RestStage?
    enum RestStage: Equatable {
        case resting
        /// The break is over and the next session waits for the person.
        case ready
        /// The person is away for lunch. Once its time has passed, the screen asks if they are back.
        case lunch
        /// Back from lunch, with the session where it was.
        case back
        /// A look at the screen from Settings. It never touches the timer.
        case sample(Date)
    }
    /// The session before this break, in case it needs a few more minutes.
    private var focusBeforeRest: FocusSession?
    /// The return time that was already announced, so each one is said once.
    private var calledBack: Date?
    /// When the Mac went to sleep in the middle of a break.
    private var restingSince: Date?
    @Published var destination: Destination? = .today
    @Published var settingsPane: SettingsPane = .focus
    @Published var reportDate = Date() { didSet { reloadHistory() } }
    @Published var reportPeriod: ReportPeriod = .week { didSet { reloadHistory() } }
    @Published private(set) var analytics: AnalyticsReport?
    @Published var notificationStatus = "Not enabled"
    @Published var loginEnabled = false
    let devices: AccountSession
    let sielio: SielioSession
    let preview: Bool
    private var store: HistoryStore?
    private var monitor = ActivityMonitor()
    let browsers = BrowserActivityProvider()
    private var siteGeneration = 0
    @Published private(set) var siteStatus: [SupportedBrowser: SiteStatus] = [:]
    enum SiteStatus { case connected, denied, unavailable }
    private var heartbeat: Timer?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var isSessionActive = true
    private var isSleeping = false
    private var foreground: ActivityIdentity?
    private var capture = BrowserCapture()
    private var queryInFlight = false
    private var deniedBrowsers: Set<String> = []
    private var lastBrowserQuery = Date.distantPast
    private var lastCheckpoint = Date()
    private var collectionFailed = false
    private var pendingSessions: [FocusSession] = []
    private var preferencesLoaded = false
    private var needsRecovery = true
    var storageFailed: Bool { collectionFailed }

    var monotonic: TimeInterval { ProcessInfo.processInfo.systemUptime }
    var timerTitle: String { (timer.session?.kind ?? timer.nextKind).title }
    /// Nil during a session without a limit.
    var remaining: TimeInterval? { timer.remaining(at: monotonic, configuration: preferences.timerConfiguration) }
    /// Counts down to the limit, or up when there is none.
    var timerLabel: String { (remaining.map { ceil($0) } ?? timer.elapsed(at: monotonic)).clock }
    func setFocus(minutes: Int) { changePreferences { $0.setFocus(minutes: minutes) } }
    var menuLabel: String { timer.phase == .ready ? "Sielio Focus" : timerLabel }
    var reportRange: DateInterval {
        ReportWindow(period: reportPeriod, containing: reportDate, now: now).period
    }
    var liveActivity: [ActivityInterval] { ActivityInterval.coalesced(activity + monitor.intervals) }
    var liveSessions: [FocusSession] {
        let current = timer.snapshot(at: now, monotonic: monotonic).session
        return sessions.filter { $0.id != current?.id } + (current.map { [$0] } ?? [])
    }
    func sharedSnapshot(in range: DateInterval) throws -> DeviceMetrics {
        func shared(_ activity: [ActivityInterval], _ sessions: [FocusSession]) -> DeviceMetrics {
            DeviceMetrics(activity: activity, sessions: sessions, rules: preferences.rules, range: range,
                          goal: preferences.dailyGoal, platform: "mac")
        }
        // The Dev app can join an account with its own disposable sessions.
        if development { return shared(liveActivity, liveSessions) }
        guard !preview, let store, !storageFailed else { throw CocoaError(.fileReadUnknown) }
        let current = timer.snapshot(at: now, monotonic: monotonic).session
        let saved = try store.sessions(in: [range]).filter { $0.id != current?.id }
        return shared(try store.activity(in: range) + monitor.intervals, saved + (current.map { [$0] } ?? []))
    }
    var dailyFocus: DailyFocus {
        DailyFocus(sessions: liveSessions, others: devices.others, reference: preferences.dailyFocusMinutes, now: now)
    }
    func setDailyGoal(_ minutes: Int) {
        if changePreferences({ $0.dailyGoal = $0.dailyGoal.changing(to: minutes, at: Date()) }) { devices.syncSoon() }
    }
    private func shareTime() {
        if let goal = devices.sharedGoal, goal.changed > preferences.dailyGoal.changed {
            changePreferences { $0.dailyGoal = goal }
        }
        guard !isSleeping, !collectionFailed else { return }
        let watched = timer.phase == .running || NSApplication.shared.isActive
        devices.keepInSync(every: watched ? 300 : 600, sharedSnapshot)
    }
    func report(in range: DateInterval) -> MetricsReport {
        MetricsAggregator.report(activity: liveActivity, sessions: liveSessions, rules: preferences.rules, range: range)
    }
    var today: MetricsReport { report(in: MetricsAggregator.day(containing: now)) }
    var report: MetricsReport { report(in: reportRange) }
    var knownApps: [ApplicationChoice] {
        var values: [String: ApplicationChoice] = [:]
        for item in liveActivity {
            values[item.identity.bundleID.lowercased()] = ApplicationChoice(id: item.identity.bundleID, name: item.identity.appName)
        }
        for rule in preferences.rules where rule.kind == .app && values[rule.value] == nil {
            values[rule.value] = ApplicationChoice(id: rule.value, name: rule.value)
        }
        return values.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    func showSettings(_ pane: SettingsPane = .focus) { settingsPane = pane; destination = .settings }
    @discardableResult func setRule(kind: TrackingRule.Kind, value: String, category: ActivityCategory, excluded: Bool) -> Bool {
        let rule = TrackingRule(kind: kind, value: value, category: category, excluded: excluded)
        return changePreferences { settings in
            settings.rules.removeAll { $0.kind == kind && $0.value == rule.value }
            settings.rules.append(rule)
        }
    }

    init(development: Bool) {
        self.development = development
        preview = development || ProcessInfo.processInfo.arguments.contains("--preview")
        devices = AccountSession(remembers: !preview)
        sielio = SielioSession(remembers: !preview)
        super.init()
        do {
            if !preview { preferences = try Preferences.load() }
            task = preferences.task
            preferencesLoaded = true
            store = try HistoryStore(inMemory: preview)
            let idle = Self.idleSeconds()
            let cutoff = idle >= Double(preferences.idleMinutes * 60) ? Date().addingTimeInterval(-idle) : nil
            timer = PomodoroEngine(snapshot: try store?.recover(idleCutoff: cutoff))
            needsRecovery = false
            showOnboarding = !preferences.onboardingCompleted && !preview
            if development {
                resetDevelopment()
                installObservers()
            } else if preview { loadPreview(); refreshAnalytics() }
            else {
                reloadHistory()
                startPlatformServices()
            }
        } catch { failStorage(error) }
        heartbeat = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.pulse() }
        }
    }
    /// Discard only the running development copy. The real app never enters this path.
    func resetDevelopment(samples: Bool = false) {
        guard development else { return }
        siteStatus.removeAll()
        deniedBrowsers.removeAll()
        let appearance = preferences.appearance
        preferences = Preferences()
        preferences.appearance = appearance
        timer = PomodoroEngine()
        breath = nil
        rest = nil
        task = ""
        activity = []
        sessions = []
        pendingSessions = []
        now = Date()
        reportDate = now
        destination = .today
        settingsPane = .focus
        trackingStatus = "Dev · Tracking disabled"
        if samples { loadPreview() }
        refreshAnalytics()
        showOnboarding = !samples
    }

    private func startPlatformServices() {
        loginEnabled = SMAppService.mainApp.status == .enabled
        installObservers()
        updateForeground()
        UNUserNotificationCenter.current().delegate = self
        updateNotificationStatus()
    }
    private func installObservers() {
        let center = NSWorkspace.shared.notificationCenter
        observe(center, NSWorkspace.didActivateApplicationNotification) { $0.siteGeneration += 1; $0.updateForeground() }
        observe(center, NSWorkspace.willSleepNotification) { model in model.suspend(sleep: true) }
        observe(center, NSWorkspace.screensDidSleepNotification) { model in model.suspend(sleep: true) }
        observe(center, NSWorkspace.didWakeNotification) { $0.wake() }
        observe(center, NSWorkspace.screensDidWakeNotification) { $0.wake() }
        observe(center, NSWorkspace.sessionDidResignActiveNotification) { model in model.isSessionActive = false; model.suspend(sleep: false) }
        observe(center, NSWorkspace.sessionDidBecomeActiveNotification) { model in model.isSessionActive = true; model.wake() }
    }
    private func observe(_ center: NotificationCenter, _ name: Notification.Name, action: @escaping @MainActor (AppModel) -> Void) {
        workspaceObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in if let self { action(self) } }
        })
    }
    private func updateForeground() {
        guard !preview else { return }
        let app = NSWorkspace.shared.frontmostApplication
        let next = app.flatMap { app in app.bundleIdentifier.map { ActivityIdentity(bundleID: $0, appName: app.localizedName ?? $0) } }
        foreground = next
        sampleActivity()
    }
    private func pulse() {
        now = Date()
        if let finished = timer.tick(at: now, monotonic: monotonic) { complete(finished) }
        closeSample(at: now)
        watchLunch(at: now)
        if preview && !development { return }
        shareTime()
        sampleActivity()
        queryBrowserIfNeeded()
        if development { return }
        if now.timeIntervalSince(lastCheckpoint) >= 15 { checkpoint() }
        objectWillChange.send()
    }
    private static func idleSeconds() -> TimeInterval {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: UInt32.max)!)
    }
    private func sampleActivity() {
        guard !preview else { return }
        let active = !isSleeping && isSessionActive && !collectionFailed
        let available = preferences.trackingEnabled && active
        let idle = Self.idleSeconds()
        let previous = capture.browser
        // A nonactivating pause panel leaves the browser in front. Do not charge
        // time spent breathing to a tab the person cannot see.
        let visible = AppBlocker.shared.siteBrowser == nil && rest == nil && timer.lunch == nil ? foreground : nil
        capture.update(foreground: visible, preferences: preferences,
                       active: active && idle < Double(preferences.idleMinutes * 60))
        if capture.browser != previous { lastBrowserQuery = .distantPast }
        var identity = visible
        identity?.domain = capture.domain
        if let item = identity, RuleResolver.isExcluded(item, rules: preferences.rules) { identity = nil }
        monitor.sample(identity: identity, at: Date(), monotonic: monotonic, idleSeconds: idle,
            idleThreshold: Double(preferences.idleMinutes * 60), available: available)
        trackingStatus = collectionFailed ? "Tracking stopped — storage error" : !preferences.trackingEnabled ? "Tracking paused" :
            isSleeping || !isSessionActive ? "Tracking paused — Mac inactive" : idle >= Double(preferences.idleMinutes * 60) ? "Idle — time excluded" :
            AppBlocker.shared.siteBrowser != nil ? "Website paused" : timer.lunch != nil ? "At lunch" : rest != nil ? "On a break" :
            identity == nil ? "Excluded activity" : "Tracking \(identity?.domain ?? identity?.appName ?? "activity")"
    }
    private var siteCheck: SiteCheck? {
        guard (!preview || development), !isSleeping, isSessionActive, !collectionFailed,
              preferences.sites.enabled, timer.phase == .running, remaining ?? 1 > 0,
              AppBlocker.shared.covered == nil, Self.idleSeconds() < Double(preferences.idleMinutes * 60) else { return nil }
        return SiteCheck(front: NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
                         preferences: preferences, timer: timer, generation: siteGeneration)
    }

    private func queryBrowserIfNeeded() {
        guard !queryInFlight else { return }
        let check = siteCheck
        guard let browser = check?.browser ?? capture.browser,
              now.timeIntervalSince(lastBrowserQuery) >= (check == nil ? 2 : 0.8),
              !deniedBrowsers.contains(browser.rawValue) else { return }
        let id = browser.rawValue
        // Never promote a blocking-only request to tracking, even if consent changes in flight.
        let generation = capture.browser == browser ? capture.generation : nil
        queryInFlight = true; lastBrowserQuery = now
        browsers.query(browser) { [weak self] result in
            Task { @MainActor in
                guard let self else { return }
                self.queryInFlight = false
                self.updateForeground()
                let canBlock = check != nil && check == self.siteCheck
                let canTrack = generation.map { self.capture.accept(result.domain, generation: $0) } ?? false
                guard canBlock || canTrack else { return }
                if result.denied {
                    self.deniedBrowsers.insert(id)
                    self.siteStatus[browser] = .denied
                }
                if canTrack {
                    self.browserStatus[id] = result.status
                    self.sampleActivity()
                }
                guard canBlock else { return }
                self.siteStatus[browser] = result.denied ? .denied : result.unavailable ? .unavailable : .connected
                if let host = result.domain, let rule = self.preferences.sites.match(host) {
                    AppBlocker.shared.showSite(rule, in: browser)
                    self.sampleActivity()
                }
            }
        }
    }

    func enableBrowser(_ browser: SupportedBrowser, enabled: Bool) {
        guard changePreferences({ p in
            if enabled { p.enabledBrowsers.insert(browser.rawValue) } else { p.enabledBrowsers.remove(browser.rawValue) }
        }) else { return }
        deniedBrowsers.remove(browser.rawValue)
        browserStatus[browser.rawValue] = enabled ? "Waiting for browser to be foreground" : "Disabled — app time only"
        lastBrowserQuery = .distantPast
        queryBrowserIfNeeded()
    }
    func retryBrowser(_ browser: SupportedBrowser) {
        siteStatus[browser] = nil
        deniedBrowsers.remove(browser.rawValue); lastBrowserQuery = .distantPast
        if preferences.enabledBrowsers.contains(browser.rawValue) {
            browserStatus[browser.rawValue] = "Open \(browser.name) to retry"
        }
        queryBrowserIfNeeded()
    }
    @discardableResult func changePreferences(_ change: (inout Preferences) -> Void) -> Bool {
        guard preferencesLoaded else {
            errorMessage = "Settings could not be read. Retry storage before changing settings; the existing file has been preserved."
            return false
        }
        if !preview { sampleActivity(); checkpoint() }
        var updated = preferences
        change(&updated)
        if !preview {
            do { try updated.save() } catch { errorMessage = "Settings could not be saved. \(error.localizedDescription)"; return false }
        }
        let presentationChanged = preferences.appearance != updated.appearance ||
            preferences.showInDock != updated.showInDock ||
            preferences.desktopWidget != updated.desktopWidget
        preferences = updated
        if presentationChanged { DesktopPresentation.shared.apply(self) }
        DesktopPresentation.shared.syncWidget(self)
        refreshAnalytics()
        if !preview {
            sampleActivity()
        }
        return true
    }
    func finishOnboarding(_ draft: FocusRhythm?) -> Bool {
        if draft == nil && preferences.onboardingCompleted {
            showOnboarding = false
            return true
        }
        guard changePreferences({ $0.completeSetup(draft) }) else { return false }
        devices.syncSoon()
        if !preferences.taskEnabled { task = "" }
        showOnboarding = false
        return true
    }
    func start() { comeBack(); begin(timer.nextKind) }
    func startFocus() { comeBack(); begin(.focus) }
    func cancelBreath() { breath = nil }
    /// Starting again during the breath skips the rest of it.
    private func begin(_ kind: SessionKind) {
        guard timer.phase == .ready else { return }
        if kind == .focus && preferences.guidedStart && breath == nil {
            let started = Date()
            breath = started
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(BreathGuide.session.duration))
                if let self, self.breath == started { self.begin(.focus) }
            }
            return
        }
        breath = nil
        if kind == .focus && preferences.taskEnabled {
            task = String(task.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
            if task != preferences.task { changePreferences { $0.task = task } }
        }
        timer.start(kind: kind, configuration: preferences.timerConfiguration, at: Date(), monotonic: monotonic, profile: preferences.selectedProfile)
        rest = kind != .focus && preferences.rest.style == .screen ? .resting : nil
        checkpoint()
    }

    // MARK: Breaks

    /// Seconds until the screen is covered, once it is time to say so.
    var restWarning: TimeInterval? { preferences.rest.warning(for: timer, at: monotonic) }
    var canPostponeRest: Bool { rest == .resting && focusBeforeRest?.isOpen == false }
    func extendFocus(minutes: Int) { timer.extend(by: Double(minutes * 60)); checkpoint() }
    func restNow() { if let finished = timer.wrapUp(at: Date(), monotonic: monotonic) { complete(finished) } }
    /// Goes straight to the next session, with its breath when there is one.
    func skipRest() {
        guard rest == .resting else { rest = nil; return }
        if let finished = timer.end(at: Date(), monotonic: monotonic) { complete(finished, notifying: false, following: false) }
        rest = .ready
        begin(.focus)
    }
    func postponeRest(minutes: Int) {
        guard canPostponeRest, let focus = focusBeforeRest,
              let interrupted = timer.postpone(to: focus, by: Double(minutes * 60), at: Date(), monotonic: monotonic) else { return }
        rest = nil
        sessions.removeAll { $0.id == focus.id }
        sessions.append(interrupted)
        pendingSessions.append(interrupted)
        checkpoint()
    }
    /// The break goes on in the menu bar, or the next session waits there.
    func hideRest() {
        // Past its time, leaving the screen means the person is back.
        if rest == .lunch, timer.lunch?.isOver(at: Date()) == true { comeBack() }
        breath = nil; rest = nil
    }

    // MARK: Lunch

    /// Focus waits where it is, and nothing is recorded or started until the person is back.
    func leaveForLunch() {
        guard timer.lunch == nil else { return }
        breath = nil
        if let ended = timer.leave(for: Double(preferences.lunchMinutes * 60), at: Date(), monotonic: monotonic) {
            complete(ended, notifying: false, following: false)
        }
        rest = preferences.rest.style == .screen ? .lunch : nil
        sampleActivity(); checkpoint()
    }
    func extendLunch(minutes: Int) { timer.extendLunch(by: Double(minutes * 60), at: Date()); checkpoint() }
    func comeBack() {
        guard timer.comeBack(at: Date(), configuration: preferences.timerConfiguration) != nil else { return }
        rest = rest == .lunch ? .back : nil
        sampleActivity(); checkpoint()
    }
    /// From lunch to the session that was waiting, or to a new one.
    func goOn() { if timer.phase == .paused { resume() } else { startFocus() } }
    /// Says once that it is time. A lunch nobody came back from ends by itself.
    func watchLunch(at date: Date) {
        guard let lunch = timer.lunch else { return }
        if lunch.isForgotten(at: date) { comeBack(); rest = nil; return }
        guard lunch.isOver(at: date), calledBack != lunch.back else { return }
        calledBack = lunch.back
        guard !preview else { return }
        if rest == .lunch {
            if preferences.soundEnabled { NSSound(named: "Glass")?.play() }
            return
        }
        let content = UNMutableNotificationContent()
        content.title = rhythmText("¿Ya volviste del almuerzo?", "Back from lunch?")
        content.body = timer.phase == .paused ? rhythmText("Tu sesión te espera donde la dejaste.", "Your session is waiting where you left it.")
            : rhythmText("Empieza cuando quieras.", "Start whenever you like.")
        if preferences.soundEnabled { content.sound = .default }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "lunch", content: content, trigger: nil)) { _ in }
    }
    #if ATEMPO_DEV
    /// The warning, the break and the way back in under two minutes.
    func rehearseRest() {
        end(following: false)
        breath = nil
        timer.start(kind: .focus, configuration: TimerConfiguration(focus: 15, shortBreak: 60), at: Date(), monotonic: monotonic)
        changePreferences { $0.timer.shortBreak = 60; $0.selectedProfileID = nil; $0.rest = RestPlan(notice: 10) }
    }
    #endif
    func showRestSample() { if rest == nil { rest = .sample(Date()) } }
    /// A sample gives the screen back when its minute is over, like any break.
    func closeSample(at date: Date) {
        if case .sample(let began) = rest, date.timeIntervalSince(began) >= preferences.timerConfiguration.shortBreak { rest = nil }
    }
    /// Focus leads to its break and a break to the next focus, without a trip to the window.
    private func follow(_ session: FocusSession) {
        let plan = preferences.rest, present = !isSleeping && isSessionActive
        if session.kind == .focus {
            focusBeforeRest = session
            if plan.style != .manual && present { begin(timer.nextKind) }
        } else {
            let continues = plan.continues && present
            rest = plan.style == .screen && (!continues || preferences.guidedStart) ? .ready : nil
            if continues { begin(.focus) }
        }
    }
    @discardableResult func saveProfile(_ profile: FocusProfile) -> Bool {
        var value = profile
        value.name = value.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.isValid else { errorMessage = "Use a profile name of 1–40 characters and valid timer durations."; return false }
        return changePreferences { settings in
            if let index = settings.profiles.firstIndex(where: { $0.id == value.id }) { settings.profiles[index] = value }
            else { settings.profiles.append(value) }
        }
    }
    func deleteProfile(_ id: UUID) {
        changePreferences { settings in
            settings.profiles.removeAll { $0.id == id }
            if settings.selectedProfileID == id { settings.selectedProfileID = nil }
        }
    }
    func pause() {
        hold()
        if timer.phase == .paused && rest == .resting { rest = nil }
    }
    private func hold() {
        if let finished = timer.pause(at: Date(), monotonic: monotonic) { complete(finished) }
        else { checkpoint() }
    }
    func resume() {
        comeBack()
        timer.resume(at: Date(), monotonic: monotonic)
        if timer.phase == .running { rest = timer.session?.kind != .focus && preferences.rest.style == .screen ? .resting : nil }
        checkpoint()
    }
    func end(following: Bool = true) {
        if let finished = timer.end(at: Date(), monotonic: monotonic) { complete(finished, notifying: false, following: following) }
        if !following { rest = nil }
    }
    private func complete(_ session: FocusSession, notifying: Bool = true, following: Bool = true) {
        sessions.removeAll { $0.id == session.id }; sessions.append(session)
        pendingSessions.append(session)
        checkpoint(finished: session)
        if following { if session.completed { follow(session) } else { rest = nil } }
        guard notifying, session.completed, !preview else { return }
        // The break screen already says it. A sound still reaches someone looking away.
        if rest != nil || preferences.rest.style == .screen && timer.phase == .running {
            if preferences.soundEnabled { NSSound(named: "Glass")?.play() }
            return
        }
        let content = UNMutableNotificationContent()
        content.title = "\(session.kind.title) complete"
        content.body = timer.phase == .running ? "\(timerTitle) started" + (remaining.map { ", \($0.durationLabel)." } ?? ".")
            : "Ready for \(timer.nextKind.title.lowercased())? Start it when you're ready."
        if preferences.soundEnabled { content.sound = .default }
        let request = UNNotificationRequest(identifier: session.id.uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { _ in /* Denied notifications do not prevent the timer from working. */ }
    }
    private func suspend(sleep: Bool) {
        monitor.stop(at: Date(), monotonic: monotonic)
        if sleep { isSleeping = true }
        breath = nil
        if timer.phase == .running, timer.session?.kind != .focus { restingSince = Date() }
        hold(); checkpoint(finalize: true); capture.invalidate()
    }
    private func wake() {
        isSleeping = false; capture.invalidate()
        if isSessionActive, let since = restingSince {
            restingSince = nil
            if let finished = timer.creditRest(since: since, at: Date(), monotonic: monotonic) { complete(finished) } else { checkpoint() }
        }
        updateForeground()
    }
    func checkpoint(finished: FocusSession? = nil, finalize: Bool = false) {
        DesktopPresentation.shared.syncWidget(self)
        if preview { refreshAnalytics(); return }
        guard !preview, let store, !collectionFailed else { return }
        var staged = monitor
        let final = staged.drain(before: finalize ? .distantFuture : Date().addingTimeInterval(-Double(preferences.idleMinutes * 60)))
        do {
            try store.checkpoint(final: final, provisional: staged.intervals,
                snapshot: timer.snapshot(at: Date(), monotonic: monotonic), finished: pendingSessions)
            monitor = staged; pendingSessions.removeAll(); lastCheckpoint = Date(); reloadHistory()
        } catch { failStorage(error) }
    }
    func reloadHistory() {
        if preview { refreshAnalytics(); return }
        guard let store, !collectionFailed else { return }
        let today = MetricsAggregator.day(containing: Date())
        let window = ReportWindow(period: reportPeriod, containing: reportDate, now: now)
        let ranges = MetricsAggregator.union([today, window.current, window.previous].map { TimeSpan(start: $0.start, end: $0.end) })
            .map { DateInterval(start: $0.start, end: $0.end) }
        do {
            activity = try ranges.flatMap { try store.activity(in: $0) }.reduce(into: [UUID: ActivityInterval]()) { $0[$1.id] = $1 }.values.sorted { $0.span.start < $1.span.start }
            sessions = try store.sessions(in: ranges)
            refreshAnalytics()
        }
        catch { failStorage(error) }
    }
    private func refreshAnalytics() {
        analytics = AnalyticsAggregator.report(activity: liveActivity, sessions: liveSessions, rules: preferences.rules,
            window: ReportWindow(period: reportPeriod, containing: reportDate, now: now))
    }
    private func failStorage(_ error: Error) {
        collectionFailed = true
        capture.invalidate()
        monitor.stop(at: Date(), monotonic: monotonic)
        trackingStatus = "Tracking stopped — storage error"
        errorMessage = "Local history is unavailable. Tracking has stopped to protect your data. \(error.localizedDescription)"
    }
    func retryStorage() {
        guard !preview else { return }
        do {
            if !preferencesLoaded { preferences = try Preferences.load(); preferencesLoaded = true }
            if store == nil { store = try HistoryStore() }
            if needsRecovery {
                let idle = Self.idleSeconds()
                let cutoff = idle >= Double(preferences.idleMinutes * 60) ? Date().addingTimeInterval(-idle) : nil
                timer = PomodoroEngine(snapshot: try store?.recover(idleCutoff: cutoff))
                needsRecovery = false
                showOnboarding = !preferences.onboardingCompleted
                startPlatformServices()
            }
            collectionFailed = false
            DesktopPresentation.shared.apply(self)
            checkpoint()
            guard !collectionFailed else { return }
            errorMessage = nil; updateForeground()
        } catch { failStorage(error) }
    }
    func requestNotifications() {
        guard !preview else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { [weak self] _, error in
            Task { @MainActor in
                if let error { self?.errorMessage = "Notifications could not be enabled. \(error.localizedDescription)" }
                self?.updateNotificationStatus()
            }
        }
    }
    private func updateNotificationStatus() {
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            Task { @MainActor in self?.notificationStatus = settings.authorizationStatus == .authorized ? "Enabled" :
                settings.authorizationStatus == .denied ? "Denied — enable in System Settings" : "Not enabled" }
        }
    }
    func setLaunchAtLogin(_ enabled: Bool) {
        guard !preview else { return }
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginEnabled = SMAppService.mainApp.status == .enabled
            if SMAppService.mainApp.status == .requiresApproval { errorMessage = "Approve Sielio Focus in System Settings → General → Login Items." }
        } catch { errorMessage = "Launch at login could not be changed. \(error.localizedDescription)" }
    }
    func exportHistory() {
        let panel = NSOpenPanel(); panel.canChooseFiles = false; panel.canChooseDirectories = true
        panel.canCreateDirectories = true; panel.prompt = "Export here"; panel.message = "Choose a folder for activity and session CSV files."
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        do {
            checkpoint()
            guard let store, !collectionFailed else { throw CocoaError(.fileReadUnknown) }
            let activity = preview ? liveActivity : try store.activity(includeProvisional: true)
            let sessions = preview ? liveSessions : try store.sessions()
            let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
            try CSVExporter.activity(activity, rules: preferences.rules).write(to: folder.appendingPathComponent("focus-activity-\(stamp).csv"), atomically: true, encoding: .utf8)
            try CSVExporter.sessions(sessions).write(to: folder.appendingPathComponent("focus-sessions-\(stamp).csv"), atomically: true, encoding: .utf8)
        } catch { errorMessage = "Export failed. \(error.localizedDescription)" }
    }
    func deleteHistory(in range: DateInterval?) {
        guard let store, !preview else { return }
        end(following: false); monitor.stop(at: Date(), monotonic: monotonic); checkpoint(finalize: true)
        guard !collectionFailed else { return }
        do {
            try store.deleteHistory(in: range)
            timer = PomodoroEngine(); monitor.reset(); reloadHistory(); sampleActivity()
            DesktopPresentation.shared.syncWidget(self)
        } catch { failStorage(error) }
    }
    func shutdown() { if !preview { monitor.stop(at: Date(), monotonic: monotonic); hold(); checkpoint(finalize: true) } }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
    private func loadPreview() {
        preferences.onboardingCompleted = true
        preferences.profiles = [FocusProfile(id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!, name: "Deep work"),
            FocusProfile(id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!, name: "Learning", timer: TimerConfiguration(focus: 45 * 60))]
        preferences.selectedProfileID = preferences.profiles[0].id
        let start = Calendar.current.startOfDay(for: now).addingTimeInterval(9 * 3600)
        let identities = [ActivityIdentity(bundleID: "com.apple.dt.Xcode", appName: "Xcode"),
            ActivityIdentity(bundleID: SupportedBrowser.dia.rawValue, appName: "Dia", domain: "developer.apple.com"),
            ActivityIdentity(bundleID: "com.tinyspeck.slackmacgap", appName: "Slack")]
        for day in 0..<60 {
            for index in 0..<6 {
                let a = Calendar.current.date(byAdding: .day, value: -day, to: start)!.addingTimeInterval(Double(index * 2100))
                activity.append(ActivityInterval(identity: identities[index % 3], span: TimeSpan(start: a, end: a.addingTimeInterval(1500))))
                var sessionProfile = index % 3 == 2 ? nil : preferences.profiles[index % 2]
                // Sample historical sessions used 25-minute presets, before the Learning preset was edited.
                sessionProfile?.timer.focus = 1500
                sessions.append(FocusSession(kind: .focus, startedAt: a, plannedDuration: 1500,
                    segments: [TimeSpan(start: a, end: a.addingTimeInterval(1500))], endedAt: a.addingTimeInterval(1500), completed: true,
                    profile: sessionProfile))
            }
        }
        preferences.rules = [TrackingRule(kind: .app, value: identities[0].bundleID, category: .work),
            TrackingRule(kind: .domain, value: "developer.apple.com", category: .learning),
            TrackingRule(kind: .app, value: identities[2].bundleID, category: .communication)]
        trackingStatus = "Preview — sample data, tracking disabled"
    }
}
