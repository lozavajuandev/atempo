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
        let url = try startRelay()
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
        XCTAssertEqual(DeviceMetrics.combined(Array(snapshots.values), in: range).focusSeconds, 135)
        let separate = try await other.snapshots()
        XCTAssertTrue(separate.isEmpty)
        try await phone.removeDevice()
        let remaining = try await mac.snapshots()
        XCTAssertEqual(remaining, [mac.device: sample(0)])
        try await mac.deleteAccount()
        do { _ = try await phone.snapshots(); XCTFail("Deleted account accepted") }
        catch AccountError.denied {}
        try await other.signIn(create: false)
    }

    @MainActor func testTodayAddsUpOnlyWhileSharingIsOn() async throws {
        let url = try startRelay(), key = DeviceAccount.newKey()
        let now = Date()
        let start = Calendar.current.startOfDay(for: now)
        let goal = DailyGoal(minutes: 120, changed: now)
        let phone = try DeviceAccount(address: url, key: key, installation: UUID())
        try await phone.signIn(create: true)
        func metrics(_ goal: DailyGoal?, _ platform: String) -> DeviceMetrics {
            let session = FocusSession(kind: .focus, startedAt: start, plannedDuration: 60, segments: [TimeSpan(start: start, end: now)])
            return DeviceMetrics(activity: [], sessions: [session], rules: [], range: DateInterval(start: start, end: now), goal: goal, platform: platform)
        }
        try await phone.publish(metrics(goal, "iphone"))

        let mac = AccountSession(remembers: false)
        var captures = 0
        let capture: AccountSession.Capture = { _ in captures += 1; return metrics(nil, "mac") }
        func settle(_ done: @escaping () -> Bool) async throws {
            for _ in 0..<200 where !done() { try await Task.sleep(for: .milliseconds(25)) }
            XCTAssertTrue(done())
        }
        try await mac.connect(address: url, key: key, create: false)
        mac.keepInSync(every: 0, capture)
        XCTAssertEqual(captures, 0)
        try await mac.refresh()
        XCTAssertEqual(mac.others.map(\.platform), ["iphone"])
        XCTAssertNil(mac.sharedGoal, "Reading once does not change this device's goal")

        mac.setAutomatic(true)
        mac.keepInSync(every: 60, capture)
        mac.keepInSync(every: 60, capture)
        try await settle { mac.snapshots.count == 2 }
        XCTAssertEqual(captures, 1)
        XCTAssertEqual(mac.others.count, 1, "This device reads its own history, not its shared copy")
        XCTAssertEqual(mac.sharedGoal?.minutes, 120)
        let seen = try await phone.snapshots()
        XCTAssertEqual(seen.count, 2)

        // Removing the shared copy has to stop the next automatic upload too.
        try await mac.removeCopy()
        mac.keepInSync(every: 0, capture)
        XCTAssertEqual(captures, 1)
        let left = try await phone.snapshots()
        XCTAssertEqual(Array(left.keys), [phone.device])

        mac.setAutomatic(true)
        mac.keepInSync(every: 0, capture)
        mac.disconnect()
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertTrue(mac.snapshots.isEmpty, "Signing out discards a request on its way")
        XCTAssertNil(mac.account)
    }

    /// Set SIELIO_RELAY to run the same checks against another local server, such as the Cloudflare one.
    private func startRelay() throws -> String {
        if let url = ProcessInfo.processInfo.environment["SIELIO_RELAY"] { return url }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let relay = Process(), pipe = Pipe()
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        relay.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        relay.arguments = [root.appendingPathComponent("Sync/relay.py").path, "--database",
                           folder.appendingPathComponent("test.sqlite").path, "--port", "0"]
        relay.standardOutput = pipe
        try relay.run()
        addTeardownBlock {
            relay.terminate()
            try? FileManager.default.removeItem(at: folder)
        }
        let port = String(decoding: pipe.fileHandleForReading.availableData, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return "http://127.0.0.1:" + port
    }
}
