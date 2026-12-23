import Foundation
import AtempoCore

struct Preferences: Codable {
    var schemaVersion = 2
    var timer = TimerConfiguration()
    var idleMinutes = 5
    var appearance = Appearance.system
    var showInDock = true
    var desktopWidget = DesktopWidgetSize.off
    var soundEnabled = false
    var trackingEnabled = false
    var onboardingCompleted = false
    var dailyFocusMinutes = 0
    var dailyFocusChanged: Date?
    var dailyGoal: DailyGoal {
        get { DailyGoal(minutes: dailyFocusMinutes, changed: dailyFocusChanged) }
        set { dailyFocusMinutes = newValue.minutes; dailyFocusChanged = newValue.changed }
    }
    var guidedStart = false
    var taskEnabled = false
    /// What the person wrote for the current session. It stays in these local settings.
    var task = ""
    var rest = RestPlan()
    var blocking = BlockList()
    var sites = SiteBlockList()
    var rhythm: FocusRhythm {
        var aids: Set<FocusAid> = []
        if taskEnabled { aids.insert(.task) }
        if blocking.enabled { aids.insert(.apps) }
        if guidedStart { aids.insert(.calm) }
        if trackingEnabled { aids.insert(.usage) }
        return FocusRhythm(minutes: Int(timerConfiguration.focus / 60), rest: Int(timerConfiguration.shortBreak / 60),
                           daily: dailyFocusMinutes, aids: aids, blocked: blocking.apps)
    }

    /// A quick choice beside the timer. Saved profiles keep their own length.
    mutating func setFocus(minutes: Int) {
        guard minutes != rhythm.minutes else { return }
        timer.focus = Double(minutes * 60)
        selectedProfileID = nil
    }

    /// Breaks and cycles changed beside the timer. Saved profiles keep theirs.
    mutating func setRhythm(_ configuration: TimerConfiguration) {
        guard configuration != timerConfiguration else { return }
        timer = configuration
        selectedProfileID = nil
    }

