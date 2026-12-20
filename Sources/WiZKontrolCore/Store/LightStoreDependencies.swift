import Foundation

/// The side effects `LightStore` needs, injectable for tests.
struct LightStoreDependencies: Sendable {
    var discoverWiz: @Sendable () throws -> [SmartLight]
    var setPilot: @Sendable (_ ip: String, _ parameters: [WizParameter], _ signingKey: String?) throws -> Void
    var discoverHomeAssistant: @Sendable (_ server: String, _ token: String) async throws -> [SmartLight]
    var callHomeAssistant: @Sendable (
        _ server: String, _ token: String, _ entityID: String, _ service: String, _ data: [String: Any]
    ) async throws -> Void
    var secrets: SecretStore

    static let live = LightStoreDependencies(
        discoverWiz: { try WizClient.discover() },
        setPilot: { ip, parameters, signingKey in
            try WizClient.setPilot(ip: ip, parameters: parameters, signingKey: signingKey)
        },
        discoverHomeAssistant: { server, token in
            try await HomeAssistantClient.discover(server: server, token: token)
        },
        callHomeAssistant: { server, token, entityID, service, data in
            try await HomeAssistantClient.call(server: server, token: token, entityID: entityID, service: service, data: data)
        },
        secrets: KeychainSecretStore()
    )
}
