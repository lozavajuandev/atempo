import XCTest
import AtempoCore

final class DeviceMetricsTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_700_000_000)
    private func span(_ a: Double, _ b: Double) -> TimeSpan {
        TimeSpan(start: start.addingTimeInterval(a), end: start.addingTimeInterval(b))
    }
    private var range: DateInterval { DateInterval(start: start, duration: 120) }
    private func app(_ a: Double, _ b: Double) -> ActivityInterval {
        ActivityInterval(identity: ActivityIdentity(bundleID: "com.private", appName: "Secret", domain: "private.example"),
                         span: span(a, b))
    }
    private func timer(_ segments: [TimeSpan], kind: SessionKind = .focus) -> FocusSession {
        FocusSession(kind: kind, startedAt: start, plannedDuration: 120, segments: segments)
    }

    func testOverlapRetriesPausesAndWindowEdges() {
        let first = DeviceMetrics(activity: [app(-5, 50), app(50, 60)],
            sessions: [timer([span(0, 30), span(50, 80)])], rules: [], range: range)
        let second = DeviceMetrics(activity: [app(40, 90)], sessions: [timer([span(60, 180)]),
            timer([span(30, 50)], kind: .shortBreak)], rules: [], range: range)
        let result = DeviceMetrics.combined([first, second, first], in: range)
        XCTAssertEqual(result.activeSeconds, 90)
        XCTAssertEqual(result.focusSeconds, 100)
        XCTAssertEqual(result.focus, [span(0, 30), span(50, 120)])
        XCTAssertEqual(DeviceMetrics.combined([first, second], in: DateInterval(start: start, duration: 45)).focusSeconds, 30)
    }

    func testPhoneEarlyExitAndMidnight() throws {
        let midnight = Date(timeIntervalSince1970: 1_728_000_000)
        let window = FocusWindow(start: midnight.addingTimeInterval(-300), minutes: 25, shield: "focus-1")
        XCTAssertNil(window.session(through: window.start))
        let early = try XCTUnwrap(window.session(through: midnight.addingTimeInterval(60)))
        XCTAssertFalse(early.completed)
        XCTAssertEqual(early.elapsed, 360)
        let session = try XCTUnwrap(window.session(through: window.end.addingTimeInterval(200)))
        XCTAssertTrue(session.completed)
        XCTAssertEqual(session.elapsed, 1500)
        let today = DateInterval(start: midnight, duration: 86400)
        let result = DeviceMetrics(activity: [], sessions: [session], rules: [], range: today)
        XCTAssertEqual(result.focusSeconds, 1200)
        XCTAssertEqual(result.activeSeconds, 0)
    }

    func testExclusionsAndPayloadPrivacy() throws {
        let excluded = TrackingRule(kind: .app, value: "com.private", category: .other, excluded: true)
        XCTAssertEqual(DeviceMetrics(activity: [app(0, 20)], sessions: [], rules: [excluded], range: range).activeSeconds, 0)
        let metrics = DeviceMetrics(activity: [app(0, 20)], sessions: [timer([span(0, 15)])], rules: [], range: range)
        let data = try JSONEncoder().encode(metrics)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: [[String: Double]]])
        XCTAssertEqual(Set(object.keys), ["active", "focus"])
        for item in object.values.flatMap({ $0 }) { XCTAssertEqual(Set(item.keys), ["start", "end"]) }
    }

    func testDayAddsOtherDevicesAndCountsOverlapsOnce() {
        let calendar = Calendar(identifier: .gregorian)
        let midnight = calendar.startOfDay(for: start)
        let now = midnight.addingTimeInterval(4 * 3600)
        func focus(_ from: Double, _ to: Double) -> FocusSession {
            timer([TimeSpan(start: midnight.addingTimeInterval(from * 60), end: midnight.addingTimeInterval(to * 60))])
        }
        let week = DateInterval(start: midnight.addingTimeInterval(-86400), end: now)
        // Yesterday's minutes, 60 that partly overlap with this device and 30 that are its own.
        let mac = DeviceMetrics(activity: [], sessions: [focus(-90, -30), focus(20, 80), focus(100, 130)], rules: [], range: week, platform: "mac")
        let day = DailyFocus(sessions: [focus(0, 45)], others: [mac], reference: 120, now: now, calendar: calendar)
        XCTAssertEqual(day.here, 45)
        XCTAssertEqual(day.elsewhere, 65)
        XCTAssertEqual(day.minutes, 110)
        XCTAssertFalse(day.reached)
        XCTAssertTrue(DailyFocus(sessions: [focus(0, 45)], others: [mac], reference: 90, now: now, calendar: calendar).reached)
        let covered = DailyFocus(sessions: [focus(20, 80)], others: [DeviceMetrics(activity: [], sessions: [focus(20, 80)], rules: [], range: week)],
                                 reference: 0, now: now, calendar: calendar)
        XCTAssertEqual(covered.elsewhere, 0)
        XCTAssertEqual(covered.minutes, 60)
    }

    func testLatestDailyGoalWinsAcrossDevices() throws {
        let unset = DailyGoal()
        let legacy = DailyGoal(minutes: 90)
        XCTAssertEqual(DailyGoal.latest([unset, legacy]), legacy)
        let chosen = unset.changing(to: 480, at: start.addingTimeInterval(0.4))
        XCTAssertEqual(chosen.changed, start)
        XCTAssertEqual(DailyGoal.latest([legacy, chosen, unset]), chosen)
        // Choosing again within the same second, or after a device with a fast clock, still counts as newer.
        let open = chosen.changing(to: 0, at: start.addingTimeInterval(-600))
        XCTAssertEqual(DailyGoal.latest([open, chosen]), open)
        XCTAssertEqual(chosen.changing(to: 480, at: start.addingTimeInterval(60)), chosen)
        XCTAssertEqual(chosen.changing(to: 5, at: start), chosen)
        XCTAssertNil(DailyGoal.latest([DailyGoal(minutes: 9000, changed: start)]))
        let metrics = DeviceMetrics(activity: [], sessions: [], rules: [], range: range, goal: chosen, platform: "watch")
        XCTAssertEqual(try JSONDecoder().decode(DeviceMetrics.self, from: JSONEncoder().encode(metrics)), metrics)
        let older = try JSONDecoder().decode(DeviceMetrics.self, from: Data(#"{"active":[],"focus":[]}"#.utf8))
        XCTAssertNil(older.goal)
    }
}
