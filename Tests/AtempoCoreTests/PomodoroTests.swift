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
}
