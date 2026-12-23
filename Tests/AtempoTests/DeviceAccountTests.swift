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

    @MainActor func testSharingStopsEvenWhenTheKeyStaysInTheKeychain() async throws {
        FakeKeychain.install(for: self)
        let url = try startRelay(), leftover = AccountError.leftover.localizedDescription
        let mac = AccountSession(remembers: true)
        try await mac.connect(address: url, key: DeviceAccount.newKey(), create: true)
        mac.setAutomatic(true)
        XCTAssertNotNil(FakeKeychain.items["sync"])
        mac.setAutomatic(false)
        XCTAssertTrue(FakeKeychain.items.isEmpty)
        XCTAssertNil(mac.message)

        mac.setAutomatic(true)
        FakeKeychain.refuses = true
        mac.run { try await mac.removeCopy() }
        for _ in 0..<200 where mac.busy { try await Task.sleep(for: .milliseconds(25)) }
        XCTAssertFalse(mac.automatic)
        XCTAssertEqual(mac.message, leftover, "The request that follows went well and must not hide it")
        XCTAssertNotNil(FakeKeychain.items["sync"])
        mac.setAutomatic(true)
        XCTAssertFalse(mac.automatic, "It would be forgotten on quitting without a word")
        XCTAssertEqual(mac.message, leftover)

        FakeKeychain.refuses = false
        mac.setAutomatic(true)
        XCTAssertTrue(mac.automatic)
        FakeKeychain.refuses = true
        mac.disconnect()
        XCTAssertNil(mac.account)
        XCTAssertFalse(mac.automatic)
        XCTAssertEqual(mac.message, leftover)
    }

    /// Both servers are someone else's computer. One that never stops talking cannot fill the memory, nor send the key elsewhere.
    func testDoesNotTrustAServerToBehave() async throws {
        let url = try startServer(["-c", """
        from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
        class Rude(BaseHTTPRequestHandler):
            def flood(self):
                self.send_response(200)
                if self.command == "GET": self.send_header("Content-Length", str(32 << 20))
                self.end_headers()
                try:
                    for _ in range(32): self.wfile.write(bytes(1 << 20))
                except OSError: pass
            def do_POST(self):
                self.send_response(307)
                self.send_header("Location", "/v1/elsewhere")
                self.send_header("Content-Length", "0")
                self.end_headers()
            def log_message(self, *args): pass
            do_GET = do_DELETE = flood
        server = ThreadingHTTPServer(("127.0.0.1", 0), Rude)
        print(server.server_port, flush=True)
        server.serve_forever()
        """])
        let account = try DeviceAccount(address: url, key: DeviceAccount.newKey(), installation: UUID())
        do { try await account.signIn(create: false); XCTFail("Read an answer that said it was too long") } catch AccountError.invalid {}
        do { try await account.deleteAccount(); XCTFail("Read an answer that hid how long it was") } catch AccountError.invalid {}
        do { try await account.signIn(create: true); XCTFail("Followed a redirect") } catch AccountError.rejected {}
        let sielio = SielioService(address: try XCTUnwrap(URL(string: url)))
        do { _ = try await sielio.person("token"); XCTFail("Read an answer that said it was too long") } catch SielioError.unavailable {}
        do { try await sielio.close("token"); XCTFail("Read an answer that hid how long it was") } catch SielioError.unavailable {}
    }

    /// Set SIELIO_RELAY to run the same checks against another local server, such as the Cloudflare one.
    private func startRelay() throws -> String {
        if let url = ProcessInfo.processInfo.environment["SIELIO_RELAY"] { return url }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try startServer([root.appendingPathComponent("Sync/relay.py").path, "--database",
                                folder.appendingPathComponent("test.sqlite").path, "--port", "0"])
    }

    /// Runs a Python server that starts by printing its port.
    private func startServer(_ arguments: [String]) throws -> String {
        let server = Process(), pipe = Pipe()
        server.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        server.arguments = arguments
        server.standardOutput = pipe
        try server.run()
        addTeardownBlock { server.terminate() }
        let port = String(decoding: pipe.fileHandleForReading.availableData, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return "http://127.0.0.1:" + port
    }
}
