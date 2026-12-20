import Foundation
import Security

enum KeychainStore {
    static let wizService = "com.codex.wiz-kontrol"
    static let wizAccount = "udp-signing-key"
    static let homeAssistantService = "com.codex.home-light-control"
    static let homeAssistantAccount = "home-assistant-token"

    static func read(service: String, account: String) -> String? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: account,
                                    kSecReturnData as String: true,
                                    kSecMatchLimit as String: kSecMatchLimitOne]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Saves `value`, or deletes the item when `value` is nil. An existing item is
    /// updated in place, so a failed write never leaves the secret deleted.
    static func save(_ value: String?, service: String, account: String) throws {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: account]
        guard let value else {
            let status = SecItemDelete(query as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else { throw keychainError(status) }
            return
        }
        let data = Data(value.utf8)
        let updateStatus = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if updateStatus == errSecSuccess { return }
        guard updateStatus == errSecItemNotFound else { throw keychainError(updateStatus) }
        var item = query
        item[kSecValueData as String] = data
        let addStatus = SecItemAdd(item as CFDictionary, nil)
        guard addStatus == errSecSuccess else { throw keychainError(addStatus) }
    }

    private static func keychainError(_ status: OSStatus) -> NSError {
        let message = SecCopyErrorMessageString(status, nil) as String? ?? "OSStatus \(status)"
        return NSError(domain: NSOSStatusErrorDomain, code: Int(status), userInfo: [NSLocalizedDescriptionKey: message])
    }
}

/// Storage for secrets (WiZ signing key, Home Assistant token).
protocol SecretStore: Sendable {
    func read(service: String, account: String) -> String?
    func save(_ value: String?, service: String, account: String) throws
}

/// `SecretStore` backed by the macOS Keychain.
struct KeychainSecretStore: SecretStore {
    func read(service: String, account: String) -> String? {
        KeychainStore.read(service: service, account: account)
    }

    func save(_ value: String?, service: String, account: String) throws {
        try KeychainStore.save(value, service: service, account: account)
    }
}
