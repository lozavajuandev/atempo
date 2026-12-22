import XCTest
import AtempoCore
@testable import Atempo

final class RhythmTests: XCTestCase {
    func testSkippingAndReopeningDoNotEnableTracking() throws {
        var preferences = try JSONDecoder().decode(Preferences.self, from: Data("{}".utf8))
        XCTAssertEqual(preferences.rhythm, FocusRhythm())
        preferences.completeSetup(nil)
        XCTAssertTrue(preferences.onboardingCompleted)
        XCTAssertFalse(preferences.trackingEnabled)
        XCTAssertEqual(preferences.dailyFocusMinutes, 0)
        var draft = preferences.rhythm
        draft.minutes = 45
        draft.rest = 10
        draft.daily = 90
        draft.aids = [.task, .calm]
        XCTAssertEqual(preferences.timer.focus, 1500)
        preferences.completeSetup(draft)
        let restored = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(preferences))
        XCTAssertEqual(restored.rhythm, draft)
        XCTAssertEqual(restored.timer.shortBreak, 600)
        XCTAssertFalse(restored.trackingEnabled)
        XCTAssertTrue(restored.guidedStart)
        XCTAssertTrue(restored.taskEnabled)
    }

    func testChoicesShapeTheGuide() {
        XCTAssertEqual(SetupStep.route(for: []), [.welcome, .aids, .session, .day, .review])
        XCTAssertEqual(SetupStep.route(for: [.calm]), [.welcome, .aids, .day, .review])
        XCTAssertEqual(SetupStep.route(for: [.task, .apps]), [.welcome, .aids, .apps, .day, .review])
        XCTAssertEqual(SetupStep.route(for: [.usage]), [.welcome, .aids, .day, .privacy, .review])
        XCTAssertEqual(SetupStep.route(for: Set(FocusAid.allCases)), SetupStep.allCases)
    }

    func testTurningChoicesOffClearsWhatTheyEnabled() {
        var preferences = Preferences()
        preferences.completeSetup(FocusRhythm(aids: [.task, .apps, .calm, .usage]))
        preferences.task = "Chapter one"
        XCTAssertEqual(preferences.rhythm.aids, [.task, .apps, .calm, .usage])
        preferences.completeSetup(FocusRhythm(aids: [.apps]))
        XCTAssertEqual(preferences.rhythm.aids, [.apps])
        XCTAssertFalse(preferences.trackingEnabled)
        XCTAssertEqual(preferences.task, "")
    }

    func testBlockingIsSeparateFromTrackingAndKeepsItsListWhenTurnedOff() throws {
        let chat = BlockedApp(id: "com.example.chat", name: "Chat")
        var preferences = Preferences()
        XCTAssertFalse(preferences.blocking.enabled)
        preferences.completeSetup(FocusRhythm(aids: [.apps], blocked: [chat]))
        XCTAssertFalse(preferences.trackingEnabled)
        var restored = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(preferences))
        XCTAssertEqual(restored.blocking, BlockList(enabled: true, apps: [chat]))
        var draft = restored.rhythm
        XCTAssertEqual(draft.blocked, [chat])
        draft.aids.remove(.apps)
        restored.completeSetup(draft)
        XCTAssertEqual(restored.blocking, BlockList(enabled: false, apps: [chat]))
    }

    func testReviewDoesNotRewriteProfilesOrBrowserConsent() {
        var preferences = Preferences()
        let profile = FocusProfile(name: "Practice", timer: TimerConfiguration(focus: 1800))
        preferences.profiles = [profile]
        preferences.selectedProfileID = profile.id
        preferences.enabledBrowsers = ["browser"]
        var draft = preferences.rhythm
        draft.aids = [.usage]
        draft.daily = 60
        preferences.completeSetup(draft)
        XCTAssertEqual(preferences.selectedProfile, profile)
        XCTAssertTrue(preferences.trackingEnabled)
        draft.minutes = 20
        preferences.completeSetup(draft)
        XCTAssertNil(preferences.selectedProfileID)
        XCTAssertEqual(preferences.timer.focus, 1200)
        XCTAssertEqual(preferences.profiles, [profile])
        XCTAssertEqual(preferences.enabledBrowsers, ["browser"])
    }

    func testDailyGuideClipsAtMidnightAndNowAndIgnoresBreaks() {
        let calendar = Calendar(identifier: .gregorian)
        let start = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_730_000_000))
        let now = start.addingTimeInterval(3600)
        let spans = [TimeSpan(start: start.addingTimeInterval(-120), end: start.addingTimeInterval(600)),
                     TimeSpan(start: start.addingTimeInterval(2400), end: now.addingTimeInterval(120))]
        let focus = FocusSession(kind: .focus, startedAt: start, plannedDuration: 2700, segments: spans)
        let rest = FocusSession(kind: .shortBreak, startedAt: start, plannedDuration: 300,
                                segments: [TimeSpan(start: start, end: now)])
        let open = DailyFocus(sessions: [focus], reference: 0, now: now, calendar: calendar)
        XCTAssertEqual(open.minutes, 30)
        XCTAssertFalse(open.reached)
        let total = DailyFocus(sessions: [focus, rest, focus], reference: 30, now: now, calendar: calendar)
        XCTAssertEqual(total.minutes, 30)
        XCTAssertTrue(total.reached)
        XCTAssertEqual(DailyFocus(sessions: [focus], reference: 60, now: now, calendar: calendar).reached, false)
    }

    func testLongerDaysAreSavedAndOldGoalsKeepWorking() throws {
        var preferences = try JSONDecoder().decode(Preferences.self, from: Data(#"{"dailyFocusMinutes":120}"#.utf8))
        XCTAssertEqual(preferences.dailyGoal, DailyGoal(minutes: 120))
        var draft = preferences.rhythm
        preferences.completeSetup(draft)
        XCTAssertNil(preferences.dailyFocusChanged.flatMap { $0.timeIntervalSince1970 > 1 ? $0 : nil }, "Reviewing without a change is not a new choice")
        draft.daily = 600
        preferences.completeSetup(draft)
        let restored = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(preferences))
        XCTAssertEqual(restored.dailyFocusMinutes, 600)
        XCTAssertEqual(restored.dailyGoal, preferences.dailyGoal)
        XCTAssertThrowsError(try JSONDecoder().decode(Preferences.self, from: Data(#"{"dailyFocusMinutes":-30}"#.utf8)))
        XCTAssertThrowsError(try JSONDecoder().decode(Preferences.self, from: Data(#"{"dailyFocusMinutes":2000}"#.utf8)))
    }

    func testSessionLengthsIncludeNoLimitAndLeaveProfilesAlone() throws {
        var preferences = Preferences()
        let profile = FocusProfile(name: "Practice", timer: TimerConfiguration(focus: 1800))
        preferences.profiles = [profile, FocusProfile(name: "Open", timer: TimerConfiguration(focus: 0))]
        preferences.selectedProfileID = profile.id
        preferences.setFocus(minutes: 30)
        XCTAssertEqual(preferences.selectedProfile, profile, "Choosing the same length keeps the profile")
        preferences.setFocus(minutes: 0)
        XCTAssertNil(preferences.selectedProfileID)
        XCTAssertEqual(preferences.profiles.first, profile)
        let restored = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(preferences))
        XCTAssertEqual(restored.timerConfiguration.focus, 0)
        XCTAssertEqual(restored.rhythm.minutes, 0)
        XCTAssertEqual(restored.profiles.count, 2)
        XCTAssertFalse(FocusProfile(name: "Too long", timer: TimerConfiguration(focus: 20_000)).isValid)
    }
}
