import Foundation
import Security

/// Kept in the system keychain only while someone wants their devices added up automatically.
struct AccountCredentials: Codable, Equatable {
    let address: String
    let key: String

    private static let item: [CFString: Any] = [kSecClass: kSecClassGenericPassword,
                                                kSecAttrService: "Sielio Focus account", kSecAttrAccount: "sync"]

    func save() throws {
        Self.clear()
        var item = Self.item
        item[kSecValueData] = try JSONEncoder().encode(self)
        item[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw AccountError.vault }
    }

    static func load() throws -> AccountCredentials? {
        var query = item
        query[kSecReturnData] = true
        var found: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &found)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = found as? Data else { throw AccountError.vault }
        return try JSONDecoder().decode(AccountCredentials.self, from: data)
    }

    static func clear() { SecItemDelete(item as CFDictionary) }
}
