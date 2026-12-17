import XCTest
@testable import AtempoCore

final class FocusProfileTests: XCTestCase {
    func testSessionSnapshotSurvivesProfileEditPauseAndRecovery() throws {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        var profile = FocusProfile(name: "Study", timer: TimerConfiguration(focus: 3000))
        var engine = PomodoroEngine()
        engine.start(configuration: TimerConfiguration(), at: start, monotonic: 100, profile: profile)
        profile.name = "Reading"; profile.timer.focus = 600
        _ = engine.pause(at: start.addingTimeInterval(60), monotonic: 160)
        let data = try JSONEncoder().encode(engine.snapshot(at: start.addingTimeInterval(60), monotonic: 160))
        var recovered = PomodoroEngine(snapshot: try JSONDecoder().decode(TimerSnapshot.self, from: data))
        XCTAssertEqual(recovered.session?.profile?.name, "Study")
        XCTAssertEqual(recovered.session?.plannedDuration, 3000)
        recovered.resume(at: start.addingTimeInterval(100), monotonic: 1000)
        let completed = recovered.tick(at: start.addingTimeInterval(3040), monotonic: 3940)
        XCTAssertEqual(completed?.profile?.timer.focus, 3000)
        XCTAssertEqual(completed?.elapsed, 3000)
        XCTAssertEqual(recovered.phase, .ready)
    }
    func testLegacySessionAndCheckpointDecodeWithoutProfile() throws {
        let legacy = Data("{\"id\":\"11111111-1111-1111-1111-111111111111\",\"kind\":\"focus\",\"startedAt\":0,\"plannedDuration\":1500,\"segments\":[],\"completed\":false}".utf8)
        let session = try JSONDecoder().decode(FocusSession.self, from: legacy)
        XCTAssertNil(session.profile)
        let checkpoint = Data(("{\"session\":" + String(decoding: legacy, as: UTF8.self) + ",\"completedFocusCount\":2,\"nextKind\":\"focus\"}").utf8)
        let engine = PomodoroEngine(snapshot: try JSONDecoder().decode(TimerSnapshot.self, from: checkpoint))
        XCTAssertEqual(engine.phase, .paused); XCTAssertEqual(engine.completedFocusCount, 2)
    }
    func testValidationAndCSVProfileFields() {
        XCTAssertFalse(FocusProfile(name: "  ").isValid)
        XCTAssertFalse(FocusProfile(name: String(repeating: "a", count: 41)).isValid)
        var profile = FocusProfile(name: "=Study, reading")
        XCTAssertTrue(profile.isValid)
        let session = FocusSession(kind: .focus, startedAt: Date(timeIntervalSince1970: 0), plannedDuration: 1500, profile: profile)
        let csv = CSVExporter.sessions([session])
        XCTAssertTrue(csv.contains("completed,profile_id,profile_name"))
        XCTAssertTrue(csv.contains(profile.id.uuidString)); XCTAssertTrue(csv.contains("\"'=Study, reading\""))
        profile.timer.focus = .nan
        XCTAssertFalse(profile.isValid)
    }
}
