import XCTest
import AtempoCore
@testable import Atempo

final class DevelopmentTests: XCTestCase {
    @MainActor func testDevelopmentCanReplayAndDiscardASessionWithoutWritingPreferences() async throws {
        let persisted = UserDefaults.standard.data(forKey: Preferences.key)
        let model = AppModel(development: true)
        XCTAssertTrue(model.preview)
        XCTAssertTrue(model.showOnboarding)
        XCTAssertTrue(model.activity.isEmpty)
        XCTAssertTrue(model.finishOnboarding(FocusRhythm(minutes: 45, daily: 90, aids: [.apps])))
        XCTAssertFalse(model.showOnboarding)
        XCTAssertEqual(model.preferences.timerConfiguration.focus, 2700)
        model.startFocus()
        XCTAssertEqual(model.timer.phase, .running)
        model.resetDevelopment()
        XCTAssertEqual(model.timer.phase, .ready)
        XCTAssertTrue(model.showOnboarding)
        XCTAssertFalse(model.preferences.onboardingCompleted)
        XCTAssertEqual(model.preferences.rhythm, FocusRhythm())
        XCTAssertTrue(model.finishOnboarding(nil))
        model.resetDevelopment(samples: true)
        XCTAssertFalse(model.sessions.isEmpty)
        XCTAssertFalse(model.showOnboarding)
        model.resetDevelopment()
        XCTAssertTrue(model.liveSessions.isEmpty)
        XCTAssertTrue(model.liveActivity.isEmpty)
        let shared = try model.sharedSnapshot(in: DateInterval(start: .distantPast, end: Date()))
        XCTAssertTrue(shared.focus.isEmpty && shared.active.isEmpty, "Only disposable sessions can be shared")
        XCTAssertEqual(UserDefaults.standard.data(forKey: Preferences.key), persisted)
    }

    @MainActor func testCalmStartBreathesFirstAndCanBeCancelledOrSkipped() {
        let model = AppModel(development: true)
        XCTAssertTrue(model.finishOnboarding(FocusRhythm(aids: [.calm, .task])))
        model.task = "  Chapter one\n"
        model.startFocus()
        XCTAssertNotNil(model.breath)
        XCTAssertEqual(model.timer.phase, .ready)
        model.cancelBreath()
        XCTAssertNil(model.breath)
        XCTAssertEqual(model.timer.phase, .ready)
        model.start()
        model.startFocus()
        XCTAssertNil(model.breath)
        XCTAssertEqual(model.timer.phase, .running)
        XCTAssertEqual(model.preferences.task, "Chapter one")
        model.resetDevelopment()
        XCTAssertEqual(model.task, "")
    }
}
