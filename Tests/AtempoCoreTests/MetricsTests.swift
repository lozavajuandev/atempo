import XCTest
@testable import AtempoCore

final class MetricsTests: XCTestCase {
    let start = Date(timeIntervalSince1970: 1_700_000_000)
    func interval(_ seconds: Double, duration: Double, domain: String? = nil) -> ActivityInterval {
        ActivityInterval(identity: ActivityIdentity(bundleID: "browser", appName: "Browser", domain: domain),
            span: TimeSpan(start: start.addingTimeInterval(seconds), end: start.addingTimeInterval(seconds + duration)))
    }
    func testSitesBreakDownBrowserTimeWithoutInflatingScreenTime() {
        let activity = [interval(0, duration: 30, domain: "a.com"), interval(30, duration: 20, domain: "b.com"), interval(50, duration: 10)]
        let report = MetricsAggregator.report(activity: activity, sessions: [], rules: [], range: DateInterval(start: start, duration: 100))
        XCTAssertEqual(report.screenSeconds, 60)
        XCTAssertEqual(report.apps.reduce(0) { $0 + $1.seconds }, 60)
        XCTAssertEqual(report.sites.reduce(0) { $0 + $1.seconds }, 50)
        XCTAssertEqual(report.categories.reduce(0) { $0 + $1.seconds }, 60)
    }
    func testFocusIntersectsActiveTimeAndExcludesPauses() {
        let session = FocusSession(kind: .focus, startedAt: start, plannedDuration: 60,
            segments: [TimeSpan(start: start, end: start.addingTimeInterval(20)),
                       TimeSpan(start: start.addingTimeInterval(40), end: start.addingTimeInterval(80))],
            endedAt: start.addingTimeInterval(80), completed: true)
        let report = MetricsAggregator.report(activity: [interval(10, duration: 50)], sessions: [session], rules: [], range: DateInterval(start: start, duration: 100))
        XCTAssertEqual(report.focusSeconds, 30)
        XCTAssertEqual(report.completedPomodoros, 1)
    }
    func testReportClipsAtRangeBoundaries() {
        let report = MetricsAggregator.report(activity: [interval(-10, duration: 30)], sessions: [], rules: [], range: DateInterval(start: start, duration: 10))
        XCTAssertEqual(report.screenSeconds, 10)
    }
    func testCategoryChangesApplyToHistoryAndExclusionsRemoveTime() {
        let activity = [interval(0, duration: 10, domain: "a.com")]
        let range = DateInterval(start: start, duration: 100)
        let rules = [TrackingRule(kind: .domain, value: "a.com", category: .learning)]
        XCTAssertEqual(MetricsAggregator.report(activity: activity, sessions: [], rules: rules, range: range).categories.first?.name, "Learning")
        let excluded = [TrackingRule(kind: .domain, value: "a.com", category: .learning, excluded: true)]
        XCTAssertEqual(MetricsAggregator.report(activity: activity, sessions: [], rules: excluded, range: range).screenSeconds, 0)
    }
    func testLocalDayHandlesDSTAndMidnight() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        let date = calendar.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 12))!
        let day = MetricsAggregator.day(containing: date, calendar: calendar)
        XCTAssertEqual(day.duration, 23 * 3600)
        let value = ActivityInterval(identity: ActivityIdentity(bundleID: "a", appName: "A"),
            span: TimeSpan(start: day.end.addingTimeInterval(-10), end: day.end.addingTimeInterval(10)))
        let first = MetricsAggregator.report(activity: [value], sessions: [], rules: [], range: day)
        let next = MetricsAggregator.report(activity: [value], sessions: [], rules: [], range: MetricsAggregator.day(containing: day.end, calendar: calendar))
        XCTAssertEqual(first.screenSeconds, 10); XCTAssertEqual(next.screenSeconds, 10)
    }
    func testWeekContainsSevenLocalDays() {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "America/Bogota")!
        let week = MetricsAggregator.week(containing: start, calendar: calendar)
        XCTAssertEqual(calendar.dateComponents([.day], from: week.start, to: week.end).day, 7)
    }
    func testCSVQuotesEscapesAndNeutralizesFormulas() {
        XCTAssertEqual(CSVExporter.escape("a,\"b\""), "\"a,\"\"b\"\"\"")
        XCTAssertEqual(CSVExporter.escape("=SUM(1)"), "\"'=SUM(1)\"")
        let csv = CSVExporter.activity([interval(0, duration: 10, domain: "a.com")], rules: [])
        XCTAssertTrue(csv.contains("a.com")); XCTAssertTrue(csv.contains("10.000")); XCTAssertTrue(csv.hasSuffix("\r\n"))
    }
    func testUnionDoesNotCountOverlappingFocusSegmentsTwice() {
        let spans = [TimeSpan(start: start, end: start.addingTimeInterval(20)), TimeSpan(start: start.addingTimeInterval(10), end: start.addingTimeInterval(30))]
        XCTAssertEqual(MetricsAggregator.union(spans).reduce(0) { $0 + $1.duration }, 30)
    }
}
