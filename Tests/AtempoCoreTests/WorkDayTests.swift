import XCTest
@testable import AtempoCore

final class WorkDayTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Bogota")!
        return calendar
    }()
    /// December 2026. The 21st is a Monday.
    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }
    private let week = WorkSchedule(enabled: true)

    func testHoursBelongToTheirDay() {
        XCTAssertEqual(week.shift(at: at(21, 7), calendar: calendar), DateInterval(start: at(21, 8), end: at(21, 17)))
        XCTAssertEqual(week.shift(at: at(21, 23), calendar: calendar)?.start, at(21, 8))
        XCTAssertNil(week.shift(at: at(26, 10), calendar: calendar), "Saturday is free")
        var saturday = week
        saturday.days[7] = WorkHours(start: 8 * 60, end: 12 * 60 + 30)
        XCTAssertEqual(saturday.shift(at: at(26, 10), calendar: calendar)?.end, at(26, 12, 30))
    }

    func testANightShiftEndsTheNextDay() {
        let hours = WorkHours(start: 22 * 60, end: 6 * 60)
        XCTAssertEqual(hours.minutes, 8 * 60)
        let nights = WorkSchedule(enabled: true, days: [2: hours])
        let shift = DateInterval(start: at(21, 22), end: at(22, 6))
        XCTAssertEqual(nights.shift(at: at(21, 21, 50), calendar: calendar), shift)
        XCTAssertEqual(nights.shift(at: at(22, 3), calendar: calendar), shift, "Tuesday at three still belongs to Monday")
        XCTAssertNil(nights.shift(at: at(22, 6), calendar: calendar))
        var log = WorkLog()
        log.checkIn(at: at(21, 22), now: at(21, 22))
        log.touch(at(22, 2))
        XCTAssertNil(log.closeForgotten(at: at(22, 2, 30), calendar: calendar), "Midnight alone does not end a night")
        XCTAssertEqual(log.prompt(for: nights, at: at(22, 6), calendar: calendar), .checkOut(shift))
        log.checkOut(at: at(22, 6))
        XCTAssertEqual(log.day(of: at(22, 7), calendar: calendar).count, 1, "The night that has just ended is still in view")
        XCTAssertTrue(log.day(of: at(22, 21), calendar: calendar).isEmpty)
    }

    func testHoursFollowTheClockWhenItChanges() {
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        let sunday = calendar.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 12))!
        let shift = WorkSchedule(enabled: true, days: [1: WorkHours(start: 60, end: 9 * 60)]).shift(at: sunday, calendar: calendar)
        XCTAssertEqual(shift?.duration, 7 * 3600, "One of those hours does not exist that night")
        XCTAssertEqual(shift.map { calendar.component(.hour, from: $0.end) }, 9)
    }

    func testLunchAndTimeAwayDoNotCount() {
        var log = WorkLog()
        XCTAssertNotNil(log.checkIn(at: at(21, 8), now: at(21, 8)))
        XCTAssertNil(log.checkIn(at: at(21, 9), now: at(21, 9)), "Only one at a time")
        XCTAssertEqual(WorkLog.worked(log.days, until: at(21, 12, 30), away: at(21, 12)), 4 * 3600, "The clock waits while the person is out")
        log.pause(TimeSpan(start: at(21, 12), end: at(21, 13)))
        log.pause(TimeSpan(start: at(21, 15), end: at(21, 15, 15)))
        XCTAssertEqual(WorkLog.worked(log.days, until: at(21, 16)), 6.75 * 3600)
        let ended = log.checkOut(at: at(21, 17))
        XCTAssertEqual(ended?.kept, true)
        XCTAssertNil(log.current)
        XCTAssertEqual(WorkLog.worked(log.days, until: at(22, 9)), 7.75 * 3600, "It stops at the check out")
        XCTAssertEqual(log.last?.spans(until: at(22, 9)).count, 3)
        XCTAssertNil(log.checkOut(at: at(21, 18)))
    }

    func testAPauseBeforeCheckingInOnlyCountsFromThere() {
        var log = WorkLog()
        log.checkIn(at: at(21, 8), now: at(21, 8))
        log.pause(TimeSpan(start: at(21, 7), end: at(21, 8, 30)))
        XCTAssertEqual(log.current?.pauses, [TimeSpan(start: at(21, 8), end: at(21, 8, 30))])
        XCTAssertNil(log.pause(TimeSpan(start: at(21, 6), end: at(21, 7))))
    }

    func testStartingEarlierThanTheClickAndComingBackLater() {
        var log = WorkLog()
        log.checkIn(at: at(21, 8), now: at(21, 10))
        log.checkOut(at: at(21, 12))
        // Back in the evening, saying a time that was already counted.
        log.checkIn(at: at(21, 11), now: at(21, 19))
        XCTAssertEqual(log.current?.start, at(21, 12))
        log.checkOut(at: at(21, 20))
        XCTAssertEqual(log.day(of: at(21, 23), calendar: calendar).count, 2)
        XCTAssertEqual(WorkLog.worked(log.days, until: at(21, 23)), 12 * 3600)
        log.checkIn(at: at(22, 9), now: at(22, 8))
        XCTAssertEqual(log.current?.start, at(22, 8), "Nobody has worked in the future")
    }

    func testWrongClicksLeaveNoTrace() {
        var log = WorkLog()
        log.checkIn(at: at(21, 8), now: at(21, 8))
        XCTAssertEqual(log.checkOut(at: at(21, 8).addingTimeInterval(20))?.kept, false)
        XCTAssertTrue(log.days.isEmpty)
        log.checkIn(at: at(21, 8), now: at(21, 8))
        log.checkOut(at: at(21, 11))
        log.checkIn(at: at(21, 11, 2), now: at(21, 11, 2))
        XCTAssertEqual(log.days.count, 1, "Right back in goes on with the same day")
        XCTAssertEqual(log.current?.start, at(21, 8))
    }

    func testAForgottenCheckOutEndsWhenTheMacWasLastUsed() throws {
        var log = WorkLog()
        log.checkIn(at: at(21, 8), now: at(21, 8))
        log.touch(at(21, 17, 32))
        log.touch(at(21, 9))
        XCTAssertNil(log.closeForgotten(at: at(21, 23, 50), calendar: calendar), "The day is not over yet")
        // It survives being saved and read again.
        log = WorkLog(try JSONDecoder().decode([WorkDay].self, from: JSONEncoder().encode(log.days)))
        let closed = log.closeForgotten(at: at(22, 8), calendar: calendar)
        XCTAssertEqual(closed?.end, at(21, 17, 32))
        XCTAssertEqual(closed?.estimated, true)
        XCTAssertEqual(log.prompt(for: week, at: at(22, 8, 1), calendar: calendar), .checkIn(DateInterval(start: at(22, 8), end: at(22, 17))))
    }

    func testSomeoneWhoNeverCameBackFromLunchLeftAtLunch() {
        var log = WorkLog()
        log.checkIn(at: at(21, 8), now: at(21, 8))
        log.touch(at(21, 12))
        log.pause(TimeSpan(start: at(21, 12), end: at(21, 16)))
        log.closeForgotten(at: at(22, 7), calendar: calendar)
        XCTAssertEqual(WorkLog.worked(log.days, until: at(22, 8)), 4 * 3600)
        XCTAssertEqual(log.last?.end, at(21, 12))
    }

    func testAMacInUseForAWholeDayAlsoEnds() {
        var log = WorkLog()
        log.checkIn(at: at(21, 8), now: at(21, 8))
        log.touch(at(22, 7, 59))
        XCTAssertNil(log.closeForgotten(at: at(22, 7, 59), calendar: calendar))
        XCTAssertEqual(log.closeForgotten(at: at(22, 8), calendar: calendar)?.end, at(22, 7, 59))
    }

    func testItAsksOnceToStartAndThenToFinish() {
        var log = WorkLog()
        let shift = DateInterval(start: at(21, 8), end: at(21, 17))
        func prompt(_ date: Date, _ skipped: Date? = nil) -> WorkPrompt? { log.prompt(for: week, at: date, skipped: skipped, calendar: calendar) }
        XCTAssertNil(prompt(at(21, 7, 59)))
        XCTAssertEqual(prompt(at(21, 8)), .checkIn(shift))
        XCTAssertNil(prompt(at(21, 8), shift.start), "Not today lasts the whole shift")
        XCTAssertEqual(prompt(at(22, 8), shift.start), .checkIn(DateInterval(start: at(22, 8), end: at(22, 17))))
        XCTAssertNil(prompt(at(21, 17)), "Too late to start")
        XCTAssertNil(prompt(at(26, 9)), "A free day")
        log.checkIn(at: at(21, 8, 4), now: at(21, 8, 4))
        XCTAssertNil(prompt(at(21, 16, 59)))
        XCTAssertEqual(prompt(at(21, 17)), .checkOut(shift))
        log.checkOut(at: at(21, 15))
        XCTAssertNil(prompt(at(21, 15, 30)), "Leaving early is leaving")
        log.checkIn(at: at(21, 19), now: at(21, 19))
        XCTAssertNil(prompt(at(21, 21)), "Those hours were already over")
        for quiet in [WorkSchedule(), WorkSchedule(enabled: true, reminds: false)] {
            XCTAssertNil(WorkLog().prompt(for: quiet, at: at(21, 9), calendar: calendar))
        }
    }

    func testAnEarlyCheckInIsNotAskedAgain() {
        var log = WorkLog()
        log.checkIn(at: at(21, 7), now: at(21, 7))
        XCTAssertNil(log.prompt(for: week, at: at(21, 8), calendar: calendar))
        log.checkOut(at: at(21, 8, 30))
        XCTAssertNil(log.prompt(for: week, at: at(21, 9), calendar: calendar))
    }

    func testCorrectingADayAndExportingIt() {
        var log = WorkLog([WorkDay(start: at(21, 8), end: at(21, 17), pauses: [TimeSpan(start: at(21, 12), end: at(21, 13))], estimated: true)])
        var day = log.days[0]
        day.start = at(21, 7, 30); day.end = at(21, 16); day.estimated = false
        log.put(day)
        XCTAssertEqual(log.days, [day])
        let rows = CSVExporter.workdays(log.days, until: at(22, 8)).components(separatedBy: "\r\n")
        XCTAssertEqual(rows[0], "check_in,check_out,worked_seconds,away_seconds,check_out_estimated")
        XCTAssertEqual(rows[1], "\"2026-12-21T12:30:00Z\",\"2026-12-21T21:00:00Z\",\"27000\",\"3600\",\"false\"")
        log.remove(day.id)
        XCTAssertTrue(log.days.isEmpty)
    }

    func testScheduleIsSavedAndCheckedByWeekday() throws {
        var schedule = week
        schedule.days[7] = WorkHours(start: 9 * 60, end: 13 * 60)
        schedule.days[6] = nil
        XCTAssertEqual(try JSONDecoder().decode(WorkSchedule.self, from: JSONEncoder().encode(schedule)), schedule)
        XCTAssertTrue(schedule.isValid)
        schedule.days[8] = WorkHours()
        XCTAssertFalse(schedule.isValid)
        XCTAssertFalse(WorkSchedule(days: [2: WorkHours(start: 480, end: 480)]).isValid)
    }
}
