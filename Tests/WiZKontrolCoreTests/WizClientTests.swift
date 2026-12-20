import XCTest
@testable import WiZKontrolCore

private struct FakeWizTransport: WizTransport {
    let sent = Recorder<(ip: String, payload: String)>()
    var reply: Result<Data, WizConnectionError>

    func request(ip: String, payload: Data) throws -> Data {
        sent.append((ip, String(decoding: payload, as: UTF8.self)))
        return try reply.get()
    }
}

final class WizClientTests: XCTestCase {
    func testSetPilotSendsBodyToBulbIP() throws {
        let transport = FakeWizTransport(reply: .success(json(["result": ["success": true]])))
        try WizClient.setPilot(ip: "10.0.0.7", parameters: [.bool("state", true)], signingKey: nil, transport: transport)
        XCTAssertEqual(transport.sent.values.map(\.ip), ["10.0.0.7"])
        XCTAssertEqual(transport.sent.values.first?.payload, #"{"method":"setPilot","params":{"state":true}}"#)
    }

    func testSetPilotPropagatesTimeout() {
        let transport = FakeWizTransport(reply: .failure(.timeout))
        XCTAssertThrowsError(try WizClient.setPilot(ip: "10.0.0.7", parameters: [], signingKey: nil, transport: transport)) { error in
            guard case WizConnectionError.timeout = error else { return XCTFail("\(error)") }
        }
    }

    func testSetPilotSurfacesDeviceRejection() {
        let transport = FakeWizTransport(reply: .success(json(["error": ["code": -32602]])))
        XCTAssertThrowsError(try WizClient.setPilot(ip: "10.0.0.7", parameters: [], signingKey: nil, transport: transport)) { error in
            guard case WizConnectionError.signedCommandsRequired = error else { return XCTFail("\(error)") }
        }
    }

    func testReadStateSendsGetPilotAndParsesReply() throws {
        let transport = FakeWizTransport(reply: .success(json(["result": ["mac": "AB", "state": true]])))
        let light = try WizClient.readState(ip: "10.0.0.8", transport: transport)
        XCTAssertEqual(transport.sent.values.first?.payload, #"{"method":"getPilot","params":{}}"#)
        XCTAssertEqual(light.id, "ab")
        XCTAssertTrue(light.isOn)
    }
}
