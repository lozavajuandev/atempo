import CryptoKit
import Foundation
import Network

/// The one account of the suite. It is a name and an email, and nothing about anyone's time.
struct SielioPerson: Codable, Equatable {
    let id: UUID
    let name: String
    let email: String
}

enum SielioError: LocalizedError {
    case unavailable, closed, unfinished
    var errorDescription: String? {
        switch self {
        case .unavailable: return rhythmText("Sin conexión con tu cuenta de Sielio. Todo lo demás sigue funcionando.", "Couldn’t reach your Sielio account. Everything else keeps working.")
        case .closed: return rhythmText("La sesión se cerró desde tu cuenta de Sielio. Vuelve a entrar cuando quieras.", "This session was closed from your Sielio account. Sign in again whenever you like.")
        case .unfinished: return rhythmText("No se completó la entrada. Inténtalo otra vez.", "Sign-in wasn’t completed. Please try again.")
        }
    }
}

/// The service in the suite's `account` repository. Nothing contacts it until someone signs in.
struct SielioService {
    static let home = URL(string: "https://sielio-account.sielio.workers.dev")!
    var address = home
    var http = URLSession.guarded

    func entrance(state: String, verifier: String, back: String) -> URL {
        var page = URLComponents(url: address.appendingPathComponent("entrar"), resolvingAgainstBaseURL: false)!
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).urlSafe
        page.queryItems = [.init(name: "app", value: "focus"), .init(name: "redirect_uri", value: back),
                           .init(name: "state", value: state), .init(name: "code_challenge", value: challenge)]
        return page.url!
    }

    struct Entry: Codable {
        let token: String
        let account: SielioPerson
    }

    func enter(code: String, verifier: String, back: String) async throws -> Entry {
        let body = try JSONEncoder().encode(["code": code, "verifier": verifier, "redirect_uri": back])
        let entry = try? JSONDecoder().decode(Entry.self, from: await request("POST", "token", body: body))
        guard let entry, entry.token.wholeMatch(of: #/[0-9a-f]{64}/#) != nil else { throw SielioError.unfinished }
        return entry
    }

    func person(_ token: String) async throws -> SielioPerson {
        try JSONDecoder().decode(SielioPerson.self, from: await request("GET", "account", token: token))
    }

    func close(_ token: String) async throws { try await request("DELETE", "session", token: token) }

    @discardableResult
    private func request(_ method: String, _ path: String, token: String? = nil, body: Data? = nil) async throws -> Data {
        var request = URLRequest(url: address.appendingPathComponent("v1/" + path), timeoutInterval: 12)
        request.httpMethod = method
        request.httpBody = body
        request.httpShouldHandleCookies = false
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        if let token { request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
        guard let (data, response) = try? await http.answer(to: request, upTo: 64 * 1024) else { throw SielioError.unavailable }
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200, 204: return data
        case 401: throw SielioError.closed
        default: throw SielioError.unavailable
        }
    }
}

extension Data {
    var urlSafe: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .trimmingCharacters(in: ["="])
    }
    static func random(_ count: Int) -> Data {
        SymmetricKey(size: .init(bitCount: count * 8)).withUnsafeBytes { Data($0) }
    }
}

/// A door on this Mac only, open while someone signs in with the browser.
/// It lets one visit through: the one that knows the secret of this attempt.
final class SielioDoor {
    struct Visit {
        let code: String
        fileprivate let connection: NWConnection

        /// What the browser shows at the end.
        func answer(_ title: String, _ detail: String) {
            SielioDoor.send(200, title, detail, to: connection)
        }
    }

    let address: String
    let visits: AsyncStream<Visit>
    private let listener: NWListener

    private init(listener: NWListener, visits: AsyncStream<Visit>, port: UInt16) {
        self.listener = listener
        self.visits = visits
        address = "http://127.0.0.1:\(port)/sielio"
    }
    deinit { listener.cancel() }

