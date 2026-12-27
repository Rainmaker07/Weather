import Foundation
import Security

/// A small shared drawer in the keychain. The app and its widgets can both open it, and unlike an app group
/// it needs nothing set up in the developer account.
enum SharedStore {
    private static func query(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "petrichor",
         kSecAttrAccount as String: key]
    }

    static func read(_ key: String) -> Data? {
        var found: CFTypeRef?
        var ask = query(key)
        ask[kSecReturnData as String] = true
        return SecItemCopyMatching(ask as CFDictionary, &found) == errSecSuccess ? found as? Data : nil
    }

    static func write(_ data: Data, _ key: String) {
        // Readable while the phone is locked, for Lock Screen widgets and background checks.
        let values: [String: Any] = [kSecValueData as String: data,
                                     kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock]
        if SecItemUpdate(query(key) as CFDictionary, values as CFDictionary) == errSecItemNotFound {
            SecItemAdd(query(key).merging(values) { _, new in new } as CFDictionary, nil)
        }
    }
}
