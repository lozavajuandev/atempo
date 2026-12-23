import CryptoKit
import XCTest
@testable import Atempo

final class SielioAccountTests: XCTestCase {
    private let marta = SielioPerson(id: UUID(), name: "Marta <Gil>", email: "marta@example.com")

    @MainActor func testSignsInFromTheBrowserAndOutAgain() async throws {
        let session = SielioSession(remembers: false, service: fake())
        Fake.person = marta
        var page: URL?
        session.signIn { page = $0 }
        XCTAssertTrue(session.waiting)
        try await settle { page != nil }

        let asked = try query(XCTUnwrap(page))
        XCTAssertEqual(page?.path, "/entrar")
        XCTAssertEqual(asked["app"], "focus")
        let back = try XCTUnwrap(asked["redirect_uri"]), state = try XCTUnwrap(asked["state"])
        XCTAssertNotNil(back.wholeMatch(of: #/http://127\.0\.0\.1:\d{2,5}/sielio/#), back)
        XCTAssertNotNil(state.wholeMatch(of: #/[\w-]{16,128}/#), state)

        // Someone else's page, a favicon and an old attempt do not get in.
        for wrong in ["/favicon.ico", "/sielio", "/sielio?code=abc", "/sielio?code=abc&state=other", "/sielio?state=" + state] {
            let (_, status) = try await visit(back.replacingOccurrences(of: "/sielio", with: wrong))
            XCTAssertEqual(status, 404, wrong)
        }
        XCTAssertNil(session.person)
        XCTAssertTrue(Fake.seen.isEmpty)

        let (answer, status) = try await visit(back + "?code=abc&state=" + state)
        XCTAssertEqual(status, 200)
        XCTAssertTrue(answer.contains("Marta &lt;Gil>"), answer)
        try await settle { !session.waiting }
        XCTAssertEqual(session.person, marta)
        XCTAssertNil(session.message)
        let sent = try XCTUnwrap(Fake.seen.first)
        XCTAssertEqual(sent.path, "POST /v1/token")
        XCTAssertEqual(sent.body["code"], "abc")
        XCTAssertEqual(sent.body["redirect_uri"], back)
        XCTAssertEqual(Data(SHA256.hash(data: Data(try XCTUnwrap(sent.body["verifier"]).utf8))).urlSafe, asked["code_challenge"])

        // The door closes behind them.
        do { _ = try await visit(back + "?code=abc&state=" + state); XCTFail("Still open") } catch is URLError {}

        Fake.person = SielioPerson(id: marta.id, name: "Marta", email: marta.email)
        await session.check()
        XCTAssertEqual(session.person?.name, "Marta")
        await session.signOut()
        XCTAssertNil(session.person)
        XCTAssertEqual(Fake.seen.map(\.path), ["POST /v1/token", "GET /v1/account", "DELETE /v1/session"])
        XCTAssertEqual(Set(Fake.seen.dropFirst().map(\.bearer)), ["Bearer " + Fake.token])
    }

    @MainActor func testOfflineKeepsTheNameAndAClosedSessionForgetsIt() async throws {
        let session = SielioSession(remembers: false, service: fake())
        Fake.person = marta
        try await enter(session)
        Fake.failure = URLError(.notConnectedToInternet)
        await session.check()
        XCTAssertEqual(session.person, marta)
        XCTAssertNil(session.message)
        Fake.failure = nil
        Fake.person = nil
        await session.check()
        XCTAssertNil(session.person)
        XCTAssertEqual(session.message, SielioError.closed.localizedDescription)

        Fake.person = marta
        try await enter(session)
        Fake.failure = URLError(.notConnectedToInternet)
        await session.signOut()
        XCTAssertNil(session.person, "Signing out here never depends on the network")
    }

    @MainActor func testStartingOverCancellingAndAFailedExchange() async throws {
        let session = SielioSession(remembers: false, service: fake())
        Fake.person = marta
        var pages: [URL] = []
        session.signIn { pages.append($0) }
        try await settle { pages.count == 1 }
        session.signIn { pages.append($0) }
        try await settle { pages.count == 2 }
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertTrue(session.waiting, "The attempt that was replaced does not end the new one")
        do { _ = try await finish(pages[0]); XCTFail("The first page still works") } catch is URLError {}
        session.cancel()
        XCTAssertFalse(session.waiting)
        try await Task.sleep(for: .milliseconds(200))
        do { _ = try await finish(pages[1]); XCTFail("A cancelled page still works") } catch is URLError {}
        XCTAssertNil(session.message)

        Fake.token = "not a session"
        session.signIn { pages.append($0) }
        try await settle { pages.count == 3 }
        _ = try await finish(pages[2])
        try await settle { !session.waiting }
        XCTAssertNil(session.person)
        XCTAssertEqual(session.message, SielioError.unfinished.localizedDescription)
    }

    @MainActor func testSaysWhenTheSessionStaysInTheKeychain() async throws {
        FakeKeychain.install(for: self)
        let session = SielioSession(remembers: true, service: fake()), leftover = AccountError.leftover.localizedDescription
        Fake.person = marta
        try await enter(session)
        XCTAssertEqual(FakeKeychain.items["sielio"], Data(Fake.token.utf8))
        await session.signOut()
        XCTAssertTrue(FakeKeychain.items.isEmpty)
        XCTAssertNil(session.message)

        try await enter(session)
        FakeKeychain.refuses = true
        await session.signOut()
        XCTAssertNil(session.person, "Signing out here never depends on the keychain")
        XCTAssertEqual(Fake.seen.last?.path, "DELETE /v1/session")
        XCTAssertEqual(session.message, leftover)

        var page: URL?
        session.signIn { page = $0 }
        try await settle { page != nil }
        _ = try await finish(XCTUnwrap(page))
        try await settle { !session.waiting }
        XCTAssertNil(session.person)
        XCTAssertEqual(session.message, leftover, "Trying again would not help")
    }

    // MARK: A browser and a service

    @MainActor private func enter(_ session: SielioSession) async throws {
        var page: URL?
        session.signIn { page = $0 }
        try await settle { page != nil }
        _ = try await finish(XCTUnwrap(page))
        try await settle { !session.waiting }
        XCTAssertEqual(session.person, Fake.person)
    }
    private func finish(_ page: URL) async throws -> (String, Int) {
        let asked = query(page)
        return try await visit(asked["redirect_uri"]! + "?code=abc&state=" + asked["state"]!)
    }
    private func query(_ page: URL) -> [String: String] {
        let items = URLComponents(url: page, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
    }
    private func visit(_ address: String) async throws -> (String, Int) {
        let (data, response) = try await URLSession(configuration: .ephemeral).data(from: URL(string: address)!)
        return (String(decoding: data, as: UTF8.self), (response as! HTTPURLResponse).statusCode)
    }
    @MainActor private func settle(_ done: () -> Bool) async throws {
        for _ in 0..<200 where !done() { try await Task.sleep(for: .milliseconds(25)) }
        XCTAssertTrue(done())
    }
    private func fake() -> SielioService {
        Fake.reset()
        let settings = URLSessionConfiguration.ephemeral
        settings.protocolClasses = [Fake.self]
        return SielioService(address: URL(string: "https://account.example")!, http: URLSession(configuration: settings))
    }
}

/// Answers like the service in the `account` repository.
private final class Fake: URLProtocol {
    struct Request { let path: String, bearer: String?, body: [String: String] }
    static var person: SielioPerson?
    static var failure: URLError?
    static var token = ""
    static var seen: [Request] = []
    static func reset() { person = nil; failure = nil; seen = []; token = String(repeating: "a1", count: 32) }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        var body = Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 2048)
            while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 { body.append(contentsOf: buffer[..<count]) }
        }
        let path = request.httpMethod! + " " + request.url!.path
        Self.seen.append(Request(path: path, bearer: request.value(forHTTPHeaderField: "Authorization"),
                                 body: (try? JSONDecoder().decode([String: String].self, from: body)) ?? [:]))
        if let failure = Self.failure { client?.urlProtocol(self, didFailWithError: failure); return }
        var answer = Data(), status = 204
        if path != "DELETE /v1/session" {
            status = Self.person == nil ? 401 : 200
            if let person = Self.person {
                answer = try! path == "POST /v1/token" ? JSONEncoder().encode(SielioService.Entry(token: Self.token, account: person)) : JSONEncoder().encode(person)
            }
        }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: answer)
        client?.urlProtocolDidFinishLoading(self)
    }
}
