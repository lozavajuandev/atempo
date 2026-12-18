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
        draft.choose(.deep)
        draft.daily = 90
        XCTAssertEqual(preferences.timer.focus, 1500)
        preferences.completeSetup(draft)
        let restored = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(preferences))
        XCTAssertEqual(restored.rhythm, draft)
        XCTAssertEqual(restored.timer.shortBreak, 600)
        XCTAssertFalse(restored.trackingEnabled)
    }

    func testReviewDoesNotRewriteProfilesOrBrowserConsent() {
        var preferences = Preferences()
        let profile = FocusProfile(name: "Practice", timer: TimerConfiguration(focus: 1800))
        preferences.profiles = [profile]
        preferences.selectedProfileID = profile.id
        preferences.enabledBrowsers = ["browser"]
        var draft = preferences.rhythm
        draft.activity = true
        draft.daily = 60
        preferences.completeSetup(draft)
        XCTAssertEqual(preferences.selectedProfile, profile)
        XCTAssertTrue(preferences.trackingEnabled)
        draft.choose(.gentle)
        preferences.completeSetup(draft)
        XCTAssertNil(preferences.selectedProfileID)
        XCTAssertEqual(preferences.timer.focus, 1200)
        XCTAssertEqual(preferences.profiles, [profile])
        XCTAssertEqual(preferences.enabledBrowsers, ["browser"])
    }

    func testDailyGuideClipsAtMidnightAndNowAndIgnoresBreaks() throws {
        let calendar = Calendar(identifier: .gregorian)
        let start = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_730_000_000))
        let now = start.addingTimeInterval(3600)
        let spans = [TimeSpan(start: start.addingTimeInterval(-120), end: start.addingTimeInterval(600)),
                     TimeSpan(start: start.addingTimeInterval(2400), end: now.addingTimeInterval(120))]
        let focus = FocusSession(kind: .focus, startedAt: start, plannedDuration: 2700, segments: spans)
        let rest = FocusSession(kind: .shortBreak, startedAt: start, plannedDuration: 300,
                                segments: [TimeSpan(start: start, end: now)])
        XCTAssertNil(DailyFocus(sessions: [focus], reference: 0, now: now))
        let total = try XCTUnwrap(DailyFocus(sessions: [focus, rest, focus], reference: 30, now: now, calendar: calendar))
        XCTAssertEqual(total.minutes, 30)
        XCTAssertTrue(total.reached)
        XCTAssertEqual(DailyFocus(sessions: [focus], reference: 60, now: now, calendar: calendar)?.reached, false)
    }
}
