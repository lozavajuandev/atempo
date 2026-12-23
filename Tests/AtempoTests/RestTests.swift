import AtempoCore
import SwiftUI
import XCTest
@testable import Atempo

final class RestTests: XCTestCase {
    /// An open session ends when the person says so, which lets these tests run without waiting.
    @MainActor private func focused(_ change: (inout Preferences) -> Void = { _ in }) -> AppModel {
        let model = AppModel(development: true)
        XCTAssertTrue(model.finishOnboarding(nil))
        model.changePreferences { $0.timer = TimerConfiguration(focus: 0, shortBreak: 60, longBreak: 900, rounds: 2); change(&$0) }
        model.startFocus()
        return model
    }

    @MainActor func testFocusLeadsToItsBreakAndWaitsForThePersonAfterwards() {
        let model = focused()
        XCTAssertNil(model.rest)
        model.end()
        XCTAssertEqual(model.rest, .resting)
        XCTAssertEqual(model.timer.session?.kind, .shortBreak)
        XCTAssertEqual(model.timer.session?.plannedDuration, 60)
        XCTAssertFalse(model.canPostponeRest, "Nothing to add to a session without a limit")
        model.hideRest()
        XCTAssertNil(model.rest)
        XCTAssertEqual(model.timer.phase, .running, "The break goes on without its screen")
        model.end()
        XCTAssertNil(model.rest)
        XCTAssertEqual(model.timer.phase, .ready)
    }

    @MainActor func testLunchHoldsTheSessionUntilThePersonIsBack() {
        let model = focused { $0.lunchMinutes = 45 }
        let session = model.timer.session?.id
        model.leave(.lunch)
        XCTAssertEqual(model.rest, .away)
        XCTAssertEqual(model.timer.phase, .paused)
        XCTAssertEqual(model.timer.absence?.planned, 2700)
        model.extendAbsence(minutes: 15)
        XCTAssertEqual(model.timer.absence?.planned, 3600)
        model.hideRest()
        XCTAssertNil(model.rest)
        XCTAssertNotNil(model.timer.absence, "Hiding the screen does not end lunch")
        model.goOn()
        XCTAssertNil(model.timer.absence)
        XCTAssertNil(model.rest)
        XCTAssertEqual(model.timer.phase, .running)
        XCTAssertEqual(model.timer.session?.id, session)

        // From the screen, being back comes first and focus only when asked.
        model.leave(.lunch)
        model.comeBack()
        XCTAssertEqual(model.rest, .back)
        XCTAssertEqual(model.timer.phase, .paused)
        model.goOn()
        XCTAssertNil(model.rest)
        XCTAssertEqual(model.timer.phase, .running)
        XCTAssertTrue(model.sessions.isEmpty, "Lunch is not a session")
    }

    @MainActor func testABreakCanBecomeLunchAndAForgottenOneEnds() {
        let model = focused()
        model.end()
        XCTAssertEqual(model.rest, .resting)
        model.leave(.lunch)
        XCTAssertEqual(model.rest, .away)
        XCTAssertEqual(model.timer.phase, .ready)
        model.watchAbsence(at: Date().addingTimeInterval(3700))
        XCTAssertEqual(model.rest, .away, "It asks, but never leaves by itself")
        XCTAssertEqual(model.timer.phase, .ready, "Nothing starts by itself")
        model.watchAbsence(at: Date().addingTimeInterval(Absence.limit + 1))
        XCTAssertNil(model.rest)
        XCTAssertNil(model.timer.absence)

        // With breaks that stay in the menu bar, so does lunch. The breath still comes before a new session.
        let quiet = AppModel(development: true)
        XCTAssertTrue(quiet.finishOnboarding(nil))
        quiet.changePreferences { $0.rest.style = .quiet; $0.guidedStart = true }
        quiet.leave(.lunch)
        XCTAssertNil(quiet.rest)
        XCTAssertNotNil(quiet.timer.absence)
        quiet.goOn()
        XCTAssertNil(quiet.timer.absence)
        XCTAssertNotNil(quiet.breath)
    }

    @MainActor func testAfterLunchLeavingIsBeingAway() {
        let model = focused { $0.afkMinutes = 30 }
        XCTAssertEqual(model.leaving, .lunch)
        // Stepping out before lunch keeps it for later.
        model.leave(.afk)
        XCTAssertEqual(model.rest, .away)
        XCTAssertEqual(model.timer.absence?.planned, 1800)
        model.comeBack()
        XCTAssertEqual(model.rest, .back)
        XCTAssertEqual(model.leaving, .lunch)
        // Nobody came back from this one, so it ends by itself. It was still the lunch of the day.
        model.leave(.lunch)
        XCTAssertEqual(model.leaving, .lunch, "Still eating")
        model.watchAbsence(at: Date().addingTimeInterval(Absence.limit + 1))
        XCTAssertNil(model.timer.absence)
        XCTAssertEqual(model.leaving, .afk)
        // The same button now leaves without lunch, also from a break.
        model.resume()
        model.end()
        XCTAssertEqual(model.rest, .resting)
        model.leave(model.leaving)
        XCTAssertEqual(model.rest, .away)
        XCTAssertEqual(model.timer.absence?.reason, .afk)
    }