    static func open(state: String) async throws -> SielioDoor {
        let settings = NWParameters.tcp
        settings.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        let listener = try NWListener(using: settings)
        let queue = DispatchQueue(label: "org.atempo.sielio")
        let (visits, knocks) = AsyncStream.makeStream(of: Visit.self, bufferingPolicy: .bufferingOldest(1))
        listener.newConnectionHandler = { connection in
            connection.start(queue: queue)
            queue.asyncAfter(deadline: .now() + 60) { connection.cancel() }
            read(connection, Data()) { request in
                guard let code = code(in: request, state: state) else {
                    return send(404, rhythmText("Esta página ya no sirve", "This page has expired"),
                                rhythmText("Vuelve a Sielio Focus e inténtalo otra vez.", "Go back to Sielio Focus and try again."), to: connection)
                }
                knocks.yield(Visit(code: code, connection: connection))
                knocks.finish()
            }
        }
        let port: UInt16 = try await withCheckedThrowingContinuation { ready in
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready: ready.resume(returning: listener.port?.rawValue ?? 0)
                case .failed(let error), .waiting(let error): ready.resume(throwing: error); listener.cancel()
                default: return
                }
                listener.stateUpdateHandler = nil
            }
            listener.start(queue: queue)
        }
        return SielioDoor(listener: listener, visits: visits, port: port)
    }

    /// The code of a request like `GET /sielio?code=…&state=… HTTP/1.1`, only with this attempt's state.
    static func code(in request: String, state: String) -> String? {
        let line = request.prefix { !$0.isNewline }.split(separator: " ")
        guard line.count == 3, line[0] == "GET", let page = URLComponents(string: "http://127.0.0.1" + line[1]),
              page.path == "/sielio" else { return nil }
        func value(_ name: String) -> String? { page.queryItems?.first { $0.name == name }?.value }
        guard value("state") == state, let code = value("code"), !code.isEmpty else { return nil }
        return code
    }

    private static func read(_ connection: NWConnection, _ before: Data, then done: @escaping (String) -> Void) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { data, _, ended, error in
            let request = before + (data ?? Data())
            if request.range(of: Data("\r\n\r\n".utf8)) != nil { return done(String(decoding: request, as: UTF8.self)) }
            guard error == nil, !ended, request.count < 8192 else { return connection.cancel() }
            read(connection, request, then: done)
        }
    }

    private static func send(_ status: Int, _ title: String, _ detail: String, to connection: NWConnection) {
        func safe(_ text: String) -> String {
            text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
        }
        let page = """
        <!doctype html><html lang="\(rhythmText("es", "en"))"><meta charset="utf-8"><meta name="viewport" content="width=device-width">\
        <meta name="color-scheme" content="light dark"><title>\(safe(title))</title>\
        <body style="font:16px/1.6 -apple-system,system-ui,sans-serif;display:grid;place-content:center;min-height:90vh;margin:0 24px;text-align:center">\
        <h1 style="font-size:24px;margin:0">\(safe(title))</h1><p>\(safe(detail))</p></body></html>
        """
        let head = ["HTTP/1.1 \(status) \(status == 200 ? "OK" : "Not Found")", "Content-Type: text/html; charset=utf-8",
                    "Content-Length: \(page.utf8.count)", "Content-Security-Policy: default-src 'none'; style-src 'unsafe-inline'; frame-ancestors 'none'",
                    "Cache-Control: no-store", "Referrer-Policy: no-referrer", "Connection: close"]
        connection.send(content: Data((head.joined(separator: "\r\n") + "\r\n\r\n" + page).utf8), isComplete: true,
                        completion: .contentProcessed { _ in connection.cancel() })
    }
}

/// Who is using this Mac, and the way in and out.
@MainActor final class SielioSession: ObservableObject {
    @Published private(set) var person: SielioPerson?
    /// The browser has the next step.
    @Published private(set) var waiting = false
    @Published private(set) var busy = false
    @Published private(set) var message: String?

