import XCTest
@testable import WiZKontrolCore

/// Exercises the real login Keychain with a throwaway service name.
final class KeychainStoreTests: XCTestCase {
    private let service = "com.codex.wiz-kontrol.tests-\(UUID().uuidString)"
    private let account = "test-account"

    override func tearDown() {
        try? KeychainStore.save(nil, service: service, account: account)
    }

    func testSaveReadUpdateAndDelete() throws {
        do {
            try KeychainStore.save("first", service: service, account: account)
        } catch {
            throw XCTSkip("Keychain not available in this environment: \(error)")
        }
        XCTAssertEqual(KeychainStore.read(service: service, account: account), "first")

        try KeychainStore.save("second", service: service, account: account)
        XCTAssertEqual(KeychainStore.read(service: service, account: account), "second")

        try KeychainStore.save(nil, service: service, account: account)
        XCTAssertNil(KeychainStore.read(service: service, account: account))
    }

    func testDeletingMissingItemSucceeds() throws {
        XCTAssertNoThrow(try KeychainStore.save(nil, service: service, account: account))
    }

    func testKeychainSecretStoreForwardsToKeychain() throws {
        let store = KeychainSecretStore()
        do {
            try store.save("value", service: service, account: account)
        } catch {
            throw XCTSkip("Keychain not available in this environment: \(error)")
        }
        XCTAssertEqual(store.read(service: service, account: account), "value")
    }
}
