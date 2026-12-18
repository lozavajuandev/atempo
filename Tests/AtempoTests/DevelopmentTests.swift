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
        XCTAssertTrue(model.finishOnboarding(FocusRhythm(minutes: 45, daily: 90, activity: true)))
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
        XCTAssertThrowsError(try model.sharedSnapshot(in: DateInterval(start: Date(), duration: 60)))
        XCTAssertEqual(UserDefaults.standard.data(forKey: Preferences.key), persisted)
    }
}
