import XCTest
@testable import WiZKontrolCore

private final class FakeHTTPTransport: HTTPTransport, @unchecked Sendable {
    let requests = Recorder<URLRequest>()
    var status = 200
    var body = Data("[]".utf8)
    var error: Error?

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        requests.append(request)
        if let error { throw error }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        return (body, response)
    }
}

final class HomeAssistantClientTests: XCTestCase {
    private let states: [[String: Any]] = [
        ["entity_id": "light.kitchen", "state": "on", "attributes": [
            "friendly_name": "Kitchen", "brightness": 255, "rgb_color": [10, 20, 30],
            "color_temp_kelvin": 3500, "supported_color_modes": ["color_temp", "rgb"]]],
        ["entity_id": "light.bed", "state": "off", "attributes": [
            "friendly_name": "Bed", "color_temp": 250, "supported_color_modes": ["color_temp"]]],
        ["entity_id": "switch.fan", "state": "on", "attributes": [:]],
        ["entity_id": "light.onoff", "state": "unavailable", "attributes": ["supported_color_modes": ["onoff"]]],
        ["entity_id": "light.no_attributes", "state": "on"],
    ]

    // MARK: parsing

    func testParseLightsKeepsOnlyLightEntitiesSortedByName() throws {
        let lights = try HomeAssistantClient.parseLights(json(states))
        XCTAssertEqual(lights.map(\.id), ["ha:light.bed", "ha:light.kitchen", "ha:light.onoff"])
        XCTAssertTrue(lights.allSatisfy { $0.provider == .homeAssistant && $0.ipAddress == nil })
    }

    func testParseLightsMapsFullFeaturedLight() throws {
        let kitchen = try XCTUnwrap(HomeAssistantClient.parseLights(json(states)).first { $0.nativeID == "light.kitchen" })
        XCTAssertEqual(kitchen.name, "Kitchen")
        XCTAssertTrue(kitchen.isOn)
        XCTAssertEqual(kitchen.brightness, 100)
        XCTAssertEqual([kitchen.red, kitchen.green, kitchen.blue], [10, 20, 30])
        XCTAssertEqual(kitchen.temperature, 3500)
        XCTAssertTrue(kitchen.supportsBrightness && kitchen.supportsColor && kitchen.supportsColorTemperature)
    }

    func testParseLightsConvertsMiredsAndUsesDefaults() throws {
        let bed = try XCTUnwrap(HomeAssistantClient.parseLights(json(states)).first { $0.nativeID == "light.bed" })
        XCTAssertEqual(bed.temperature, 4000, accuracy: 0.001) // 1_000_000 / 250 mireds
        XCTAssertEqual(bed.brightness, 70)
        XCTAssertEqual([bed.red, bed.green, bed.blue], [255, 224, 176])
        XCTAssertFalse(bed.supportsColor)
        XCTAssertTrue(bed.supportsBrightness)
        XCTAssertTrue(bed.supportsColorTemperature)
    }

    func testParseLightsOnOffOnlyLight() throws {
        let light = try XCTUnwrap(HomeAssistantClient.parseLights(json(states)).first { $0.nativeID == "light.onoff" })
        XCTAssertEqual(light.name, "light.onoff")
        XCTAssertFalse(light.isOn)
        XCTAssertFalse(light.supportsBrightness || light.supportsColor || light.supportsColorTemperature)
        XCTAssertEqual(light.temperature, 3000)
    }

    func testParseLightsClampsBrightnessAndTemperature() throws {
        let data = json([["entity_id": "light.x", "state": "on", "attributes": ["brightness": 1, "color_temp_kelvin": 9000]]])
        let light = try XCTUnwrap(HomeAssistantClient.parseLights(data).first)
        XCTAssertEqual(light.brightness, 1)
        XCTAssertEqual(light.temperature, 6500)
    }

    func testParseLightsRejectsNonArrayPayload() {
        XCTAssertThrowsError(try HomeAssistantClient.parseLights(json(["message": "x"]))) { error in
            guard case HomeAssistantError.invalidResponse = error else { return XCTFail("\(error)") }
        }
    }

    // MARK: URL validation

    func testEndpointTrimsWhitespaceAndTrailingSlash() throws {
        let url = try HomeAssistantClient.endpoint(server: "  http://ha.local:8123/ ", path: "api/states")
        XCTAssertEqual(url.absoluteString, "http://ha.local:8123/api/states")
    }

