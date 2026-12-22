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

    func testThePointerReadsTheTrailTheWalkerFollows() throws {
        for planned in [1500.0, 0] {
            for elapsed in [0.0, 60, 700, 1500] {
                XCTAssertEqual(AscentTrail.elapsed(at: AscentTrail.climbed(elapsed, planned: planned), planned: planned), elapsed, accuracy: 0.001)
            }
        }
        XCTAssertTrue(AscentTrail.elapsed(at: 1, planned: 0).isFinite)
        for part in [0.0, 0.3, 1] {
            let feet = TripMap.point(TripMap.trail(part))
            XCTAssertEqual(try XCTUnwrap(TripMap.progress(at: feet)), part, accuracy: 0.001)
            XCTAssertNil(TripMap.progress(at: CGPoint(x: feet.x, y: feet.y - 80)), "The sky is not the trail")
        }
        XCTAssertNil(TripMap.progress(at: CGPoint(x: 0, y: TripMap.point(TripMap.trail(0)).y)))
    }

    func testPullingTheFlagMovesFiveMinutesAtATime() {
        XCTAssertEqual(TripMap.minutes(pulled: CGSize(width: 4, height: -5)), 0)
        XCTAssertEqual(TripMap.minutes(pulled: CGSize(width: 0, height: -11)), 5)
        XCTAssertEqual(TripMap.minutes(pulled: CGSize(width: 12, height: -12)), 10)
        XCTAssertEqual(TripMap.minutes(pulled: CGSize(width: 0, height: 24)), -10)
        XCTAssertEqual(TripMap.minutes(pulled: CGSize(width: 900, height: -900)), 60)
        XCTAssertEqual(TripMap.stretch(0), 0)
        XCTAssertLessThan(TripMap.stretch(60), 30)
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

    func testOpenSessionClimbsWithoutArrivingAndWidgetCountsUp() throws {
        var timer = PomodoroEngine()
        timer.start(configuration: TimerConfiguration(focus: 0), at: start, monotonic: 0)
        XCTAssertEqual(AscentTrail.progress(timer, at: 2700), 0.5)
        XCTAssertLessThan(AscentTrail.progress(timer, at: 40_000), 1)
        let running = TimerDisplay(title: "Focus", duration: 0, remaining: 60, deadline: nil, paused: false, since: start)
        XCTAssertEqual(running.seconds(at: start.addingTimeInterval(4000)), 4000)
        XCTAssertEqual(running.progress(at: start.addingTimeInterval(2700)), 0.5)
        let later = TimerDisplay(title: "Focus", duration: 0, remaining: 90, deadline: nil, paused: false, since: start.addingTimeInterval(0.2))
        XCTAssertTrue(running.matches(later))
        let paused = TimerDisplay(title: "Focus", duration: 0, remaining: 90, deadline: nil, paused: true)
        XCTAssertFalse(running.matches(paused))
        XCTAssertEqual(paused.seconds(at: start.addingTimeInterval(4000)), 90)
        XCTAssertEqual([0, 1500, 3599, 3600, 45_296].map { TimeInterval($0).clock }, ["00:00", "25:00", "59:59", "1:00:00", "12:34:56"])
    }
}