    mutating func completeSetup(_ draft: FocusRhythm?) {
        onboardingCompleted = true
        guard let draft else { return }
        // Keep a selected profile and its history intact when only privacy or daily time changed.
        if draft.minutes != rhythm.minutes || draft.rest != rhythm.rest {
            timer.focus = Double(draft.minutes * 60)
            timer.shortBreak = Double(draft.rest * 60)
            selectedProfileID = nil
        }
        trackingEnabled = draft.aids.contains(.usage)
        // Turning the choice off keeps the list, so it is there when the person comes back to it.
        blocking = BlockList(enabled: draft.aids.contains(.apps), apps: draft.blocked)
        guidedStart = draft.aids.contains(.calm)
        taskEnabled = draft.aids.contains(.task)
        if !taskEnabled { task = "" }
        dailyGoal = dailyGoal.changing(to: draft.daily, at: Date())
    }
    var enabledBrowsers: Set<String> = []
    var rules: [TrackingRule] = []
    var profiles: [FocusProfile] = []
    var selectedProfileID: UUID?
    var selectedProfile: FocusProfile? { profiles.first { $0.id == selectedProfileID } }
    var timerConfiguration: TimerConfiguration { selectedProfile?.timer ?? timer }
    static let key = "Atempo.preferences.v1"
    init() {}
    /// The lengths last chosen beside the button to leave.
    var lunchMinutes = 60
    var afkMinutes = 15
    var work = WorkSchedule()
    /// The start of the hours someone said they were not working, so nobody asks twice.
    var workSkipped: Date?
    private enum CodingKeys: String, CodingKey {
        case schemaVersion, timer, idleMinutes, soundEnabled, trackingEnabled, onboardingCompleted, enabledBrowsers, rules
        case profiles, selectedProfileID, showInDock, desktopWidget, appearance, dailyFocusMinutes, dailyFocusChanged
        case guidedStart, taskEnabled, task, rest, lunchMinutes, afkMinutes, work, workSkipped, blocking, sites
    }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let version = try values.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        guard (1...2).contains(version) else {
            throw DecodingError.dataCorruptedError(forKey: .schemaVersion, in: values, debugDescription: "Unsupported settings version \(version).")
        }
        timer = try values.decodeIfPresent(TimerConfiguration.self, forKey: .timer) ?? TimerConfiguration()
        idleMinutes = try values.decodeIfPresent(Int.self, forKey: .idleMinutes) ?? 5
        appearance = try values.decodeIfPresent(Appearance.self, forKey: .appearance) ?? .system
        showInDock = try values.decodeIfPresent(Bool.self, forKey: .showInDock) ?? true
        desktopWidget = try values.decodeIfPresent(DesktopWidgetSize.self, forKey: .desktopWidget) ?? .off
        soundEnabled = try values.decodeIfPresent(Bool.self, forKey: .soundEnabled) ?? false
        trackingEnabled = try values.decodeIfPresent(Bool.self, forKey: .trackingEnabled) ?? false
        onboardingCompleted = try values.decodeIfPresent(Bool.self, forKey: .onboardingCompleted) ?? false
        dailyFocusMinutes = try values.decodeIfPresent(Int.self, forKey: .dailyFocusMinutes) ?? 0
        dailyFocusChanged = try values.decodeIfPresent(Date.self, forKey: .dailyFocusChanged)
        guidedStart = try values.decodeIfPresent(Bool.self, forKey: .guidedStart) ?? false
        taskEnabled = try values.decodeIfPresent(Bool.self, forKey: .taskEnabled) ?? false
        task = try values.decodeIfPresent(String.self, forKey: .task) ?? ""
        rest = try values.decodeIfPresent(RestPlan.self, forKey: .rest) ?? RestPlan()
        lunchMinutes = try values.decodeIfPresent(Int.self, forKey: .lunchMinutes) ?? 60
        afkMinutes = try values.decodeIfPresent(Int.self, forKey: .afkMinutes) ?? 15
        work = try values.decodeIfPresent(WorkSchedule.self, forKey: .work) ?? WorkSchedule()
        workSkipped = try values.decodeIfPresent(Date.self, forKey: .workSkipped)
        blocking = try values.decodeIfPresent(BlockList.self, forKey: .blocking) ?? BlockList()
        sites = try values.decodeIfPresent(SiteBlockList.self, forKey: .sites) ?? SiteBlockList()
        guard sites.domains.allSatisfy({ SiteBlockList.domain($0) == $0 }) else {
            throw DecodingError.dataCorruptedError(forKey: .sites, in: values, debugDescription: "Invalid website block list.")
        }
        enabledBrowsers = try values.decodeIfPresent(Set<String>.self, forKey: .enabledBrowsers) ?? []
        rules = try values.decodeIfPresent([TrackingRule].self, forKey: .rules) ?? []
        profiles = try values.decodeIfPresent([FocusProfile].self, forKey: .profiles) ?? []
        selectedProfileID = try values.decodeIfPresent(UUID.self, forKey: .selectedProfileID)
        guard DailyGoal.isValid(dailyFocusMinutes), timer.focus.isFinite, timer.focus >= 0, timer.shortBreak.isFinite, timer.shortBreak > 0,
              timer.longBreak.isFinite, timer.longBreak > 0, TimerConfiguration.roundRange.contains(timer.rounds), rest.isValid, Absence.range.contains(lunchMinutes), Absence.range.contains(afkMinutes), work.isValid, (1...30).contains(idleMinutes),
              profiles.allSatisfy(\.isValid), Set(profiles.map(\.id)).count == profiles.count,
              selectedProfileID == nil || selectedProfile != nil else {
            throw DecodingError.dataCorruptedError(forKey: .profiles, in: values, debugDescription: "Invalid focus profiles. Existing settings were not replaced.")
        }
    }
    static func load() throws -> Preferences {
        let legacy = UserDefaults.standard.persistentDomain(forName: "org.focusapp.FocusApp")?["FocusApp.preferences.v1"] as? Data
        guard let data = UserDefaults.standard.data(forKey: key) ?? legacy else { return Preferences() }
        return try JSONDecoder().decode(Preferences.self, from: data)
    }
    func save() throws { UserDefaults.standard.set(try JSONEncoder().encode(self), forKey: Self.key) }
}
