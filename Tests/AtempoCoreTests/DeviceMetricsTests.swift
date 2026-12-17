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
}
