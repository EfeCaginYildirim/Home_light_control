import Foundation

enum HomeAssistantError: LocalizedError {
    case invalidURL
    case invalidResponse
    case unauthorized
    case server(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Home Assistant server URL must start with http:// or https://."
        case .invalidResponse: return "Home Assistant returned an unreadable response."
        case .unauthorized: return "Home Assistant rejected the access token. Check it in Settings → Profile → Long-Lived Access Tokens."
        case .server(let detail): return "Home Assistant: \(detail)"
        }
    }

    func message(language: AppLanguage) -> String {
        switch self {
        case .invalidURL: L("Home Assistant adresi http:// veya https:// ile başlamalı.", language)
        case .invalidResponse: L("Home Assistant anlaşılmayan bir yanıt verdi.", language)
        case .unauthorized: L("Home Assistant erişim belirtecini reddetti. Ayarlar → Profil → Uzun ömürlü erişim belirteçleri bölümünü kontrol et.", language)
        case .server(let detail): LF("Home Assistant: %@", language, detail)
        }
    }
}

/// Performs HTTP requests; abstracted so tests can stub responses.
protocol HTTPTransport: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

struct URLSessionTransport: HTTPTransport {
    var session: URLSession = .shared

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try await session.data(for: request)
    }
}

enum HomeAssistantClient {
    static func discover(server: String, token: String, transport: HTTPTransport = URLSessionTransport()) async throws -> [SmartLight] {
        let url = try endpoint(server: server, path: "api/states")
        var request = URLRequest(url: url, timeoutInterval: 8)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let data = try await requestData(request, transport: transport)
        return try parseLights(data)
    }

    /// Maps `/api/states` JSON to `SmartLight`s (only `light.*` entities), sorted by name.
    static func parseLights(_ data: Data) throws -> [SmartLight] {
        guard let states = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw HomeAssistantError.invalidResponse
        }

        return states.compactMap { state in
            guard let entityID = state["entity_id"] as? String,
                  entityID.hasPrefix("light."),
                  let attributes = state["attributes"] as? [String: Any] else { return nil }
            let modes = Set(attributes["supported_color_modes"] as? [String] ?? [])
            let brightness = ((attributes["brightness"] as? NSNumber)?.doubleValue)
                .map { min(100, max(1, $0 / 255 * 100)) } ?? 70
            let rgb = attributes["rgb_color"] as? [NSNumber]
            let red = rgb?.count == 3 ? rgb![0].intValue : 255
            let green = rgb?.count == 3 ? rgb![1].intValue : 224
            let blue = rgb?.count == 3 ? rgb![2].intValue : 176
            let kelvin = (attributes["color_temp_kelvin"] as? NSNumber)?.doubleValue
                ?? ((attributes["color_temp"] as? NSNumber).map { $0.doubleValue > 0 ? 1_000_000 / $0.doubleValue : 3000 } ?? 3000)
            let supportsColorTemperature = modes.contains("color_temp") || attributes["color_temp"] != nil
            let supportsColor = modes.contains(where: { ["hs", "xy", "rgb", "rgbw", "rgbww"].contains($0) })
                || attributes["rgb_color"] != nil
            let supportsBrightness = modes.contains(where: { ["brightness", "white", "color_temp", "hs", "xy", "rgb", "rgbw", "rgbww"].contains($0) })
                || attributes["brightness"] != nil
            return SmartLight(
                id: "ha:\(entityID)",
                provider: .homeAssistant,
                nativeID: entityID,
                ipAddress: nil,
                model: "Home Assistant",
                name: attributes["friendly_name"] as? String ?? entityID,
                isOn: state["state"] as? String == "on",
                brightness: brightness,
                red: red,
                green: green,
                blue: blue,
                temperature: min(6500, max(2200, kelvin)),
                supportsBrightness: supportsBrightness,
                supportsColor: supportsColor,
                supportsColorTemperature: supportsColorTemperature
            )
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func call(
        server: String,
        token: String,
        entityID: String,
        service: String,
        data: [String: Any],
        transport: HTTPTransport = URLSessionTransport()
    ) async throws {
        let url = try endpoint(server: server, path: "api/services/light/\(service)")
        var payload = data
        payload["entity_id"] = entityID
        var request = URLRequest(url: url, timeoutInterval: 8)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        _ = try await requestData(request, transport: transport)
    }

    static func endpoint(server: String, path: String) throws -> URL {
        let cleaned = server.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        // Reject embedded credentials (they would be stored in UserDefaults in
        // plain text) and query/fragment parts, which path appending would mangle.
        guard let base = URL(string: cleaned),
              ["http", "https"].contains(base.scheme?.lowercased() ?? ""),
              let host = base.host, !host.isEmpty,
              base.user == nil, base.password == nil,
              base.query == nil, base.fragment == nil else { throw HomeAssistantError.invalidURL }
        return base.appending(path: path)
    }

    private static func requestData(_ request: URLRequest, transport: HTTPTransport) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transport.data(for: request)
        } catch {
            throw HomeAssistantError.server(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw HomeAssistantError.invalidResponse }
        if http.statusCode == 401 { throw HomeAssistantError.unauthorized }
        guard (200..<300).contains(http.statusCode) else {
            throw HomeAssistantError.server(errorDetail(data, statusCode: http.statusCode))
        }
        return data
    }

    /// Keeps server error text short: a proxy or misconfigured server can return a whole HTML page.
    private static func errorDetail(_ data: Data, statusCode: Int) -> String {
        let limit = 200
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return "Request failed (\(statusCode))." }
        return text.count > limit ? String(text.prefix(limit)) + "…" : text
    }
}
