import XCTest
@testable import AtempoCore

final class PomodoroTests: XCTestCase {
    let start = Date(timeIntervalSince1970: 1_700_000_000)
    let config = TimerConfiguration(focus: 25, shortBreak: 5, longBreak: 15)
    func testPauseResumeExcludesPausedTime() {
        var timer = PomodoroEngine()
        timer.start(configuration: config, at: start, monotonic: 100)
        XCTAssertNil(timer.pause(at: start.addingTimeInterval(10), monotonic: 110))
        XCTAssertEqual(timer.elapsed(at: 210), 10)
        timer.resume(at: start.addingTimeInterval(110), monotonic: 210)
        let finished = timer.tick(at: start.addingTimeInterval(125), monotonic: 225)
        XCTAssertEqual(finished?.elapsed, 25)
        XCTAssertEqual(finished?.segments.count, 2)
        XCTAssertEqual(timer.completedFocusCount, 1)
        XCTAssertEqual(timer.phase, .ready)
        XCTAssertEqual(timer.nextKind, .shortBreak)
    }
    func testLongBreakEveryFourCompletedFocusSessions() {
        var timer = PomodoroEngine()
        for index in 1...4 {
            let offset = Double(index * 100)
            timer.start(kind: .focus, configuration: config, at: start.addingTimeInterval(offset), monotonic: offset)
            XCTAssertNotNil(timer.tick(at: start.addingTimeInterval(offset + 25), monotonic: offset + 25))
            XCTAssertEqual(timer.nextKind, index == 4 ? .longBreak : .shortBreak)
        }
        timer.start(configuration: config, at: start, monotonic: 1000)
        _ = timer.tick(at: start.addingTimeInterval(15), monotonic: 1015)
        XCTAssertEqual(timer.nextKind, .focus)
        XCTAssertEqual(timer.completedFocusCount, 4)
    }
    func testEarlyEndRetainsProgressWithoutCompletion() {
        var timer = PomodoroEngine()
        timer.start(configuration: config, at: start, monotonic: 10)
        let ended = timer.end(at: start.addingTimeInterval(8), monotonic: 18)
        XCTAssertEqual(ended?.elapsed, 8)
        XCTAssertEqual(ended?.completed, false)
        XCTAssertEqual(timer.completedFocusCount, 0)
        XCTAssertEqual(timer.nextKind, .focus)
    }
    func testCheckpointRestoresPausedWithoutDowntime() throws {
        var timer = PomodoroEngine()
        timer.start(configuration: config, at: start, monotonic: 100)
        let snapshot = timer.snapshot(at: start.addingTimeInterval(12), monotonic: 112)
        let decoded = try JSONDecoder().decode(TimerSnapshot.self, from: JSONEncoder().encode(snapshot))
        var restored = PomodoroEngine(snapshot: decoded)
        XCTAssertEqual(restored.phase, .paused)
        XCTAssertEqual(restored.elapsed(at: 10_000), 12)
        restored.resume(at: start.addingTimeInterval(1000), monotonic: 10_000)
        XCTAssertNotNil(restored.tick(at: start.addingTimeInterval(1013), monotonic: 10_013))
    }
    func testDelayedTickClampsSessionAtPlannedDuration() {
        var timer = PomodoroEngine()
        timer.start(configuration: config, at: start, monotonic: 0)
        let completed = timer.tick(at: start.addingTimeInterval(80), monotonic: 80)
        XCTAssertEqual(completed?.elapsed, 25)
        XCTAssertEqual(completed?.endedAt, start.addingTimeInterval(25))
    }
    func testWallClockChangeDoesNotChangeTimerDuration() {
        var timer = PomodoroEngine()
        timer.start(configuration: config, at: start, monotonic: 100)
        XCTAssertNil(timer.tick(at: start.addingTimeInterval(-3600), monotonic: 110))
        XCTAssertEqual(timer.remaining(at: 110, configuration: config), 15)
    }
    func testPauseAtDeadlineCompletesOnce() {
        var timer = PomodoroEngine()
        timer.start(configuration: config, at: start, monotonic: 0)
        XCTAssertNotNil(timer.pause(at: start.addingTimeInterval(25), monotonic: 25))
        XCTAssertNil(timer.tick(at: start.addingTimeInterval(26), monotonic: 26))
        XCTAssertEqual(timer.completedFocusCount, 1)
    }
    func testConfigurationChangeAppliesToNextSession() {
        var timer = PomodoroEngine()
        timer.start(configuration: config, at: start, monotonic: 0)
        XCTAssertEqual(timer.remaining(at: 5, configuration: TimerConfiguration(focus: 99)), 20)
    }

