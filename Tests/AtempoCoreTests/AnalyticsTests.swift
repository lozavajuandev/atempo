import XCTest
@testable import AtempoCore

final class AnalyticsTests: XCTestCase {
    func calendar(_ zone: String = "America/Bogota") -> Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: zone)!; value.firstWeekday = 2
        return value
    }
    func date(_ month: Int, _ day: Int, hour: Int = 0, minute: Int = 0, calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }
    func testCurrentMonthComparesSameElapsedLocalDaysAndTime() {
        let cal = calendar(), now = date(10, 15, hour: 14, minute: 30, calendar: calendar())
        let window = ReportWindow(period: .month, containing: now, now: now, calendar: cal)
        XCTAssertTrue(window.isPartial)
        XCTAssertEqual(window.current.end, now)
        XCTAssertEqual(window.previous.start, date(9, 1, calendar: cal))
        XCTAssertEqual(window.previous.end, date(9, 15, hour: 14, minute: 30, calendar: cal))
    }
    func testCompleteMonthUsesFullPriorMonthAndFutureHasNoElapsedTime() {
        let cal = calendar(), now = date(10, 15, calendar: calendar())
        let past = ReportWindow(period: .month, containing: date(9, 10, calendar: cal), now: now, calendar: cal)
        XCTAssertFalse(past.isPartial)
        XCTAssertEqual(past.previous.start, date(8, 1, calendar: cal))
        XCTAssertEqual(past.previous.end, date(9, 1, calendar: cal))
        let future = ReportWindow(period: .month, containing: date(11, 10, calendar: cal), now: now, calendar: cal)
        XCTAssertEqual(future.current.duration, 0); XCTAssertEqual(future.previous.duration, 0)
        let longMonth = ReportWindow(period: .month, containing: date(3, 31, hour: 12, calendar: cal),
            now: date(3, 31, hour: 12, calendar: cal), calendar: cal)
        XCTAssertEqual(longMonth.previous.end, date(3, 1, calendar: cal))
        XCTAssertEqual(longMonth.comparisonCurrent.duration, longMonth.previous.duration)
        XCTAssertGreaterThan(longMonth.current.duration, longMonth.comparisonCurrent.duration)
    }
    func testPartialDayComparisonUsesEqualElapsedTimeAcrossDST() {
        let cal = calendar("America/New_York"), now = date(3, 8, hour: 12, calendar: calendar("America/New_York"))
        let window = ReportWindow(period: .day, containing: now, now: now, calendar: cal)
        XCTAssertEqual(window.period.duration, 23 * 3600)
        XCTAssertEqual(window.current.duration, window.previous.duration)
        XCTAssertEqual(window.comparisonCurrent.duration, window.previous.duration)
    }
    func testHourlyAndDailyTotalsReconcileAcrossRepeatedDSTHour() {
        let cal = calendar("America/New_York"), day = date(11, 1, calendar: calendar("America/New_York"))
        let window = ReportWindow(period: .day, containing: day, now: date(11, 2, calendar: cal), calendar: cal)
        let identity = ActivityIdentity(bundleID: "browser", appName: "Browser", domain: "example.com")
        let span = TimeSpan(start: window.current.start, end: window.current.end)
        let activity = [ActivityInterval(identity: identity, span: span)]
        let report = AnalyticsAggregator.report(activity: activity, sessions: [], rules: [], window: window, calendar: cal)
        XCTAssertEqual(report.current.screenSeconds, 25 * 3600)
        XCTAssertEqual(report.hours[1].seconds, 2 * 3600)
        XCTAssertEqual(report.hours.reduce(0) { $0 + $1.seconds }, report.current.screenSeconds)
        XCTAssertEqual(report.days.reduce(0) { $0 + $1.screenSeconds }, report.current.screenSeconds)
        XCTAssertEqual(report.days.flatMap { $0.categories }.reduce(0) { $0 + $1.seconds }, report.current.screenSeconds)
        XCTAssertEqual(report.current.sites.first?.seconds, report.current.screenSeconds)
        XCTAssertEqual(report.focusShare, 0)
    }
    func testProfilesDistinguishTimerFromMeasuredFocusAndKeepHistoricalNames() {
        let cal = calendar(), start = date(10, 14, hour: 9, calendar: calendar())
        var profile = FocusProfile(name: "Study")
        let old = FocusSession(kind: .focus, startedAt: start, plannedDuration: 1500,
            segments: [TimeSpan(start: start, end: start.addingTimeInterval(1500))],
            endedAt: start.addingTimeInterval(1500), completed: true, profile: profile)
        profile.name = "Reading"
        let later = FocusSession(kind: .focus, startedAt: start.addingTimeInterval(3600), plannedDuration: 1500,
            segments: [TimeSpan(start: start.addingTimeInterval(3600), end: start.addingTimeInterval(5100))],
            endedAt: start.addingTimeInterval(5100), completed: true, profile: profile)
        let activity = ActivityInterval(identity: ActivityIdentity(bundleID: "editor", appName: "Editor"),
            span: TimeSpan(start: start, end: start.addingTimeInterval(600)))
        let window = ReportWindow(period: .day, containing: start, now: date(10, 15, calendar: cal), calendar: cal)
        let report = AnalyticsAggregator.report(activity: [activity], sessions: [old, later], rules: [], window: window, calendar: cal)
        XCTAssertEqual(report.profiles.count, 2)
        XCTAssertEqual(report.profiles.first { $0.name == "Study" }?.activeFocusSeconds, 600)
        XCTAssertEqual(report.profiles.first { $0.name == "Reading" }?.activeFocusSeconds, 0)
        XCTAssertEqual(report.profiles.reduce(0) { $0 + $1.timerSeconds }, 3000)
        XCTAssertEqual(report.profiles.reduce(0) { $0 + $1.completedPomodoros }, 2)
        let timerOnly = AnalyticsAggregator.report(activity: [], sessions: [old], rules: [], window: window, calendar: cal)
        XCTAssertNil(timerOnly.focusShare)
        XCTAssertEqual(timerOnly.profiles.first?.timerSeconds, 1500)
        XCTAssertEqual(timerOnly.profiles.first?.activeFocusSeconds, 0)
    }
    func testExclusionsAndMidnightClippingApplyToAllBreakdowns() {
        let cal = calendar(), day = date(10, 14, calendar: calendar())
        let activity = ActivityInterval(identity: ActivityIdentity(bundleID: "editor", appName: "Editor"),
            span: TimeSpan(start: day.addingTimeInterval(-600), end: day.addingTimeInterval(600)))
        let window = ReportWindow(period: .day, containing: day, now: day.addingTimeInterval(300), calendar: cal)
        let report = AnalyticsAggregator.report(activity: [activity], sessions: [], rules: [], window: window, calendar: cal)
        XCTAssertEqual(report.current.screenSeconds, 300)
        XCTAssertEqual(report.hours[0].seconds, 300)
        XCTAssertEqual(report.days.flatMap { $0.categories }.reduce(0) { $0 + $1.seconds }, 300)
        let excluded = AnalyticsAggregator.report(activity: [activity], sessions: [],
            rules: [TrackingRule(kind: .app, value: "editor", category: .work, excluded: true)], window: window, calendar: cal)
        XCTAssertEqual(excluded.current.screenSeconds, 0)
        XCTAssertEqual(excluded.hours.reduce(0) { $0 + $1.seconds }, 0)
    }
}