    @MainActor func testSkippingGoesStraightToFocusAndKeepsTheCycle() {
        let model = focused()
        model.end()
        model.skipRest()
        XCTAssertNil(model.rest)
        XCTAssertEqual(model.timer.session?.kind, .focus)
        model.end()
        XCTAssertEqual(model.timer.session?.kind, .longBreak)
        XCTAssertEqual(model.rest, .resting)
        model.skipRest()
        model.end()
        XCTAssertEqual(model.timer.session?.kind, .shortBreak)
        XCTAssertEqual(model.sessions.filter { $0.kind == .focus && $0.completed }.count, 3)
    }

    @MainActor func testTheNextBreathStaysOnTheBreakScreen() {
        let model = focused { $0.guidedStart = true }
        model.startFocus() // Skips the first breath.
        model.end()
        model.skipRest()
        XCTAssertEqual(model.rest, .ready)
        XCTAssertNotNil(model.breath)
        model.cancelBreath()
        XCTAssertEqual(model.rest, .ready)
        XCTAssertEqual(model.timer.phase, .ready)
        model.startFocus()
        model.startFocus()
        XCTAssertNil(model.rest)
        XCTAssertEqual(model.timer.session?.kind, .focus)
    }

    @MainActor func testOtherStylesLeaveTheScreenAlone() {
        var model = focused { $0.rest.style = .quiet }
        model.end()
        XCTAssertNil(model.rest)
        XCTAssertEqual(model.timer.session?.kind, .shortBreak)
        model = focused { $0.rest.style = .manual }
        model.end()
        XCTAssertNil(model.rest)
        XCTAssertEqual(model.timer.phase, .ready)
        XCTAssertEqual(model.timer.nextKind, .shortBreak)
    }

    @MainActor func testEndingEarlyAndSamplesNeverStartABreak() {
        let model = focused { $0.timer.focus = 1500 }
        model.end()
        XCTAssertNil(model.rest)
        XCTAssertEqual(model.timer.phase, .ready)
        model.showRestSample()
        XCTAssertNotNil(model.rest)
        model.skipRest()
        XCTAssertNil(model.rest)
        XCTAssertEqual(model.timer.phase, .ready)
    }

    @MainActor func testASampleClosesWhenItsTimeIsUp() {
        let model = focused()
        model.showRestSample()
        model.closeSample(at: Date().addingTimeInterval(30))
        XCTAssertNotNil(model.rest)
        model.closeSample(at: Date().addingTimeInterval(61))
        XCTAssertNil(model.rest)
        XCTAssertEqual(model.timer.phase, .running)
        model.end()
        model.closeSample(at: .distantFuture)
        XCTAssertEqual(model.rest, .resting, "A real break never closes as a sample")
    }

    /// A fade can stop halfway on a locked display. The panel must not stay there unseen, nor come back while closing.
    @MainActor func testACoverNeverStaysTransparent() async throws {
        let frame = NSRect(x: -9000, y: -9000, width: 200, height: 100)
        let shown = CoverPanel(over: frame, title: "Break", appearance: .system, content: Text("Break"))
        shown.orderFrontRegardless()
        shown.fadeIn(0.05)
        let closed = CoverPanel(over: frame, title: "Break", appearance: .system, content: Text("Break"))
        closed.orderFrontRegardless()
        closed.fadeIn(0.05)
        closed.fadeOut(0.01)
        try await Task.sleep(for: .seconds(0.4))
        XCTAssertEqual(shown.alphaValue, 1)
        XCTAssertFalse(closed.isVisible)
        shown.orderOut(nil)
    }

    /// Whichever part of a boot is on the ground stays there while he moves over it.
    func testAPlantedFootNeverSlides() {
        let slope = { (x: Double) in -0.6 * x }
        var planted = 0
        for index in 0..<400 {
            let step = 0.005, time = Double(index) * step, travelled = HikerPose.distance * step / HikerPose.cycle
            let turn = (time / HikerPose.cycle).truncatingRemainder(dividingBy: 1)
            guard turn + 0.01 < HikerPose.stance else { continue }
            let contact = { (time: Double) -> CGPoint in
                let leg = HikerPose(elapsed: time, pace: 1, seated: 0, ground: slope).near
                // Heel first, then the ball of the foot. Both are 6 below the ankle.
                let part = HikerPose.roll((time / HikerPose.cycle).truncatingRemainder(dividingBy: 1)) > 0 ? 7.0 : -3.5
                return CGPoint(x: leg.ankle.x + part * cos(leg.pitch) - 6 * sin(leg.pitch), y: leg.ankle.y + part * sin(leg.pitch) + 6 * cos(leg.pitch))
            }
            let before = contact(time), after = contact(time + step)
            guard HikerPose.roll(turn) * HikerPose.roll(turn + step / HikerPose.cycle) > 0 else { continue }
            planted += 1
            XCTAssertEqual(before.x - after.x, travelled, accuracy: 0.02)
        }
        XCTAssertGreaterThan(planted, 100)
    }