    func testEndpointRejectsUnsupportedOrHostlessURLs() {
        for server in ["ftp://ha.local", "ha.local:8123", "http://", ""] {
            XCTAssertThrowsError(try HomeAssistantClient.endpoint(server: server, path: "api"), server) { error in
                guard case HomeAssistantError.invalidURL = error else { return XCTFail("\(error)") }
            }
        }
    }

    func testEndpointRejectsCredentialsQueryAndFragment() {
        for server in ["https://user:pass@ha.example", "https://user@ha.example", "https://ha.example/?a=1", "https://ha.example/#x"] {
            XCTAssertThrowsError(try HomeAssistantClient.endpoint(server: server, path: "api"), server) { error in
                guard case HomeAssistantError.invalidURL = error else { return XCTFail("\(error)") }
            }
        }
    }

    func testEndpointKeepsBasePath() throws {
        let url = try HomeAssistantClient.endpoint(server: "https://proxy.example/ha/", path: "api/states")
        XCTAssertEqual(url.absoluteString, "https://proxy.example/ha/api/states")
    }

    // MARK: requests

    func testDiscoverSendsBearerTokenToStatesEndpoint() async throws {
        let transport = FakeHTTPTransport()
        transport.body = json(states)
        let lights = try await HomeAssistantClient.discover(server: "https://ha.example", token: "tok", transport: transport)
        XCTAssertEqual(lights.count, 3)
        let request = try XCTUnwrap(transport.requests.values.first)
        XCTAssertEqual(request.url?.absoluteString, "https://ha.example/api/states")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer tok")
        XCTAssertEqual(request.timeoutInterval, 8)
    }

    func testUnauthorizedStatusMapsToUnauthorized() async {
        let transport = FakeHTTPTransport()
        transport.status = 401
        do {
            _ = try await HomeAssistantClient.discover(server: "https://ha.example", token: "bad", transport: transport)
            XCTFail("expected error")
        } catch HomeAssistantError.unauthorized {
        } catch { XCTFail("\(error)") }
    }

    func testServerErrorIncludesResponseBody() async {
        let transport = FakeHTTPTransport()
        transport.status = 500
        transport.body = Data("boom".utf8)
        do {
            _ = try await HomeAssistantClient.discover(server: "https://ha.example", token: "t", transport: transport)
            XCTFail("expected error")
        } catch HomeAssistantError.server(let detail) {
            XCTAssertEqual(detail, "boom")
        } catch { XCTFail("\(error)") }
    }

    func testLongServerErrorBodyIsTruncated() async {
        let transport = FakeHTTPTransport()
        transport.status = 502
        transport.body = Data(("<html>" + String(repeating: "x", count: 5_000) + "</html>").utf8)
        do {
            _ = try await HomeAssistantClient.discover(server: "https://ha.example", token: "t", transport: transport)
            XCTFail("expected error")
        } catch HomeAssistantError.server(let detail) {
            XCTAssertLessThanOrEqual(detail.count, 201)
            XCTAssertTrue(detail.hasSuffix("…"))
        } catch { XCTFail("\(error)") }
    }

    func testEmptyServerErrorBodyFallsBackToStatusCode() async {
        let transport = FakeHTTPTransport()
        transport.status = 503
        transport.body = Data()
        do {
            _ = try await HomeAssistantClient.discover(server: "https://ha.example", token: "t", transport: transport)
            XCTFail("expected error")
        } catch HomeAssistantError.server(let detail) {
            XCTAssertEqual(detail, "Request failed (503).")
        } catch { XCTFail("\(error)") }
    }

    func testTransportFailureMapsToServerError() async {
        let transport = FakeHTTPTransport()
        transport.error = URLError(.cannotConnectToHost)
        do {
            _ = try await HomeAssistantClient.discover(server: "https://ha.example", token: "t", transport: transport)
            XCTFail("expected error")
        } catch HomeAssistantError.server {
        } catch { XCTFail("\(error)") }
    }

    func testCallPostsServiceWithEntityID() async throws {
        let transport = FakeHTTPTransport()
        try await HomeAssistantClient.call(
            server: "https://ha.example", token: "tok", entityID: "light.kitchen",
            service: "turn_on", data: ["brightness_pct": 40], transport: transport
        )
        let request = try XCTUnwrap(transport.requests.values.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.absoluteString, "https://ha.example/api/services/light/turn_on")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any])
        XCTAssertEqual(body["entity_id"] as? String, "light.kitchen")
        XCTAssertEqual(body["brightness_pct"] as? Int, 40)
    }
}
