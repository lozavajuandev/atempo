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
    func testEveryPointOfASessionHasItsTimeOfDay() throws {
        var timer = PomodoroEngine()
        timer.start(configuration: TimerConfiguration(focus: 100), at: start, monotonic: 0)
        timer.pause(at: start.addingTimeInterval(10), monotonic: 10)
        timer.resume(at: start.addingTimeInterval(70), monotonic: 70)
        let now = start.addingTimeInterval(90)
        let session = try XCTUnwrap(timer.snapshot(at: now, monotonic: 90).session)
        XCTAssertEqual(session.elapsed, 30)
        XCTAssertEqual(session.moment(at: -5, now: now), start)
        XCTAssertEqual(session.moment(at: 4, now: now), start.addingTimeInterval(4))
        XCTAssertEqual(session.moment(at: 15, now: now), start.addingTimeInterval(75), "The minute away is not walked")
        XCTAssertEqual(session.moment(at: 30, now: now), now)
        XCTAssertEqual(session.moment(at: 100, now: now), now.addingTimeInterval(70))

        timer.pause(at: now, monotonic: 90)
        let later = now.addingTimeInterval(600)
        let paused = try XCTUnwrap(timer.snapshot(at: later, monotonic: 690).session)
        XCTAssertEqual(paused.moment(at: 20, now: later), start.addingTimeInterval(80))
        XCTAssertEqual(paused.moment(at: 100, now: later), later.addingTimeInterval(70), "The summit waits during a pause")
    }
    func testLunchKeepsTheSessionWaiting() throws {
        let config = TimerConfiguration(focus: 1500, shortBreak: 300, longBreak: 900, rounds: 3)
        var timer = PomodoroEngine()
        timer.start(configuration: config, at: start, monotonic: 0)
        XCTAssertNil(timer.leave(.lunch, for: 3600, at: start.addingTimeInterval(600), monotonic: 600))
        XCTAssertEqual(timer.phase, .paused)
        XCTAssertEqual(timer.absence?.back, start.addingTimeInterval(4200))
        timer.leave(.lunch, for: 60, at: start.addingTimeInterval(700), monotonic: 700)
        XCTAssertEqual(timer.absence?.planned, 3600, "Leaving twice changes nothing")

        // It survives a restart and follows the clock while the Mac sleeps.
        let data = try JSONEncoder().encode(timer.snapshot(at: start.addingTimeInterval(700), monotonic: 700))
        var restored = PomodoroEngine(snapshot: try JSONDecoder().decode(TimerSnapshot.self, from: data))
        XCTAssertEqual(restored.absence, timer.absence)
        XCTAssertEqual(restored.absence?.isOver(at: start.addingTimeInterval(4199)), false)
        XCTAssertEqual(restored.absence?.isOver(at: start.addingTimeInterval(4200)), true)

        XCTAssertNotNil(restored.comeBack(at: start.addingTimeInterval(4300), configuration: config))
        XCTAssertNil(restored.comeBack(at: start.addingTimeInterval(4301), configuration: config))
        restored.resume(at: start.addingTimeInterval(4300), monotonic: 5)
        XCTAssertEqual(restored.elapsed(at: 5), 600, "Lunch adds no focus")
        XCTAssertEqual(restored.tick(at: start.addingTimeInterval(5200), monotonic: 905)?.elapsed, 1500)
    }
    func testLunchTakesThePlaceOfTheBreakItWasLongEnoughFor() {
        let config = TimerConfiguration(focus: 60, shortBreak: 300, longBreak: 900, rounds: 2)
        func afterFocus(_ sessions: Int) -> PomodoroEngine {
            var timer = PomodoroEngine()
            for index in 0..<sessions {
                timer.start(kind: .focus, configuration: config, at: start, monotonic: 0)
                timer.tick(at: start.addingTimeInterval(60), monotonic: 60)
                if index < sessions - 1 { timer.start(configuration: config, at: start, monotonic: 0); timer.tick(at: start.addingTimeInterval(300), monotonic: 300) }
            }
            return timer
        }
        for (sessions, away, next, round) in [(1, 60.0, SessionKind.shortBreak, 1), (1, 300, .focus, 1), (1, 900, .focus, 0), (2, 300, .longBreak, 2), (2, 900, .focus, 0)] {
            var timer = afterFocus(sessions)
            timer.leave(.lunch, for: 3600, at: start, monotonic: 0)
            timer.comeBack(at: start.addingTimeInterval(away), configuration: config)
            XCTAssertEqual(timer.nextKind, next, "\(sessions) sessions, \(away) seconds")
            XCTAssertEqual(timer.round, round)
        }
        // A break already under way becomes lunch.
        var timer = afterFocus(1)
        timer.start(configuration: config, at: start, monotonic: 0)
        let cut = timer.leave(.lunch, for: 1800, at: start.addingTimeInterval(20), monotonic: 20)
        XCTAssertEqual(cut?.kind, .shortBreak)
        XCTAssertEqual(cut?.completed, false)
        XCTAssertEqual(timer.phase, .ready)
        // Starting focus from anywhere means the person is back.
        timer.start(kind: .focus, configuration: config, at: start.addingTimeInterval(30), monotonic: 30)
        XCTAssertNil(timer.absence)
    }
    func testMoreLunchCountsFromNowAndAForgottenOneEnds() {
        var timer = PomodoroEngine()
        timer.extendAbsence(by: 900, at: start)
        XCTAssertNil(timer.absence)
        timer.leave(.lunch, for: 1800, at: start, monotonic: 0)
        timer.extendAbsence(by: 900, at: start.addingTimeInterval(60))
        XCTAssertEqual(timer.absence?.planned, 2700)
        timer.extendAbsence(by: 900, at: start.addingTimeInterval(3600))
        XCTAssertEqual(timer.absence?.back, start.addingTimeInterval(4500), "Late already, so it counts from now")
        XCTAssertEqual(timer.absence?.isForgotten(at: start.addingTimeInterval(4 * 3600 - 1)), false)
        XCTAssertEqual(timer.absence?.isForgotten(at: start.addingTimeInterval(4 * 3600)), true)
    }
    func testLunchHappensOnceADay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Bogota"))
        let noon = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 12)))
        func after(_ reason: Absence.Reason, minutes: Double) -> PomodoroEngine {
            var timer = PomodoroEngine()
            timer.leave(reason, for: 3600, at: noon, monotonic: 0)
            XCTAssertFalse(timer.hadLunch(on: noon, calendar: calendar), "Still eating")
            timer.comeBack(at: noon.addingTimeInterval(minutes * 60), configuration: config)
            return timer
        }
        XCTAssertFalse(after(.afk, minutes: 60).hadLunch(on: noon, calendar: calendar))
        XCTAssertFalse(after(.lunch, minutes: 9).hadLunch(on: noon, calendar: calendar), "A wrong click is not lunch")
        XCTAssertTrue(after(.lunch, minutes: 10).hadLunch(on: noon, calendar: calendar))

        // It survives a restart and other absences, until the next day.
        var timer = after(.lunch, minutes: 45)
        timer.leave(.afk, for: 900, at: noon.addingTimeInterval(7200), monotonic: 0)
        let data = try JSONEncoder().encode(timer.snapshot(at: noon.addingTimeInterval(7200), monotonic: 0))
        var restored = PomodoroEngine(snapshot: try JSONDecoder().decode(TimerSnapshot.self, from: data))
        XCTAssertEqual(restored.absence?.reason, .afk)
        restored.comeBack(at: noon.addingTimeInterval(8000), configuration: config)
        XCTAssertTrue(restored.hadLunch(on: noon.addingTimeInterval(12 * 3600 - 1), calendar: calendar))
        XCTAssertFalse(restored.hadLunch(on: noon.addingTimeInterval(12 * 3600), calendar: calendar))

        // Starting focus without saying so also ends lunch.
        var hurried = PomodoroEngine()
        hurried.leave(.lunch, for: 3600, at: noon, monotonic: 0)
        hurried.start(configuration: config, at: noon.addingTimeInterval(1800), monotonic: 1800)
        XCTAssertTrue(hurried.hadLunch(on: noon, calendar: calendar))
    }
    func testALunchSavedBeforeOtherAbsencesIsStillLunch() throws {
        let data = Data("{\"completedFocusCount\":2,\"nextKind\":\"focus\",\"lunch\":{\"start\":0,\"planned\":2700}}".utf8)
        let timer = PomodoroEngine(snapshot: try JSONDecoder().decode(TimerSnapshot.self, from: data))
        XCTAssertEqual(timer.absence, Absence(.lunch, start: Date(timeIntervalSinceReferenceDate: 0), planned: 2700))
        XCTAssertNil(timer.lastLunch)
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
    /// Completes the session or break that comes next and returns its kind.
    private func finishNext(_ timer: inout PomodoroEngine, _ configuration: TimerConfiguration, kind: SessionKind? = nil) -> SessionKind? {
        clock += 1000
        timer.start(kind: kind, configuration: configuration, at: start.addingTimeInterval(clock), monotonic: clock)
        return timer.tick(at: start.addingTimeInterval(clock + 500), monotonic: clock + 500)?.kind
    }
    private var clock: TimeInterval = 0

    func testCyclesFollowTheChosenRounds() {
        let three = TimerConfiguration(focus: 25, shortBreak: 1, longBreak: 15, rounds: 3)
        XCTAssertEqual(three.cycle, 92)
        var timer = PomodoroEngine()
        let kinds = (0..<12).map { _ in finishNext(&timer, three) }
        let cycle: [SessionKind] = [.focus, .shortBreak, .focus, .shortBreak, .focus, .longBreak]
        XCTAssertEqual(kinds, cycle + cycle)
        XCTAssertEqual(timer.round, 0)
        XCTAssertEqual(timer.completedFocusCount, 6)

        let short = TimerConfiguration(focus: 25, shortBreak: 5, longBreak: 15, rounds: 0)
        XCTAssertNil(short.cycle)
        for _ in 0..<9 {
            XCTAssertEqual(finishNext(&timer, short), .focus)
            XCTAssertEqual(finishNext(&timer, short), .shortBreak)
        }
        // A shorter cycle chosen later ends at the next session instead of starting over.
        XCTAssertEqual(finishNext(&timer, three), .focus)
        XCTAssertEqual(timer.nextKind, .longBreak)
        // Skipping the long break also begins a new cycle.
        XCTAssertEqual(finishNext(&timer, three, kind: .focus), .focus)
        XCTAssertEqual(timer.round, 1)
        XCTAssertEqual(timer.nextKind, .shortBreak)
    }
    func testCyclePositionSurvivesARestartAndOldCheckpoints() throws {
        let three = TimerConfiguration(focus: 25, shortBreak: 1, longBreak: 15, rounds: 3)
        var timer = PomodoroEngine()
        for _ in 0..<4 { _ = finishNext(&timer, three) }
        timer = PomodoroEngine(snapshot: try JSONDecoder().decode(TimerSnapshot.self, from: JSONEncoder().encode(timer.snapshot(at: start, monotonic: 0))))
        XCTAssertEqual(timer.round, 2)
        XCTAssertEqual(timer.rounds, 3)
        _ = finishNext(&timer, three)
        XCTAssertEqual(timer.nextKind, .longBreak)
        let old = PomodoroEngine(snapshot: try JSONDecoder().decode(TimerSnapshot.self, from: Data(#"{"completedFocusCount":6,"nextKind":"focus"}"#.utf8)))
        XCTAssertEqual(old.round, 2)
        let due = PomodoroEngine(snapshot: try JSONDecoder().decode(TimerSnapshot.self, from: Data(#"{"completedFocusCount":8,"nextKind":"longBreak"}"#.utf8)))
        XCTAssertEqual(due.round, 4)
        let saved = try JSONDecoder().decode(TimerConfiguration.self, from: Data(#"{"focus":1500,"shortBreak":300,"longBreak":900}"#.utf8))
        XCTAssertEqual(saved, TimerConfiguration())
        XCTAssertFalse(FocusProfile(name: "Endless", timer: try JSONDecoder().decode(TimerConfiguration.self,
            from: Data(#"{"focus":1500,"shortBreak":300,"longBreak":900,"rounds":99}"#.utf8))).isValid)
    }
    func testAddedMinutesKeepTheSessionAndCountOnce() {
        var timer = PomodoroEngine()
        timer.start(configuration: config, at: start, monotonic: 0)
        timer.extend(by: 60)
        XCTAssertNil(timer.tick(at: start.addingTimeInterval(30), monotonic: 30))
        XCTAssertEqual(timer.remaining(at: 30, configuration: config), 55)
        let finished = timer.end(at: start.addingTimeInterval(40), monotonic: 40)
        XCTAssertEqual(finished?.completed, true, "The planned length was already done")
        XCTAssertEqual(finished?.plannedDuration, 25)
        XCTAssertEqual(finished?.elapsed ?? 0, 40, accuracy: 0.001)
        XCTAssertEqual(timer.completedFocusCount, 1)
    }
    func testRestingEarlyCompletesTheSession() {
        var timer = PomodoroEngine()
        timer.start(configuration: config, at: start, monotonic: 0)
        let finished = timer.wrapUp(at: start.addingTimeInterval(20), monotonic: 20)
        XCTAssertEqual(finished?.completed, true)
        XCTAssertEqual(finished?.elapsed ?? 0, 20, accuracy: 0.001)
        XCTAssertEqual(timer.nextKind, .shortBreak)
        XCTAssertNil(timer.wrapUp(at: start, monotonic: 30))
    }
    func testPostponingABreakReturnsToTheSameSession() throws {
        let two = TimerConfiguration(focus: 25, shortBreak: 5, longBreak: 15, rounds: 2)
        var timer = PomodoroEngine()
        for _ in 0..<2 { _ = finishNext(&timer, two) }
        timer.start(configuration: two, at: start, monotonic: 0)
        let focus = try XCTUnwrap(timer.tick(at: start.addingTimeInterval(25), monotonic: 25))
        XCTAssertEqual(timer.nextKind, .longBreak)
        timer.start(configuration: two, at: start.addingTimeInterval(25), monotonic: 25)
        let rest = timer.postpone(to: focus, by: 10, at: start.addingTimeInterval(28), monotonic: 28)
        XCTAssertEqual(rest?.kind, .longBreak)
        XCTAssertEqual(rest?.completed, false)
        XCTAssertEqual(timer.session?.id, focus.id)
        XCTAssertEqual(timer.session?.completed, false)
        XCTAssertEqual(timer.completedFocusCount, 1)
        XCTAssertEqual(timer.remaining(at: 28, configuration: two) ?? 0, 10, accuracy: 0.001)
        let again = timer.tick(at: start.addingTimeInterval(39), monotonic: 39)
        XCTAssertEqual(again?.elapsed ?? 0, 35, accuracy: 0.001)
        XCTAssertEqual(again?.segments.count, 2, "The break in between is not focus")
        XCTAssertEqual(timer.completedFocusCount, 2)
        XCTAssertEqual(timer.nextKind, .longBreak, "The same break comes back")
        XCTAssertNil(timer.postpone(to: focus, by: 10, at: start, monotonic: 50), "Only a break can be postponed")
    }
    func testSleepingDuringABreakStillRests() {
        var timer = PomodoroEngine()
        _ = finishNext(&timer, config)
        timer.start(configuration: config, at: start, monotonic: 0)
        XCTAssertNil(timer.pause(at: start.addingTimeInterval(1), monotonic: 1))
        XCTAssertNil(timer.creditRest(since: start.addingTimeInterval(1), at: start.addingTimeInterval(3), monotonic: 1.5))
        XCTAssertEqual(timer.phase, .running)
        XCTAssertEqual(timer.elapsed(at: 1.5), 3, accuracy: 0.001)
        XCTAssertNil(timer.pause(at: start.addingTimeInterval(3), monotonic: 1.5))
        let rest = timer.creditRest(since: start.addingTimeInterval(3), at: start.addingTimeInterval(3600), monotonic: 2)
        XCTAssertEqual(rest?.completed, true)
        XCTAssertEqual(rest?.elapsed ?? 0, 5, accuracy: 0.001)
        XCTAssertEqual(rest?.endedAt?.timeIntervalSince(start) ?? 0, 5, accuracy: 0.001)
        timer.start(configuration: config, at: start, monotonic: 0)
        XCTAssertNil(timer.pause(at: start.addingTimeInterval(1), monotonic: 1))
        XCTAssertNil(timer.creditRest(since: start, at: start.addingTimeInterval(3600), monotonic: 2))
        XCTAssertEqual(timer.phase, .paused, "Focus stays paused")
    }
    func testTheScreenGivesWarningOnlyBeforeItIsCovered() {
        var timer = PomodoroEngine()
        let plan = RestPlan(notice: 10)
        timer.start(configuration: config, at: start, monotonic: 0)
        XCTAssertNil(plan.warning(for: timer, at: 14))
        XCTAssertEqual(plan.warning(for: timer, at: 15), 10)
        XCTAssertEqual(plan.warning(for: timer, at: 24), 1)
        XCTAssertNil(plan.warning(for: timer, at: 25))
        XCTAssertNil(RestPlan(notice: 0).warning(for: timer, at: 24))
        XCTAssertNil(RestPlan(notice: 30).warning(for: timer, at: 24), "The whole session would be a warning")
        XCTAssertNil(RestPlan(style: .quiet, notice: 10).warning(for: timer, at: 24))
        timer.extend(by: 60)
        XCTAssertNil(plan.warning(for: timer, at: 24))
        timer = PomodoroEngine()
        timer.start(configuration: TimerConfiguration(focus: 0), at: start, monotonic: 0)
        XCTAssertNil(plan.warning(for: timer, at: 43_195))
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
