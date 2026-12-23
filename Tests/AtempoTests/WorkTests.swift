import SwiftData
import XCTest
import AtempoCore
@testable import Atempo

final class WorkTests: XCTestCase {
    /// Hours around this very moment, whatever the time of the test.
    @MainActor private func model(from: Double, to: Double) -> AppModel {
        let model = AppModel(development: true), calendar = Calendar.current
        _ = model.finishOnboarding(nil)
        func minutes(_ hours: Double) -> Int {
            let parts = calendar.dateComponents([.hour, .minute], from: Date().addingTimeInterval(hours * 3600))
            return parts.hour! * 60 + parts.minute!
        }
        model.preferences.work = WorkSchedule(enabled: true, days: Dictionary(uniqueKeysWithValues: (1...7).map { ($0, WorkHours(start: minutes(from), end: minutes(to))) }))
        return model
    }
    @MainActor private func asks(_ model: AppModel) -> String? {
        switch model.workCard?.kind {
        case .checkIn: "in"
        case .checkOut: "out"
        case .checkedIn: "was in"
        case .checkedOut: "was out"
        case nil: nil
        }
    }

    func testItAsksToStartAndTheAnswerIsRecorded() async {
        await MainActor.run {
            let model = model(from: -1, to: 5), now = Date()
            model.watchWork(at: now, idle: 300)
            XCTAssertNil(asks(model), "Nobody is there")
            model.watchWork(at: now, idle: 0)
            XCTAssertEqual(asks(model), "in")
            guard case .checkIn(let shift) = model.workCard?.kind else { return XCTFail() }
            model.checkIn(at: shift.start)
            XCTAssertEqual(model.work.current?.start, shift.start)
            XCTAssertEqual(asks(model), "was in")
            model.watchWork(at: now.addingTimeInterval(6), idle: 0)
            XCTAssertNil(asks(model), "It says it and leaves")
        }
    }

    func testNotTodayAndLater() async {
        await MainActor.run {
            let model = model(from: -1, to: 5), now = Date()
            model.watchWork(at: now, idle: 0)
            model.watchWork(at: now.addingTimeInterval(120), idle: 110)
            XCTAssertEqual(asks(model), "in", "Someone who stepped away still finds it")
            model.watchWork(at: now.addingTimeInterval(120), idle: 0)
            XCTAssertNil(asks(model), "Without an answer it leaves")
            model.watchWork(at: now.addingTimeInterval(600), idle: 0)
            XCTAssertNil(asks(model))
            model.watchWork(at: now.addingTimeInterval(2000), idle: 0)
            XCTAssertEqual(asks(model), "in", "And comes back later")
            model.putOffWork()
            model.watchWork(at: now.addingTimeInterval(9000), idle: 0)
            XCTAssertNil(asks(model), "Not today is for the whole day")
            XCTAssertNil(model.work.current)
        }
    }

    func testTheQuestionWaitsForFocusBreaksAndLunch() async {
        await MainActor.run {
            let model = model(from: -5, to: -0.1), now = Date()
            model.checkIn(at: now.addingTimeInterval(-4 * 3600))
            XCTAssertTrue(model.workIsOver)
            model.startFocus()
            model.watchWork(at: now.addingTimeInterval(10), idle: 0)
            XCTAssertNil(asks(model), "Never in the middle of focus")
            model.restNow()
            XCTAssertEqual(model.rest, .resting)
            model.watchWork(at: now.addingTimeInterval(11), idle: 0)
            XCTAssertNil(asks(model), "The break screen offers it by itself")
            model.hideRest()
            model.watchWork(at: now.addingTimeInterval(12), idle: 0)
            XCTAssertEqual(asks(model), "out")
            model.leave(.afk)
            model.watchWork(at: now.addingTimeInterval(13), idle: 0)
            XCTAssertNil(asks(model))
            model.comeBack(); model.hideRest()
            model.watchWork(at: now.addingTimeInterval(14), idle: 0)
            XCTAssertEqual(asks(model), "out")
            model.putOffWork()
            model.watchWork(at: now.addingTimeInterval(900), idle: 0)
            XCTAssertNil(asks(model))
            model.watchWork(at: now.addingTimeInterval(1900), idle: 0)
            XCTAssertEqual(asks(model), "out", "Half an hour more, and it asks again")
        }
    }

    func testCheckingOutEndsTheSessionAndTheBreakScreen() async {
        await MainActor.run {
            let model = model(from: -5, to: 5)
            model.checkIn(at: Date().addingTimeInterval(-7200))
            model.startFocus(); model.pause()
            model.checkOut()
            XCTAssertEqual(model.timer.phase, .ready)
            XCTAssertNil(model.work.current)
            XCTAssertEqual(asks(model), "was out")
            XCTAssertEqual(model.workedToday, 120)
            model.checkIn()
            XCTAssertEqual(model.work.days.count, 1, "A wrong click goes on with the same day")
            model.startFocus(); model.restNow()
            XCTAssertEqual(model.rest, .resting)
            model.checkOut()
            XCTAssertNil(model.rest)
            XCTAssertEqual(model.timer.phase, .ready)
        }
    }

