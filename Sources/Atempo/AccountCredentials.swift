import Foundation
import Security

/// One value per name in the system keychain.
enum Vault: String {
    /// The private key that adds up devices.
    case sync
    /// The session of the Sielio account.
    case sielio

    private var item: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "Sielio Focus account", kSecAttrAccount: rawValue]
    }

    func save(_ data: Data) throws {
        clear()
        var item = item
        item[kSecValueData] = data
        item[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw AccountError.vault }
    }

    func load() throws -> Data? {
        var query = item
        query[kSecReturnData] = true
        var found: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &found)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = found as? Data else { throw AccountError.vault }
        return data
    }

    func clear() { SecItemDelete(item as CFDictionary) }
}

/// Kept in the system keychain only while someone wants their devices added up automatically.
struct AccountCredentials: Codable, Equatable {
    let address: String
    let key: String

    func save() throws { try Vault.sync.save(JSONEncoder().encode(self)) }
    static func load() throws -> AccountCredentials? {
        try Vault.sync.load().map { try JSONDecoder().decode(AccountCredentials.self, from: $0) }
    }
    static func clear() { Vault.sync.clear() }
}