    /// Bones keep their length and nothing jumps, walking uphill, stopping or sitting down.
    func testTheHikerMovesWithoutJerksOnEverySlope() {
        for slope in [-0.9, -0.4, 0, 0.5] {
            // His stone is always on the way up.
            for (pace, seated) in [(1.0, 0.0), (0.4, 0.0), (0.0, 0.5), (0.0, 1.0)] where slope <= 0 || seated == 0 {
                var last: HikerPose?
                for index in 0...600 {
                    let pose = HikerPose(elapsed: Double(index) / 100, pace: pace, seated: seated) { slope * $0 }
                    for leg in [pose.near, pose.far] {
                        XCTAssertEqual(hypot(leg.knee.x - pose.hip.x, leg.knee.y - pose.hip.y), HikerPose.thigh, accuracy: 0.6)
                        XCTAssertEqual(hypot(leg.knee.x - leg.ankle.x, leg.knee.y - leg.ankle.y), HikerPose.shin, accuracy: 0.6)
                    }
                    if let last {
                        for (a, b) in [(last.near.ankle, pose.near.ankle), (last.far.knee, pose.far.knee), (last.hand, pose.hand), (last.tip, pose.tip), (last.hip, pose.hip)] {
                            XCTAssertLessThan(hypot(a.x - b.x, a.y - b.y), 1.6)
                        }
                    }
                    last = pose
                }
            }
        }
    }

    @MainActor func testPausingABreakGivesTheScreenBack() {
        let model = focused()
        model.end()
        model.pause()
        XCTAssertNil(model.rest)
        model.resume()
        XCTAssertEqual(model.rest, .resting)
    }

    func testRhythmAndBreaksRoundTripAndOldSettingsKeepTheirCycle() throws {
        var settings = try JSONDecoder().decode(Preferences.self, from: Data(#"{"timer":{"focus":1500,"shortBreak":300,"longBreak":900}}"#.utf8))
        XCTAssertEqual(settings.timer.rounds, 4)
        XCTAssertEqual(settings.rest, RestPlan())
        let profile = FocusProfile(name: "Study")
        settings.profiles = [profile]
        settings.selectedProfileID = profile.id
        settings.setRhythm(settings.timerConfiguration)
        XCTAssertEqual(settings.selectedProfile, profile, "Nothing changed")
        settings.setRhythm(TimerConfiguration(focus: 1500, shortBreak: 60, longBreak: 900, rounds: 3))
        settings.rest = RestPlan(style: .quiet, notice: 60, continues: true)
        XCTAssertNil(settings.selectedProfileID)
        XCTAssertEqual(settings.profiles, [profile])
        let copy = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(copy.timer, settings.timer)
        XCTAssertEqual(copy.rest, settings.rest)
        XCTAssertThrowsError(try JSONDecoder().decode(Preferences.self, from: Data(#"{"timer":{"focus":1500,"shortBreak":300,"longBreak":900,"rounds":-1}}"#.utf8)))
        XCTAssertThrowsError(try JSONDecoder().decode(Preferences.self, from: Data(#"{"rest":{"style":"screen","notice":-5,"continues":false}}"#.utf8)))
    }

    func testTheHikerWalksInWithoutSlidingAndThenSits() {
        XCTAssertEqual(RestWalk.x(at: -1), RestWalk.start)
        var x = RestWalk.start, steps = 0.0
        for n in 0...200 {
            let time = Double(n) * 0.05
            XCTAssertGreaterThanOrEqual(RestWalk.x(at: time), x)
            XCTAssertLessThan(RestWalk.x(at: time) - x, 0.0025, "No jumps between frames")
            XCTAssertGreaterThanOrEqual(RestWalk.steps(at: time), steps)
            x = RestWalk.x(at: time); steps = RestWalk.steps(at: time)
            XCTAssertTrue(RestWalk.pace(at: time) == 0 || RestWalk.seated(at: time) == 0, "He stops before sitting down")
        }
        XCTAssertEqual(x, RestWalk.stop, accuracy: 1e-9)
        XCTAssertEqual(RestWalk.seated(at: 10), 1)
        XCTAssertLessThan(RestWalk.stop, AscentTrail.summit)
    }
}
