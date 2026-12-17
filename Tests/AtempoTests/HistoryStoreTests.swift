import XCTest
import SwiftData
import AtempoCore
@testable import Atempo

final class HistoryStoreTests: XCTestCase {
    func testCheckpointRecoveryTrimsIdleTailAndRestoresTimerPaused() async throws {
        try await MainActor.run {
            let store = try HistoryStore(inMemory: true)
            let start = Date(timeIntervalSince1970: 1_700_000_000)
            let identity = ActivityIdentity(bundleID: "editor", appName: "Editor")
            let interval = ActivityInterval(identity: identity, span: TimeSpan(start: start, end: start.addingTimeInterval(120)))
            var engine = PomodoroEngine()
            engine.start(configuration: TimerConfiguration(), at: start, monotonic: 0)
            try store.checkpoint(final: [], provisional: [interval], snapshot: engine.snapshot(at: start.addingTimeInterval(120), monotonic: 120))
            let recovered = try store.recover(idleCutoff: start.addingTimeInterval(30))
            XCTAssertEqual(try store.activity().first?.span.duration, 30)
            XCTAssertEqual(PomodoroEngine(snapshot: recovered).phase, .paused)
            XCTAssertEqual(PomodoroEngine(snapshot: recovered).elapsed(at: 9999), 120)
        }
    }
    func testCheckpointReplacesProvisionalRowsWithoutDuplicates() async throws {
        try await MainActor.run {
            let store = try HistoryStore(inMemory: true)
            let start = Date(timeIntervalSince1970: 1_700_000_000)
            let identity = ActivityIdentity(bundleID: "editor", appName: "Editor")
            let id = UUID()
            let snapshot = PomodoroEngine().snapshot(at: start, monotonic: 0)
            try store.checkpoint(final: [], provisional: [ActivityInterval(id: id, identity: identity, span: TimeSpan(start: start, end: start.addingTimeInterval(10)))], snapshot: snapshot)
            try store.checkpoint(final: [], provisional: [ActivityInterval(id: id, identity: identity, span: TimeSpan(start: start, end: start.addingTimeInterval(20)))], snapshot: snapshot)
            XCTAssertEqual(try store.activity(includeProvisional: true).count, 1)
            XCTAssertEqual(try store.activity(includeProvisional: true).first?.span.duration, 20)
            try store.checkpoint(final: [ActivityInterval(id: id, identity: identity, span: TimeSpan(start: start, end: start.addingTimeInterval(20)))], provisional: [], snapshot: snapshot)
            XCTAssertEqual(try store.activity().count, 1)
        }
    }
    func testDateRangeDeletionSplitsIntervalsAndRemovesOverlappingSessions() async throws {
        try await MainActor.run {
            let store = try HistoryStore(inMemory: true)
            let start = Date(timeIntervalSince1970: 1_700_000_000)
            let identity = ActivityIdentity(bundleID: "editor", appName: "Editor")
            let interval = ActivityInterval(identity: identity, span: TimeSpan(start: start, end: start.addingTimeInterval(100)))
            let session = FocusSession(kind: .focus, startedAt: start, plannedDuration: 100,
                segments: [interval.span], endedAt: interval.span.end, completed: true)
            try store.checkpoint(final: [interval], provisional: [], snapshot: PomodoroEngine().snapshot(at: start, monotonic: 0), finished: [session])
            try store.deleteHistory(in: DateInterval(start: start.addingTimeInterval(30), duration: 40))
            let remaining = try store.activity()
            XCTAssertEqual(remaining.count, 2)
            XCTAssertEqual(remaining.reduce(0) { $0 + $1.span.duration }, 60)
            XCTAssertTrue(try store.sessions().isEmpty)
            XCTAssertNil(try store.recover(idleCutoff: nil))
        }
    }
    func testDeleteAllRemovesActivitySessionsAndCheckpoint() async throws {
        try await MainActor.run {
            let store = try HistoryStore(inMemory: true)
            let start = Date()
            let interval = ActivityInterval(identity: ActivityIdentity(bundleID: "app", appName: "App"), span: TimeSpan(start: start, end: start.addingTimeInterval(10)))
            try store.checkpoint(final: [interval], provisional: [], snapshot: PomodoroEngine().snapshot(at: start, monotonic: 0))
            try store.deleteHistory(in: nil)
            XCTAssertTrue(try store.activity(includeProvisional: true).isEmpty)
            XCTAssertTrue(try store.sessions().isEmpty)
            XCTAssertNil(try store.recover(idleCutoff: nil))
        }
    }
    func testCorruptedCheckpointFailsVisibly() async throws {
        try await MainActor.run {
            let store = try HistoryStore(inMemory: true)
            store.context.insert(TimerCheckpoint(payload: Data("corrupt".utf8)))
            try store.context.save()
            XCTAssertThrowsError(try store.recover(idleCutoff: nil))
        }
    }
    func testAllSupportedBrowsersHaveBoundedReadOnlyScripts() {
        XCTAssertEqual(SupportedBrowser.allCases.count, 3)
        for browser in SupportedBrowser.allCases {
            XCTAssertTrue(browser.script.contains("timeout of 1 second"))
            XCTAssertTrue(browser.script.contains("return URL"))
            XCTAssertFalse(browser.script.contains("JavaScript"))
            XCTAssertFalse(browser.script.contains("title"))
        }
    }
    func testSessionRangeIncludesSessionsStartedBeforeRangeAndKeepsSnapshot() async throws {
        try await MainActor.run {
            let store = try HistoryStore(inMemory: true)
            let start = Date(timeIntervalSince1970: 1_700_000_000)
            let profile = FocusProfile(name: "Study")
            let session = FocusSession(kind: .focus, startedAt: start, plannedDuration: 1500,
                segments: [TimeSpan(start: start, end: start.addingTimeInterval(1500))],
                endedAt: start.addingTimeInterval(1500), completed: true, profile: profile)
            let old = FocusSession(kind: .focus, startedAt: start.addingTimeInterval(-3600), plannedDuration: 60,
                endedAt: start.addingTimeInterval(-3540), completed: true)
            try store.checkpoint(final: [], provisional: [], snapshot: PomodoroEngine().snapshot(at: start, monotonic: 0), finished: [old, session])
            let values = try store.sessions(in: [DateInterval(start: start.addingTimeInterval(600), duration: 300)])
            XCTAssertEqual(values.count, 1); XCTAssertEqual(values.first?.profile, profile)
            XCTAssertEqual(values.first?.id, session.id)
            XCTAssertTrue(try store.sessions(in: [DateInterval(start: start.addingTimeInterval(1600), duration: 300)]).isEmpty)
        }
    }
    func testLegacySessionPayloadLoadsAndCorruptionIsNotDiscarded() async throws {
        try await MainActor.run {
            let store = try HistoryStore(inMemory: true)
            let start = Date(timeIntervalSince1970: 1_700_000_000)
            let session = FocusSession(kind: .focus, startedAt: start, plannedDuration: 1500)
            let record = try SessionRecord(session)
            var object = try XCTUnwrap(JSONSerialization.jsonObject(with: record.payload) as? [String: Any])
            object.removeValue(forKey: "profile")
            record.payload = try JSONSerialization.data(withJSONObject: object)
            store.context.insert(record); try store.context.save()
            XCTAssertNil(try store.sessions().first?.profile)
            record.payload = Data("corrupt".utf8); try store.context.save()
            XCTAssertThrowsError(try store.sessions(in: [DateInterval(start: start, duration: 3000)]))
            XCTAssertEqual(try store.context.fetchCount(FetchDescriptor<SessionRecord>()), 1)
        }
    }
}