    func testOpenSessionCountsUpUntilThePersonFinishes() throws {
        var timer = PomodoroEngine()
        let open = TimerConfiguration(focus: 0, shortBreak: 5)
        XCTAssertEqual(open.focus, 0)
        XCTAssertNil(timer.remaining(at: 0, configuration: open))
        timer.start(configuration: open, at: start, monotonic: 0)
        XCTAssertNil(timer.tick(at: start.addingTimeInterval(7200), monotonic: 7200))
        XCTAssertNil(timer.pause(at: start.addingTimeInterval(7200), monotonic: 7200))
        XCTAssertEqual(timer.elapsed(at: 9000), 7200)
        // A restart keeps the time and the lack of a limit, whatever the settings say now.
        timer = PomodoroEngine(snapshot: try JSONDecoder().decode(TimerSnapshot.self, from: JSONEncoder().encode(timer.snapshot(at: start, monotonic: 9000))))
        XCTAssertNil(timer.remaining(at: 0, configuration: config))
        timer.resume(at: start.addingTimeInterval(9000), monotonic: 10)
        let finished = timer.end(at: start.addingTimeInterval(9600), monotonic: 610)
        XCTAssertEqual(finished?.elapsed, 7800)
        XCTAssertEqual(finished?.completed, true, "Ending an open session is finishing it")
        XCTAssertEqual(timer.nextKind, .shortBreak)
        XCTAssertEqual(timer.remaining(at: 0, configuration: open), 5)
    }
    func testForgottenOpenSessionStopsAtTwelveHours() {
        var timer = PomodoroEngine()
        timer.start(configuration: TimerConfiguration(focus: 0), at: start, monotonic: 0)
        let finished = timer.tick(at: start.addingTimeInterval(90_000), monotonic: 90_000)
        XCTAssertEqual(finished?.elapsed, 43_200)
        XCTAssertEqual(finished?.endedAt, start.addingTimeInterval(43_200))
    }
    func testPhoneWindowsKeepTheirLengthAndOldOnesStillOpen() throws {
        let short = FocusWindow(start: start, minutes: 5, shield: "focus-1")
        XCTAssertEqual(short.end.timeIntervalSince(short.monitoringStart), 900, "Screen Time needs at least 15 minutes")
        XCTAssertEqual(FocusWindow(start: start, minutes: 45, shield: nil).monitoringStart, start)
        XCTAssertEqual(short.session(through: start.addingTimeInterval(60))?.completed, false)
        let open = try JSONDecoder().decode(FocusWindow.self, from: JSONEncoder().encode(FocusWindow(start: start, minutes: 0, shield: nil)))
        XCTAssertTrue(open.isOpen)
        let session = try XCTUnwrap(open.session(through: start.addingTimeInterval(4000)))
        XCTAssertTrue(session.isOpen && session.completed)
        XCTAssertEqual(session.elapsed, 4000)
        XCTAssertEqual(open.session(through: start.addingTimeInterval(90_000))?.elapsed, 43_200)
        let saved = try JSONDecoder().decode(FocusWindow.self, from: Data(#"{"start":0,"end":1500}"#.utf8))
        XCTAssertFalse(saved.isOpen)
        XCTAssertEqual(saved.planned, 1500)
    }
    func testLengthsStepByFiveFromAnySetting() {
        XCTAssertEqual(FocusRhythm.adjusted(25, by: 1), 30)
        XCTAssertEqual(FocusRhythm.adjusted(25, by: -1), 20)
        XCTAssertEqual(FocusRhythm.adjusted(23, by: 1), 25)
        XCTAssertEqual(FocusRhythm.adjusted(23, by: -1), 20)
        XCTAssertEqual(FocusRhythm.adjusted(5, by: -1), 5)
        XCTAssertEqual(FocusRhythm.adjusted(180, by: 1), 180)
    }
}
