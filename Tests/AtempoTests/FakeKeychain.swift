import XCTest
@testable import Atempo

/// Answers for the system keychain, so a test never touches it.
enum FakeKeychain {
    static var items: [String: Data] = [:]
    /// What macOS does with an item from another build: it stays, and this one can neither remove nor replace it.
    static var refuses = false

    static func install(for test: XCTestCase) {
        items = [:]
        refuses = false
        func name(_ item: CFDictionary) -> String { (item as NSDictionary)[kSecAttrAccount] as! String }
        Vault.add = { item, _ in
            guard items[name(item)] == nil else { return errSecDuplicateItem }
            items[name(item)] = (item as NSDictionary)[kSecValueData] as? Data
            return errSecSuccess
        }
        Vault.find = { item, found in
            guard let data = items[name(item)] else { return errSecItemNotFound }
            found?.pointee = data as CFData
            return errSecSuccess
        }
        Vault.remove = { item in
            guard items[name(item)] != nil else { return errSecItemNotFound }
            if !refuses { items[name(item)] = nil }
            return refuses ? errSecInvalidOwnerEdit : errSecSuccess
        }
        test.addTeardownBlock {
            (Vault.add, Vault.find, Vault.remove) = (SecItemAdd, SecItemCopyMatching, SecItemDelete)
            for key in ["syncAutomatic", "sielioPerson"] { UserDefaults.standard.removeObject(forKey: key) }
        }
    }
}
