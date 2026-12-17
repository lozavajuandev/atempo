import XCTest
import AtempoCore
@testable import Atempo

final class AscentTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_700_000_000)
    private let config = TimerConfiguration(focus: 60)

    func testClimbFollowsActiveTimeAndHoldsTheSummit() {
        var timer = PomodoroEngine()
        XCTAssertEqual(AscentTrail.progress(timer, at: 0), 0)
        timer.start(configuration: config, at: start, monotonic: 100)
        XCTAssertEqual(AscentTrail.progress(timer, at: 115), 0.25)
        timer.pause(at: start.addingTimeInterval(30), monotonic: 130)
        XCTAssertEqual(AscentTrail.progress(timer, at: 230), 0.5)
        timer.resume(at: start.addingTimeInterval(130), monotonic: 230)
        XCTAssertEqual(AscentTrail.progress(timer, at: 245), 0.75)
        XCTAssertNotNil(timer.tick(at: start.addingTimeInterval(160), monotonic: 260))
        XCTAssertEqual(AscentTrail.progress(timer, at: 270), 1)
        timer.start(kind: .focus, configuration: config, at: start.addingTimeInterval(180), monotonic: 280)
        XCTAssertEqual(AscentTrail.progress(timer, at: 280), 0)
        XCTAssertEqual(timer.end(at: start.addingTimeInterval(190), monotonic: 290)?.completed, false)
        XCTAssertEqual(AscentTrail.progress(timer, at: 300), 0)
    }

    func testWidgetTimeAndSnapshotBoundaries() throws {
        let active = TimerDisplay(title: "Focus", duration: 60, remaining: 60,
                                  deadline: start.addingTimeInterval(60), paused: false)
        var later = TimerDisplay(title: "Focus", duration: 60, remaining: 30,
                                 deadline: active.deadline, paused: false)
        XCTAssertTrue(active.matches(later))
        later.appearance = .light
        XCTAssertFalse(active.matches(later))
        let themed = try JSONEncoder().encode(later)
        XCTAssertEqual(try JSONDecoder().decode(TimerDisplay.self, from: themed).appearance, .light)
        XCTAssertNil(try JSONDecoder().decode(TimerDisplay.self, from: JSONEncoder().encode(active)).appearance)
        XCTAssertEqual(active.progress(at: start.addingTimeInterval(15)), 0.25)
        XCTAssertEqual(active.seconds(at: start.addingTimeInterval(90)), 0)
        later = TimerDisplay(title: "Focus", duration: 60, remaining: 30, deadline: nil, paused: true)
        XCTAssertFalse(active.matches(later))
        XCTAssertEqual(later.progress(at: start.addingTimeInterval(90)), 0.5)
        let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(active)) as? [String: Any])
        XCTAssertEqual(Set(fields.keys), ["title", "duration", "remaining", "deadline", "paused"])
    }

    func testWalkerAlwaysClimbsAndFitsInView() {
        var previous = 1.0
        for n in 0...1000 {
            let x = AscentTrail.start + (AscentTrail.summit - AscentTrail.start) * Double(n) / 1000
            let y = AscentTrail.altitudeY(x)
            XCTAssertLessThan(y, previous)
            XCTAssertGreaterThan(y, 0.19)
            previous = y
        }
    }

    @MainActor func testMenuMarkUsesNativeTintAndFitsStatusBar() {
        XCTAssertTrue(AtempoMark.menuImage.isTemplate)
        XCTAssertEqual(AtempoMark.menuImage.size, CGSize(width: 22, height: 16))
    }
}
