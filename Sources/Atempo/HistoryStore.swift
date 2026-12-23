import Foundation
import SwiftData
import AtempoCore

@Model final class ActivityRecord {
    @Attribute(.unique) var id: UUID
    var bundleID: String
    var appName: String
    var domain: String?
    var start: Date
    var end: Date
    var provisional: Bool
    init(_ value: ActivityInterval, provisional: Bool) {
        id = value.id; bundleID = value.identity.bundleID; appName = value.identity.appName
        domain = value.identity.domain; start = value.span.start; end = value.span.end; self.provisional = provisional
    }
    var value: ActivityInterval {
        ActivityInterval(id: id, identity: ActivityIdentity(bundleID: bundleID, appName: appName, domain: domain),
            span: TimeSpan(start: start, end: end))
    }
}
@Model final class SessionRecord {
    @Attribute(.unique) var id: UUID
    var startedAt: Date
    var payload: Data
    init(_ value: FocusSession) throws { id = value.id; startedAt = value.startedAt; payload = try JSONEncoder().encode(value) }
}
@Model final class TimerCheckpoint {
    @Attribute(.unique) var key: String
    var payload: Data
    init(payload: Data) { key = "timer"; self.payload = payload }
}
@Model final class WorkRecord {
    @Attribute(.unique) var id: UUID
    var startedAt: Date
    var payload: Data
    init(_ value: WorkDay) throws { id = value.id; startedAt = value.start; payload = try JSONEncoder().encode(value) }
}

