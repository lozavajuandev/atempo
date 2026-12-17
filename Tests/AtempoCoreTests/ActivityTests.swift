import XCTest
@testable import AtempoCore

final class ActivityTests: XCTestCase {
    let start = Date(timeIntervalSince1970: 1_700_000_000)
    let app = ActivityIdentity(bundleID: "com.test.Editor", appName: "Editor")
    func sample(_ monitor: inout ActivityMonitor, seconds: Double, identity: ActivityIdentity?, idle: Double = 0, available: Bool = true) {
        monitor.sample(identity: identity, at: start.addingTimeInterval(seconds), monotonic: seconds,
            idleSeconds: idle, idleThreshold: 10, available: available)
    }
    func testSwitchProducesOneForegroundStream() {
        var monitor = ActivityMonitor()
        sample(&monitor, seconds: 0, identity: app)
        sample(&monitor, seconds: 2, identity: app)
        let browser = ActivityIdentity(bundleID: "browser", appName: "Browser", domain: "example.com")
        sample(&monitor, seconds: 4, identity: browser)
        sample(&monitor, seconds: 6, identity: browser)
        XCTAssertEqual(monitor.intervals.count, 2)
        XCTAssertEqual(monitor.intervals.reduce(0) { $0 + $1.span.duration }, 6)
        XCTAssertEqual(monitor.intervals[0].span.end, monitor.intervals[1].span.start)
    }
    func testIdleTrimsSinceLastInputAcrossAppSwitches() {
        var monitor = ActivityMonitor()
        sample(&monitor, seconds: 0, identity: app)
        for i in 1...12 { sample(&monitor, seconds: Double(i), identity: app, idle: Double(max(0, i - 2))) }
        XCTAssertEqual(monitor.intervals.reduce(0) { $0 + $1.span.duration }, 2)
        sample(&monitor, seconds: 13, identity: app, idle: 0)
        sample(&monitor, seconds: 14, identity: app)
        XCTAssertEqual(monitor.intervals.reduce(0) { $0 + $1.span.duration }, 3)
    }
    func testInactiveAndDelayedSamplesDoNotInventTime() {
        var monitor = ActivityMonitor()
        sample(&monitor, seconds: 0, identity: app)
        sample(&monitor, seconds: 2, identity: app, available: false)
        sample(&monitor, seconds: 4, identity: app)
        sample(&monitor, seconds: 100, identity: app)
        XCTAssertTrue(monitor.intervals.isEmpty)
        sample(&monitor, seconds: 102, identity: app)
        XCTAssertEqual(monitor.intervals.first?.span.duration, 2)
    }
    func testDrainSplitsTailWithoutDoubleCounting() {
        var monitor = ActivityMonitor()
        for i in 0...10 { sample(&monitor, seconds: Double(i), identity: app) }
        let committed = monitor.drain(before: start.addingTimeInterval(4))
        XCTAssertEqual(committed.reduce(0) { $0 + $1.span.duration }, 4)
        XCTAssertEqual(monitor.intervals.reduce(0) { $0 + $1.span.duration }, 6)
        XCTAssertNotEqual(committed.first?.id, monitor.intervals.first?.id)
    }
    func testClockJumpProducesGap() {
        var monitor = ActivityMonitor()
        sample(&monitor, seconds: 0, identity: app)
        monitor.sample(identity: app, at: start.addingTimeInterval(3602), monotonic: 2,
            idleSeconds: 0, idleThreshold: 10, available: true)
        XCTAssertTrue(monitor.intervals.isEmpty)
    }
    func testCheckpointFragmentsCoalesceWithoutMergingGaps() {
        let intervals = [
            ActivityInterval(identity: app, span: TimeSpan(start: start, end: start.addingTimeInterval(15))),
            ActivityInterval(identity: app, span: TimeSpan(start: start.addingTimeInterval(15), end: start.addingTimeInterval(30))),
            ActivityInterval(identity: app, span: TimeSpan(start: start.addingTimeInterval(40), end: start.addingTimeInterval(50)))
        ]
        let merged = ActivityInterval.coalesced(Array(intervals.reversed()))
        XCTAssertEqual(merged.count, 2)
        XCTAssertEqual(merged.first?.span.duration, 30)
        XCTAssertEqual(merged.reduce(0) { $0 + $1.span.duration }, 40)
    }
    func testHostnameStripsSensitiveURLParts() {
        XCTAssertEqual(ActivityIdentity.hostname(from: "https://www.Example.com/private?token=secret#data"), "example.com")
        XCTAssertNil(ActivityIdentity.hostname(from: "file:///Users/private.txt"))
        XCTAssertNil(ActivityIdentity.hostname(from: "chrome://settings"))
    }
    func testDomainCategoryOverridesBrowserAndAppExclusionWins() {
        let browser = ActivityIdentity(bundleID: "Browser", appName: "Browser", domain: "example.com")
        let rules = [TrackingRule(kind: .app, value: "browser", category: .other, excluded: true),
            TrackingRule(kind: .domain, value: "example.com", category: .work)]
        XCTAssertEqual(RuleResolver.category(for: browser, rules: rules), .work)
        XCTAssertTrue(RuleResolver.isExcluded(browser, rules: rules))
    }
}
