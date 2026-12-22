import CryptoKit
import Foundation
import AtempoCore

enum AccountError: LocalizedError {
    case address, key, denied, invalid, unavailable, limit, rejected, vault, busy
    var errorDescription: String? {
        switch self {
        case .address: return rhythmText("Usa una dirección HTTPS o una dirección local de desarrollo.", "Use an HTTPS server address or a local development address.")
        case .key: return rhythmText("Escribe la clave completa que guardaste al crear la cuenta.", "Enter the full account key saved when you created your account.")
        case .denied: return rhythmText("Revisa la clave y el servidor. Puede que la cuenta se haya eliminado.", "Check your account key and server. This account may have been deleted.")
        case .invalid: return rhythmText("No se pudo verificar una copia compartida. Tu historial local está a salvo.", "A snapshot could not be verified. Your local history is safe.")
        case .unavailable: return rhythmText("Sin conexión con el servidor. Tu tiempo se sigue contando aquí.", "Couldn’t reach the sync server. Your time still counts here.")
        case .limit: return rhythmText("La copia supera el límite de dispositivos o de tamaño del servidor.", "This snapshot exceeds the server’s device or size limit.")
        case .busy: return rhythmText("El servidor está ocupado. Se intentará de nuevo en unos minutos.", "The server is busy. It will try again in a few minutes.")
        case .rejected: return rhythmText("El servidor no pudo completar la petición. Inténtalo de nuevo.", "The server couldn’t complete the request. Please try again.")
        case .vault: return rhythmText("No se pudo usar el llavero. Vuelve a entrar en tu cuenta.", "Couldn’t use the keychain. Sign in to your account again.")
        }
    }
}

private final class NoRedirect: NSObject, URLSessionDataDelegate {
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        completionHandler(response.expectedContentLength > 7 * 1024 * 1024 ? .cancel : .allow)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

struct DeviceAccount {
    /// Runs Sync/cloudflare. Nothing contacts it until someone creates or signs in to an account.
    static let defaultServer = "https://focus-sync.sielio.workers.dev"
    let server: URL
    let device: String
    private let token: String
    private let encryption: SymmetricKey
    private static let session = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)

    static func newKey() -> String {
        SymmetricKey(size: .bits256).withUnsafeBytes { Data($0).base64EncodedString() }
    }

    init(address: String, key: String, installation: UUID) throws {
        guard let url = URL(string: address), let host = url.host, !host.isEmpty,
              url.scheme == "https" || (url.scheme == "http" && host == "127.0.0.1"),
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
              url.path.isEmpty || url.path == "/" else { throw AccountError.address }
        guard let bytes = Data(base64Encoded: key.trimmingCharacters(in: .whitespacesAndNewlines)),
              bytes.count == 32 else { throw AccountError.key }
        server = url
        func derive(_ purpose: String) -> SymmetricKey {
            HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: bytes),
                salt: Data("atempo-v1".utf8), info: Data(purpose.utf8), outputByteCount: 32)
        }
        func identifier(_ purpose: String) -> String {
            derive(purpose).withUnsafeBytes { $0.map { String(format: "%02x", $0) }.joined() }
        }
        token = identifier("auth")
        device = identifier("device/" + installation.uuidString)
        encryption = derive("metrics")
    }

    @discardableResult
    private func request(_ method: String, _ path: String, body: Data? = nil) async throws -> Data {
        var request = URLRequest(url: server.appendingPathComponent("v1/" + path), timeoutInterval: 12)
        request.httpMethod = method
        request.httpBody = body
        request.httpShouldHandleCookies = false
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        let response: (Data, URLResponse)
        do { response = try await Self.session.data(for: request) }
        catch { throw AccountError.unavailable }
        switch (response.1 as? HTTPURLResponse)?.statusCode {
        case 200, 201, 204: return response.0
        case 401: throw AccountError.denied
        case 409, 413: throw AccountError.limit
        case 429, 503: throw AccountError.busy
        default: throw AccountError.rejected
        }
    }

    func signIn(create: Bool) async throws { try await request(create ? "POST" : "GET", "account") }
    func deleteAccount() async throws { try await request("DELETE", "account") }
    func removeDevice() async throws { try await request("DELETE", "devices/" + device) }

    /// Uploads this device's copy and returns every copy in the account.
    @discardableResult
    func publish(_ metrics: DeviceMetrics) async throws -> [String: DeviceMetrics] {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        let sealed = try AES.GCM.seal(encoder.encode(metrics), using: encryption, authenticating: Data(device.utf8))
        guard let bytes = sealed.combined else { throw AccountError.invalid }
        let answer = try await request("PUT", "devices/" + device, body: bytes.base64EncodedData())
        // Servers from before 2026-12-22 answer without a body.
        return answer.isEmpty ? try await snapshots() : try open(answer)
    }

    func snapshots() async throws -> [String: DeviceMetrics] {
        try open(await request("GET", "devices"))
    }

    private func open(_ data: Data) throws -> [String: DeviceMetrics] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        do {
            let records = try decoder.decode([String: Data].self, from: data)
            guard records.count <= 12 else { throw AccountError.invalid }
            return try records.reduce(into: [:]) { result, record in
                let plain = try AES.GCM.open(AES.GCM.SealedBox(combined: record.value),
                                             using: encryption, authenticating: Data(record.key.utf8))
                result[record.key] = try decoder.decode(DeviceMetrics.self, from: plain)
            }
        } catch { throw AccountError.invalid }
    }
}
