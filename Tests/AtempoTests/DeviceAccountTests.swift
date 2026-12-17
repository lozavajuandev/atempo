import XCTest
import AtempoCore
@testable import Atempo

final class DeviceAccountTests: XCTestCase {
    func testRejectsUnprotectedServersAndMalformedKeys() throws {
        let key = DeviceAccount.newKey()
        for address in ["http://example.com", "http://127.0.0.1@example.com", "https://a:b@example.com",
                        "https://example.com/path", "https://example.com?query=1"] {
            XCTAssertThrowsError(try DeviceAccount(address: address, key: key, installation: UUID()))
        }
        XCTAssertThrowsError(try DeviceAccount(address: "https://example.com", key: "bad", installation: UUID()))
    }

    func testTwoClientsAndSeparateAccount() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let relay = Process(), pipe = Pipe()
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        relay.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        relay.arguments = [root.appendingPathComponent("Sync/relay.py").path, "--database",
                           folder.appendingPathComponent("test.sqlite").path, "--port", "0"]
        relay.standardOutput = pipe
        try relay.run()
        defer { relay.terminate(); relay.waitUntilExit() }
        let port = String(decoding: pipe.fileHandleForReading.availableData, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let url = "http://127.0.0.1:" + port
        let key = DeviceAccount.newKey()
        let mac = try DeviceAccount(address: url, key: key, installation: UUID())
        let phone = try DeviceAccount(address: url, key: key, installation: UUID())
        let other = try DeviceAccount(address: url, key: DeviceAccount.newKey(), installation: UUID())
        try await mac.signIn(create: true)
        try await phone.signIn(create: false)
        do { try await other.signIn(create: false); XCTFail("Unknown account accepted") }
        catch AccountError.denied {}
        try await other.signIn(create: true)

        let range = DateInterval(start: Date(timeIntervalSince1970: 1_700_000_000), duration: 180)
        func sample(_ offset: Double) -> DeviceMetrics {
            let start = range.start.addingTimeInterval(offset)
            let session = FocusSession(kind: .focus, startedAt: start, plannedDuration: 90,
                segments: [TimeSpan(start: start, end: start.addingTimeInterval(90))])
            return DeviceMetrics(activity: [], sessions: [session], rules: [], range: range)
        }
        try await mac.publish(sample(0))
        try await phone.publish(sample(45))
        try await phone.publish(sample(45))
        let snapshots = try await mac.snapshots()
        XCTAssertEqual(snapshots.count, 2)
        XCTAssertEqual(DeviceMetrics.combined(snapshots, in: range).focusSeconds, 135)
        let separate = try await other.snapshots()
        XCTAssertTrue(separate.isEmpty)
        try await phone.removeDevice()
        let remaining = try await mac.snapshots()
        XCTAssertEqual(remaining, [sample(0)])
        try await mac.deleteAccount()
        do { _ = try await phone.snapshots(); XCTFail("Deleted account accepted") }
        catch AccountError.denied {}
        try await other.signIn(create: false)
    }
}
