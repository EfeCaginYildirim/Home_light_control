import CryptoKit
import XCTest
@testable import WiZKontrolCore

final class WizProtocolTests: XCTestCase {
    private let key = "00112233445566778899aabbccddeeff"

    // MARK: setPilot body

    func testUnsignedBodyListsParametersInOrder() throws {
        let body = try WizProtocol.setPilotBody(
            parameters: [.bool("state", true), .integer("dimming", 55)],
            signingKey: nil,
            timestamp: 1
        )
        XCTAssertEqual(body, #"{"method":"setPilot","params":{"state":true,"dimming":55}}"#)
    }

    func testEmptySigningKeyIsTreatedAsUnsigned() throws {
        let body = try WizProtocol.setPilotBody(parameters: [.bool("state", false)], signingKey: "", timestamp: 1)
        XCTAssertEqual(body, #"{"method":"setPilot","params":{"state":false}}"#)
    }

    /// Golden test: the bulb verifies the HMAC over these exact bytes, so the
    /// signed params string (sigTs appended last) must not change.
    func testSignedBodyMatchesGoldenFormat() throws {
        let body = try WizProtocol.setPilotBody(
            parameters: [.bool("state", true), .integer("dimming", 55)],
            signingKey: key,
            timestamp: 1_700_000_000
        )
        let signedParams = #"{"state":true,"dimming":55,"sigTs":1700000000}"#
        let expectedSignature = hmac(signedParams).replacingOccurrences(of: "/", with: "\\/")
        XCTAssertEqual(
            body,
            #"{"method":"setPilot","env":"pro","params":"# + signedParams + #","hmac":""# + expectedSignature + #""}"#
        )
    }

    func testSignedBodyWithoutParametersOnlyContainsTimestamp() throws {
        let body = try WizProtocol.setPilotBody(parameters: [], signingKey: key, timestamp: 42)
        XCTAssertTrue(body.contains(#""params":{"sigTs":42}"#), body)
    }

    func testSigningKeyMustBe16HexBytes() {
        for badKey in ["abc", "zz112233445566778899aabbccddeeff", "0011223344556677",
                       "+0112233445566778899aabbccddeeff", "-0112233445566778899aabbccddeeff"] {
            XCTAssertThrowsError(try WizProtocol.setPilotBody(parameters: [], signingKey: badKey, timestamp: 0), badKey) { error in
                guard case WizConnectionError.signingKey = error else { return XCTFail("\(error)") }
            }
        }
    }

    // MARK: setPilot reply

    func testSuccessfulReplyIsAccepted() throws {
        XCTAssertNoThrow(try WizProtocol.validateSetPilotReply(json(["result": ["success": true]]), signingKey: nil))
    }

    func testUnreadableReplyIsInvalidResponse() {
        XCTAssertThrowsError(try WizProtocol.validateSetPilotReply(Data("nope".utf8), signingKey: nil)) { error in
            guard case WizConnectionError.invalidResponse = error else { return XCTFail("\(error)") }
        }
    }

    func testSignatureErrorWithoutKeyAsksForImport() {
        for code in [-32602, -32605] {
            let reply = json(["error": ["code": code, "message": "x"]])
            XCTAssertThrowsError(try WizProtocol.validateSetPilotReply(reply, signingKey: nil)) { error in
                guard case WizConnectionError.signedCommandsRequired = error else { return XCTFail("\(error)") }
            }
        }
    }

    func testSignatureErrorWithKeyReportsRejectedKey() {
        let reply = json(["error": ["code": -32602, "message": "x"]])
        XCTAssertThrowsError(try WizProtocol.validateSetPilotReply(reply, signingKey: key)) { error in
            guard case WizConnectionError.keyRejected = error else { return XCTFail("\(error)") }
        }
    }

    func testOtherErrorsPassDeviceMessageThrough() {
        let reply = json(["error": ["code": -1, "message": "busy"]])
        XCTAssertThrowsError(try WizProtocol.validateSetPilotReply(reply, signingKey: nil)) { error in
            guard case WizConnectionError.device(let message) = error else { return XCTFail("\(error)") }
            XCTAssertEqual(message, "busy")
        }
    }

    func testErrorWithoutMessageHasNoDeviceDetail() {
        let reply = json(["error": ["code": -1]])
        XCTAssertThrowsError(try WizProtocol.validateSetPilotReply(reply, signingKey: nil)) { error in
            guard case WizConnectionError.device(nil) = error else { return XCTFail("\(error)") }
        }
    }

    // MARK: getPilot / discovery parsing

    func testParsePilotReadsStateAndLowercasesMac() throws {
        let reply = json(["result": ["mac": "A8BB50AABBCC", "state": true, "dimming": 40, "r": 1, "g": 2, "b": 3, "temp": 4200]])
        let light = try WizProtocol.parsePilot(reply, ip: "10.0.0.5")
        XCTAssertEqual(light.id, "a8bb50aabbcc")
        XCTAssertEqual(light.ipAddress, "10.0.0.5")
        XCTAssertTrue(light.isOn)
        XCTAssertEqual(light.brightness, 40)
        XCTAssertEqual([light.red, light.green, light.blue], [1, 2, 3])
        XCTAssertEqual(light.temperature, 4200)
    }

    func testParsePilotFallsBackToDefaults() throws {
        let light = try WizProtocol.parsePilot(json(["result": [:]]), ip: "10.0.0.5")
        XCTAssertEqual(light.id, "10.0.0.5")
        XCTAssertFalse(light.isOn)
        XCTAssertEqual(light.brightness, 70)
        XCTAssertEqual([light.red, light.green, light.blue], [255, 224, 176])
        XCTAssertEqual(light.temperature, 3000)
    }

    func testParsePilotRejectsReplyWithoutResult() {
        XCTAssertThrowsError(try WizProtocol.parsePilot(json(["error": [:]]), ip: "10.0.0.5"))
    }

    func testDiscoveryReplyNamesStripsAndBulbs() {
        let strip = WizProtocol.parseDiscoveryReply(json(["result": ["mac": "AA", "moduleName": "ESP03_SHRGB3_01ABI_STRIP"]]), ip: "10.0.0.2")
        XCTAssertEqual(strip?.name, "WiZ şerit")
        XCTAssertEqual(strip?.id, "aa")
        XCTAssertEqual(strip?.model, "ESP03_SHRGB3_01ABI_STRIP")

        let bulb = WizProtocol.parseDiscoveryReply(json(["result": [:]]), ip: "10.0.0.3")
        XCTAssertEqual(bulb?.name, "WiZ ampul")
        XCTAssertEqual(bulb?.id, "10.0.0.3")
        XCTAssertEqual(bulb?.model, "WiZ")
    }

    func testCapabilitiesFollowTheModuleName() throws {
        let cases: [(model: String?, color: Bool, temperature: Bool)] = [
            ("ESP01_SHRGB1C_31", true, true),
            ("ESP20_DHRGB_01B", true, true),
            ("ESP03_SHRGB3_01ABI_STRIP", true, true),
            ("ESP01_SHTW1C_31", false, true),
            ("esp56_shtw3_01", false, true),
            ("ESP01_SHDW1C_31", false, false),
            ("ESP06_SHDW9_01", false, false),
            // Unknown or missing names keep every control.
            ("ESP99_NEWKIND_01", true, true),
            ("TW", true, true),
            ("ESP01_XX_SHDW", true, true),
            ("", true, true),
            (nil, true, true),
        ]
        for (model, color, temperature) in cases {
            let result = model.map { ["moduleName": $0] } ?? [:]
            let light = try XCTUnwrap(WizProtocol.parseDiscoveryReply(json(["result": result]), ip: "10.0.0.2"))
            XCTAssertEqual(light.supportsColor, color, model ?? "nil")
            XCTAssertEqual(light.supportsColorTemperature, temperature, model ?? "nil")
            XCTAssertTrue(light.supportsBrightness, model ?? "nil")
        }
    }

    /// getPilot replies carry no model, so a refresh must not reset capabilities.
    func testRefreshingStateKeepsCapabilities() throws {
        let light = try XCTUnwrap(WizProtocol.parseDiscoveryReply(
            json(["result": ["mac": "aa", "moduleName": "ESP01_SHDW1C_31"]]), ip: "10.0.0.2"
        ))
        let refreshed = WizClient.refreshStates(of: [light]) {
            try WizProtocol.parsePilot(json(["result": ["state": true]]), ip: $0)
        }
        XCTAssertEqual(refreshed.map(\.supportsColor), [false])
        XCTAssertEqual(refreshed.map(\.supportsColorTemperature), [false])
    }

    func testDiscoveryIgnoresNonResultPackets() {
        XCTAssertNil(WizProtocol.parseDiscoveryReply(Data("garbage".utf8), ip: "10.0.0.2"))
        XCTAssertNil(WizProtocol.parseDiscoveryReply(json(["method": "x"]), ip: "10.0.0.2"))
    }

    private func hmac(_ message: String) -> String {
        let keyData = Data(stride(from: 0, to: key.count, by: 2).map { offset -> UInt8 in
            let start = key.index(key.startIndex, offsetBy: offset)
            return UInt8(key[start..<key.index(start, offsetBy: 2)], radix: 16)!
        })
        let code = HMAC<SHA256>.authenticationCode(for: Data(message.utf8), using: SymmetricKey(data: keyData))
        return Data(code).base64EncodedString()
    }
}
