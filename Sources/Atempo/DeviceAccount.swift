import CryptoKit
import Foundation
import AtempoCore

enum AccountError: LocalizedError {
    case address, key, denied, invalid, unavailable, limit, rejected
    var errorDescription: String? {
        switch self {
        case .address: return "Use an HTTPS server address or a local development address."
        case .key: return "Enter the full account key saved when you created your account."
        case .denied: return "Check your account key and server. This account may have been deleted."
        case .invalid: return "A snapshot could not be verified. Your local history is safe."
        case .unavailable: return "Couldn’t reach the sync server. Check its address and try again."
        case .limit: return "This snapshot exceeds the server’s device or size limit."
        case .rejected: return "The server couldn’t complete the request. Please try again."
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
        default: throw AccountError.rejected
        }
    }

    func signIn(create: Bool) async throws { try await request(create ? "POST" : "GET", "account") }
    func deleteAccount() async throws { try await request("DELETE", "account") }
    func removeDevice() async throws { try await request("DELETE", "devices/" + device) }

    func publish(_ metrics: DeviceMetrics) async throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        let sealed = try AES.GCM.seal(encoder.encode(metrics), using: encryption, authenticating: Data(device.utf8))
        guard let bytes = sealed.combined else { throw AccountError.invalid }
        try await request("PUT", "devices/" + device, body: bytes.base64EncodedData())
    }

    func snapshots() async throws -> [DeviceMetrics] {
        let data = try await request("GET", "devices")
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        do {
            let records = try decoder.decode([String: Data].self, from: data)
            guard records.count <= 12 else { throw AccountError.invalid }
            return try records.map { id, bytes in
                let plain = try AES.GCM.open(AES.GCM.SealedBox(combined: bytes),
                                             using: encryption, authenticating: Data(id.utf8))
                return try decoder.decode(DeviceMetrics.self, from: plain)
            }
        } catch { throw AccountError.invalid }
    }
}