    let service: SielioService
    /// Disposable copies and previews never touch the keychain.
    private let remembers: Bool
    private var token: String?
    private var attempt: Task<Void, Never>?
    private static let personKey = "sielioPerson"

    init(remembers: Bool, service: SielioService = SielioService()) {
        self.remembers = remembers
        self.service = service
        guard remembers, let saved = UserDefaults.standard.data(forKey: Self.personKey) else { return }
        person = try? JSONDecoder().decode(SielioPerson.self, from: saved)
    }

    /// Opens the browser and waits up to a quarter of an hour. Asking again starts over.
    func signIn(open: @escaping (URL) -> Void) {
        attempt?.cancel()
        message = nil
        waiting = true
        attempt = Task {
            do {
                try await enter(open)
                guard !Task.isCancelled else { return }
            } catch {
                // Someone cancelled, or a newer attempt took its place.
                guard !Task.isCancelled else { return }
                message = (error is SielioError || error is AccountError ? error : SielioError.unfinished).localizedDescription
            }
            waiting = false
        }
    }

    private func enter(_ open: (URL) -> Void) async throws {
        let state = Data.random(24).urlSafe, verifier = Data.random(48).urlSafe
        let door = try await SielioDoor.open(state: state)
        try Task.checkCancellation()
        open(service.entrance(state: state, verifier: verifier, back: door.address))
        let limit = Task {
            try await Task.sleep(for: .seconds(900))
            cancel()
        }
        defer { limit.cancel() }
        var visit: SielioDoor.Visit?
        for await arrived in door.visits { visit = arrived }
        guard let visit else { return }
        do {
            let entry = try await service.enter(code: visit.code, verifier: verifier, back: door.address)
            try remember(entry)
            visit.answer(rhythmText("Hola, \(entry.account.name)", "Hello, \(entry.account.name)"),
                         rhythmText("Ya puedes cerrar esta pestaña y volver a Sielio Focus.", "You can close this tab and go back to Sielio Focus."))
        } catch {
            visit.answer(rhythmText("No se completó la entrada", "Sign-in wasn’t completed"),
                         rhythmText("Vuelve a Sielio Focus e inténtalo otra vez.", "Go back to Sielio Focus and try again."))
            throw error
        }
    }

    func cancel() {
        attempt?.cancel()
        waiting = false
    }

    private func remember(_ entry: SielioService.Entry) throws {
        if remembers { try Vault.sielio.save(Data(entry.token.utf8)) }
        token = entry.token
        keep(entry.account)
    }

    private func keep(_ person: SielioPerson?) {
        self.person = person
        guard remembers else { return }
        if let person { UserDefaults.standard.set(try? JSONEncoder().encode(person), forKey: Self.personKey) }
        else { UserDefaults.standard.removeObject(forKey: Self.personKey) }
    }

    private func saved() async throws -> String? {
        if let token { return token }
        guard remembers else { return nil }
        // macOS can ask for permission here after an update. Keep that wait off the main thread.
        let data = try await Task.detached { try Vault.sielio.load() }.value
        token = data.map { String(decoding: $0, as: UTF8.self) }
        return token
    }

    private func forget() {
        token = nil
        keep(nil)
        guard remembers else { return }
        do { try Vault.sielio.clear() } catch { message = error.localizedDescription }
    }

    /// The name may have changed on the web, or this session may be closed there. Offline, nothing changes.
    func check() async {
        guard let before = person, !busy, !waiting else { return }
        busy = true
        defer { busy = false }
        do {
            guard let token = try await saved() else { return forget() }
            let latest = try await service.person(token)
            if latest != before { keep(latest) }
        } catch SielioError.closed {
            forget()
            message = SielioError.closed.localizedDescription
        } catch {}
    }

    /// Offline it still signs out here. The other end expires by itself.
    func signOut() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        message = nil
        let token = try? await saved()
        forget()
        if let token { try? await service.close(token) }
    }
}
