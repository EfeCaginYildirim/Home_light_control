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

    static func save(_ value: String?, service: String, account: String) throws {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: account]
        SecItemDelete(query as CFDictionary)
        guard let value else { return }
        var item = query
        item[kSecValueData as String] = Data(value.utf8)
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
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