    func testAbsencesStayOutOfTheWorkday() async {
        await MainActor.run {
            let model = model(from: -5, to: 5), now = Date()
            model.checkIn(at: now.addingTimeInterval(-3 * 3600))
            model.leave(.lunch)
            model.comeBack(at: now.addingTimeInterval(1800))
            XCTAssertEqual(model.work.current?.pauses.count, 1)
            XCTAssertEqual(WorkLog.worked(model.work.days, until: now.addingTimeInterval(3600)) / 60, 210, accuracy: 0.1)
        }
    }

    func testCorrectingKeepsWhatHappenedMeanwhile() async throws {
        try await MainActor.run {
            let model = model(from: -5, to: 5), now = Date()
            model.checkIn(at: now.addingTimeInterval(-3600))
            var draft = try XCTUnwrap(model.work.current)
            model.correct([draft], on: draft.start)
            model.leave(.afk); model.comeBack(at: now.addingTimeInterval(600))
            draft.start = now.addingTimeInterval(-7200)
            model.saveCorrection([draft])
            XCTAssertEqual(model.work.current?.start, draft.start)
            XCTAssertEqual(model.work.current?.pauses.count, 1)
            XCTAssertNil(model.correcting)
            // Added by hand and then removed.
            let missed = WorkDay(start: now.addingTimeInterval(-90_000), end: now.addingTimeInterval(-80_000))
            model.correct([missed], on: missed.start)
            model.correcting = nil
            XCTAssertEqual(model.work.days.count, 1, "Cancelling adds nothing")
            model.correct([missed], on: missed.start)
            model.saveCorrection([missed])
            XCTAssertEqual(model.work.days.count, 2)
            model.correct([missed], on: missed.start)
            model.saveCorrection([])
            XCTAssertEqual(model.work.days.map(\.id), [draft.id])
        }
    }

    func testOffByDefaultAndSilent() async {
        await MainActor.run {
            let model = AppModel(development: true)
            _ = model.finishOnboarding(nil)
            XCTAssertFalse(model.preferences.work.enabled)
            model.watchWork(at: Date(), idle: 0)
            XCTAssertNil(model.workCard)
        }
    }

    // MARK: Storage

    func testWorkdaysAreSavedCorrectedAndDeleted() async throws {
        try await MainActor.run {
            let store = try HistoryStore(inMemory: true), start = Date(timeIntervalSince1970: 1_700_000_000)
            var day = WorkDay(start: start)
            try store.checkpoint(final: [], provisional: [], snapshot: PomodoroEngine().snapshot(at: start, monotonic: 0), work: day)
            day.end = start.addingTimeInterval(3600)
            let other = WorkDay(start: start.addingTimeInterval(90_000), end: start.addingTimeInterval(95_000))
            try store.save([day, other])
            XCTAssertEqual(Set(try store.workdays().map(\.id)), [day.id, other.id])
            XCTAssertEqual(try store.workdays().first { $0.id == day.id }?.end, day.end)
            try store.deleteHistory(in: DateInterval(start: start.addingTimeInterval(1800), duration: 60))
            XCTAssertEqual(try store.workdays(), [other])
            try store.save([], removing: [other.id])
            XCTAssertTrue(try store.workdays().isEmpty)
        }
    }

    func testHistorySavedBeforeWorkdaysStillOpens() async throws {
        try await MainActor.run {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            let file = folder.appendingPathComponent("history.store"), start = Date(timeIntervalSince1970: 1_700_000_000)
            try autoreleasepool {
                let schema = Schema([ActivityRecord.self, SessionRecord.self, TimerCheckpoint.self])
                let context = ModelContext(try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: file)))
                context.insert(try SessionRecord(FocusSession(kind: .focus, startedAt: start, plannedDuration: 1500, endedAt: start.addingTimeInterval(1500), completed: true)))
                context.insert(ActivityRecord(ActivityInterval(identity: ActivityIdentity(bundleID: "editor", appName: "Editor"), span: TimeSpan(start: start, end: start.addingTimeInterval(60))), provisional: false))
                try context.save()
            }
            let store = try HistoryStore(at: file)
            XCTAssertEqual(try store.sessions().count, 1)
            XCTAssertEqual(try store.activity().count, 1)
            XCTAssertTrue(try store.workdays().isEmpty)
            try store.save([WorkDay(start: start)])
            XCTAssertEqual(try HistoryStore(at: file).workdays().count, 1)
        }
    }
}