@MainActor final class HistoryStore {
    let container: ModelContainer
    let context: ModelContext
    init(inMemory: Bool = false, at file: URL? = nil) throws {
        let schema = Schema([ActivityRecord.self, SessionRecord.self, TimerCheckpoint.self, WorkRecord.self])
        let configuration: ModelConfiguration
        if inMemory { configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true) }
        else if let file { configuration = ModelConfiguration(schema: schema, url: file) }
        else {
            let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                appropriateFor: nil, create: true)
            let legacy = support.appendingPathComponent("FocusApp", isDirectory: true)
            // Preserve early development history in place; new installations use Atempo.
            let folder = FileManager.default.fileExists(atPath: legacy.appendingPathComponent("history.store").path)
                ? legacy : support.appendingPathComponent("Atempo", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            configuration = ModelConfiguration(schema: schema, url: folder.appendingPathComponent("history.store"))
        }
        container = try ModelContainer(for: schema, configurations: configuration)
        context = ModelContext(container); context.autosaveEnabled = false
    }
    func recover(idleCutoff: Date?) throws -> TimerSnapshot? {
        for record in try context.fetch(FetchDescriptor<ActivityRecord>(predicate: #Predicate { $0.provisional })) {
            if let cutoff = idleCutoff {
                if record.start >= cutoff { context.delete(record); continue }
                record.end = min(record.end, cutoff)
            }
            record.provisional = false
        }
        let data = try context.fetch(FetchDescriptor<TimerCheckpoint>()).first?.payload
        let snapshot = try data.map { try JSONDecoder().decode(TimerSnapshot.self, from: $0) }
        try context.save()
        return snapshot
    }
    func checkpoint(final: [ActivityInterval], provisional: [ActivityInterval], snapshot: TimerSnapshot,
                    finished: [FocusSession] = [], work: WorkDay? = nil) throws {
        do {
            for record in try context.fetch(FetchDescriptor<ActivityRecord>(predicate: #Predicate { $0.provisional })) { context.delete(record) }
            for interval in final { context.insert(ActivityRecord(interval, provisional: false)) }
            for interval in provisional { context.insert(ActivityRecord(interval, provisional: true)) }
            let data = try JSONEncoder().encode(snapshot)
            if let existing = try context.fetch(FetchDescriptor<TimerCheckpoint>()).first { existing.payload = data }
            else { context.insert(TimerCheckpoint(payload: data)) }
            for session in finished { try upsert(session) }
            if let current = snapshot.session { try upsert(current) }
            if let work { try upsert(work) }
            try context.save()
        } catch { context.rollback(); throw error }
    }
    private func upsert(_ day: WorkDay) throws {
        let id = day.id
        if let record = try context.fetch(FetchDescriptor<WorkRecord>(predicate: #Predicate { $0.id == id })).first {
            record.startedAt = day.start; record.payload = try JSONEncoder().encode(day)
        } else { context.insert(try WorkRecord(day)) }
    }
    /// Saves these workdays and removes the others together, or changes nothing.
    func save(_ days: [WorkDay], removing removed: [UUID] = []) throws {
        do {
            for id in removed {
                for record in try context.fetch(FetchDescriptor<WorkRecord>(predicate: #Predicate { $0.id == id })) { context.delete(record) }
            }
            for day in days { try upsert(day) }
            try context.save()
        } catch { context.rollback(); throw error }
    }
    func workdays() throws -> [WorkDay] {
        try context.fetch(FetchDescriptor<WorkRecord>()).map { try JSONDecoder().decode(WorkDay.self, from: $0.payload) }
    }
    private func upsert(_ session: FocusSession) throws {
        let id = session.id
        if let record = try context.fetch(FetchDescriptor<SessionRecord>(predicate: #Predicate { $0.id == id })).first {
            record.payload = try JSONEncoder().encode(session)
        } else { context.insert(try SessionRecord(session)) }
    }
    func activity(in range: DateInterval? = nil, includeProvisional: Bool = false) throws -> [ActivityInterval] {
        let records: [ActivityRecord]
        if let range {
            let start = range.start, end = range.end
            records = try context.fetch(FetchDescriptor<ActivityRecord>(predicate: #Predicate { $0.start < end && $0.end > start }))
        } else { records = try context.fetch(FetchDescriptor<ActivityRecord>()) }
        return records.filter { includeProvisional || !$0.provisional }.map(\.value).sorted { $0.span.start < $1.span.start }
    }
    func sessions(in ranges: [DateInterval]? = nil) throws -> [FocusSession] {
        // Legacy payloads have no indexed end date: decode candidates before filtering intersections.
        let records: [SessionRecord]
        if let end = ranges?.map(\.end).max() {
            records = try context.fetch(FetchDescriptor<SessionRecord>(predicate: #Predicate { $0.startedAt < end }))
        } else { records = try context.fetch(FetchDescriptor<SessionRecord>()) }
        return try records.map { try JSONDecoder().decode(FocusSession.self, from: $0.payload) }.filter { session in
            ranges == nil || ranges!.contains { session.startedAt < $0.end && (session.endedAt ?? .distantFuture) >= $0.start }
        }
    }
    func deleteHistory(in range: DateInterval?) throws {
        do {
            for record in try context.fetch(FetchDescriptor<ActivityRecord>()) {
                guard let range else { context.delete(record); continue }
                guard record.end > range.start && record.start < range.end else { continue }
                if record.start < range.start && record.end > range.end {
                    let tail = ActivityInterval(identity: record.value.identity, span: TimeSpan(start: range.end, end: record.end))
                    record.end = range.start; context.insert(ActivityRecord(tail, provisional: false))
                } else if record.start < range.start { record.end = range.start }
                else if record.end > range.end { record.start = range.end }
                else { context.delete(record) }
            }
            // A session crossing the deleted date range is removed as a whole; explain this in the UI.
            for record in try context.fetch(FetchDescriptor<SessionRecord>()) {
                let value = try JSONDecoder().decode(FocusSession.self, from: record.payload)
                if range == nil || (value.startedAt < range!.end && (value.endedAt ?? .distantFuture) > range!.start) { context.delete(record) }
            }
            for record in try context.fetch(FetchDescriptor<WorkRecord>()) {
                let value = try JSONDecoder().decode(WorkDay.self, from: record.payload)
                if range == nil || (value.start < range!.end && (value.end ?? .distantFuture) > range!.start) { context.delete(record) }
            }
            for checkpoint in try context.fetch(FetchDescriptor<TimerCheckpoint>()) { context.delete(checkpoint) }
            try context.save()
        } catch { context.rollback(); throw error }
    }
}
