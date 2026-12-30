import Foundation
import CryptoKit
import Darwin

struct WizParameter: Equatable, Sendable {
    let name: String
    let jsonValue: String

    static func bool(_ name: String, _ value: Bool) -> WizParameter {
        WizParameter(name: name, jsonValue: value ? "true" : "false")
    }

    static func integer(_ name: String, _ value: Int) -> WizParameter {
        WizParameter(name: name, jsonValue: String(value))
    }
}

enum WizConnectionError: LocalizedError {
    case socket(String)
    case noDevices
    case timeout
    case invalidResponse
    /// The WiZ home requires signed commands but no signing key is saved.
    case signedCommandsRequired
    /// The bulb refused the saved signing key.
    case keyRejected
    /// Any other error reported by the bulb, with its message if it sent one.
    case device(String?)
    case signingKey

    var errorDescription: String? { message(language: .system) }

    func message(language: AppLanguage) -> String {
        switch self {
        case .socket(let detail): LF("Ağ bağlantısı kurulamadı: %@", language, detail)
        case .noDevices: L("WiZ ampul bulunamadı. Mac ve ampuller aynı Wi-Fi ağında olmalı.", language)
        case .timeout: L("Ampul yanıt vermedi. Wi-Fi bağlantısını kontrol edip yeniden dene.", language)
        case .invalidResponse: L("Ampulden anlaşılmayan bir yanıt geldi.", language)
        case .signedCommandsRequired: L("WiZ evin imzalı komut istiyor.", language)
        case .keyRejected: L("WiZ anahtarı reddedildi.", language)
        case .device(let detail): detail ?? L("Ampul komutu kabul etmedi.", language)
        case .signingKey: L("WiZ bağlantı anahtarı geçersiz. Anahtar 32 karakterlik onaltılık bir değer olmalı.", language)
        }
    }
}

/// Sends one UDP request to a bulb and returns its reply.
protocol WizTransport: Sendable {
    func request(ip: String, payload: Data) throws -> Data
}

/// Blocking BSD-socket transport used by the app.
struct BSDWizTransport: WizTransport {
    var port: UInt16 = WizProtocol.port
    var timeoutMilliseconds: Int32 = 1100

    func request(ip: String, payload: Data) throws -> Data {
        let target = try BSDSocket.address(ip: ip, port: port)
        let fd = try BSDSocket.make(broadcast: false)
        defer { close(fd) }
        try BSDSocket.setReceiveTimeout(fd, milliseconds: timeoutMilliseconds)
        // Connecting a UDP socket makes the kernel drop datagrams from any
        // other address, so only the bulb we asked can answer.
        try BSDSocket.connect(fd, to: target)
        try BSDSocket.send(payload, through: fd, to: nil)
        guard let (data, _) = try BSDSocket.receive(from: fd) else { throw WizConnectionError.timeout }
        return data
    }
}

/// Pure WiZ JSON-over-UDP message building and parsing (no I/O).
enum WizProtocol {
    static let port: UInt16 = 38899
    static let discoveryRequest = Data("{\"method\":\"getSystemConfig\",\"params\":{}}".utf8)
    static let getPilotRequest = Data("{\"method\":\"getPilot\",\"params\":{}}".utf8)

    /// Builds the setPilot request. With a signing key, `sigTs` is appended to
    /// the params object and the HMAC is computed over those exact bytes.
    static func setPilotBody(parameters: [WizParameter], signingKey: String?, timestamp: Int) throws -> String {
        let paramsJSON = "{" + parameters.map { "\(quote($0.name)):\($0.jsonValue)" }.joined(separator: ",") + "}"
        guard let signingKey, !signingKey.isEmpty else {
            return "{\"method\":\"setPilot\",\"params\":\(paramsJSON)}"
        }
        guard let key = Data(hexString: signingKey), key.count == 16 else { throw WizConnectionError.signingKey }
        let signedParams = String(paramsJSON.dropLast()) + (parameters.isEmpty ? "" : ",") + "\"sigTs\":\(timestamp)}"
        let auth = HMAC<SHA256>.authenticationCode(for: Data(signedParams.utf8), using: SymmetricKey(data: key))
        let signature = Data(auth).base64EncodedString()
        return "{\"method\":\"setPilot\",\"env\":\"pro\",\"params\":\(signedParams),\"hmac\":\(quote(signature))}"
    }

    static func validateSetPilotReply(_ reply: Data, signingKey: String?) throws {
        guard let root = try? JSONSerialization.jsonObject(with: reply) as? [String: Any] else { throw WizConnectionError.invalidResponse }
        guard let error = root["error"] as? [String: Any] else { return }
        let code = error["code"] as? Int ?? 0
        if code == -32602 || code == -32605 {
            let hasKey = !(signingKey ?? "").isEmpty
            throw hasKey ? WizConnectionError.keyRejected : WizConnectionError.signedCommandsRequired
        }
        throw WizConnectionError.device(error["message"] as? String)
    }

    static func parsePilot(_ reply: Data, ip: String) throws -> SmartLight {
        guard let root = try JSONSerialization.jsonObject(with: reply) as? [String: Any],
              let result = root["result"] as? [String: Any] else { throw WizConnectionError.invalidResponse }
        // A bulb only reports the values of its current mode, for example no
        // white temperature while it shows a color.
        var known: SmartLight.KnownState = []
        if result["state"] is Bool { known.insert(.power) }
        if result["dimming"] is NSNumber { known.insert(.brightness) }
        if ["r", "g", "b"].allSatisfy({ result[$0] is NSNumber }) { known.insert(.color) }
        if result["temp"] is NSNumber { known.insert(.temperature) }
        return SmartLight(
            id: (result["mac"] as? String)?.lowercased() ?? ip,
            provider: .wiz,
            nativeID: (result["mac"] as? String)?.lowercased() ?? ip,
            ipAddress: ip,
            model: "WiZ",
            name: "WiZ ampul",
            isOn: result["state"] as? Bool ?? false,
            brightness: (result["dimming"] as? NSNumber)?.doubleValue ?? 70,
            red: (result["r"] as? NSNumber)?.intValue ?? 255,
            green: (result["g"] as? NSNumber)?.intValue ?? 224,
            blue: (result["b"] as? NSNumber)?.intValue ?? 176,
            temperature: (result["temp"] as? NSNumber)?.doubleValue ?? 3000,
            supportsBrightness: true,
            supportsColor: true,
            supportsColorTemperature: true,
            knownState: known
        )
    }

    /// Parses a getSystemConfig reply; returns nil for packets without a result.
    static func parseDiscoveryReply(_ data: Data, ip: String) -> SmartLight? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let result = root["result"] as? [String: Any] else { return nil }
        let mac = (result["mac"] as? String)?.lowercased() ?? ip
        let model = result["moduleName"] as? String ?? "WiZ"
        let capabilities = capabilities(ofModule: model)
        return SmartLight(
            id: mac,
            provider: .wiz,
            nativeID: mac,
            ipAddress: ip,
            model: model,
            name: model.lowercased().contains("strip") ? "WiZ şerit" : "WiZ ampul",
            isOn: false,
            brightness: 70,
            red: 255,
            green: 224,
            blue: 176,
            temperature: 3000,
            supportsBrightness: true,
            supportsColor: capabilities.color,
            supportsColorTemperature: capabilities.temperature,
            knownState: []
        )
    }

    /// Reads the light type from the second part of a module name such as
    /// "ESP01_SHTW1C_31": SH/DH is a single or dual head, then RGB (color and
    /// white tones), TW (tunable white) or DW (dimmable only). Source: pywizlight's
    /// bulblibrary.py. Other names keep every control, so no bulb loses a feature.
    private static func capabilities(ofModule name: String) -> (color: Bool, temperature: Bool) {
        let parts = name.uppercased().split(separator: "_", omittingEmptySubsequences: false)
        guard parts.count > 1 else { return (true, true) }
        if ["SHTW", "DHTW"].contains(where: parts[1].hasPrefix) { return (false, true) }
        if ["SHDW", "DHDW"].contains(where: parts[1].hasPrefix) { return (false, false) }
        return (true, true)
    }

    private static func quote(_ string: String) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: [string])) ?? Data("[\"\"]".utf8)
        let array = String(data: data, encoding: .utf8) ?? "[\"\"]"
        return String(array.dropFirst().dropLast())
    }
}

enum WizClient {
    static func discover() throws -> [SmartLight] {
        let fd = try BSDSocket.make(broadcast: true)
        defer { close(fd) }
        try BSDSocket.setReceiveTimeout(fd, milliseconds: 300)

        let destination = try BSDSocket.address(ip: "255.255.255.255", port: WizProtocol.port)
        var found: [String: SmartLight] = [:]
        let endTime = Date().addingTimeInterval(3.2)

        while Date() < endTime {
            try BSDSocket.send(WizProtocol.discoveryRequest, through: fd, to: destination)
            let roundEnd = Date().addingTimeInterval(0.9)
            while Date() < roundEnd {
                guard let (data, address) = try BSDSocket.receive(from: fd),
                      let light = WizProtocol.parseDiscoveryReply(data, ip: BSDSocket.ip(of: address)) else { continue }
                found[light.id] = light
            }
        }

        guard !found.isEmpty else { throw WizConnectionError.noDevices }
        let sorted = found.values.sorted { ($0.ipAddress ?? "").localizedStandardCompare($1.ipAddress ?? "") == .orderedAscending }
        return refreshStates(of: sorted) { try readState(ip: $0) }
    }

    /// Copies each light's live state (power, brightness, color, temperature) from `readState`;
    /// lights whose state cannot be read stay unknown.
    /// Reads run in parallel so N silent bulbs cost one timeout, not N.
    static func refreshStates(of lights: [SmartLight], readState: (String) throws -> SmartLight) -> [SmartLight] {
        var states = [SmartLight?](repeating: nil, count: lights.count)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: lights.count) { index in
            guard let ipAddress = lights[index].ipAddress, let state = try? readState(ipAddress) else { return }
            lock.lock()
            states[index] = state
            lock.unlock()
        }
        return zip(lights, states).map { light, state in
            var updated = light
            if let state { updated.update(from: state) }
            return updated
        }
    }

    static func readState(ip: String, transport: WizTransport = BSDWizTransport()) throws -> SmartLight {
        let reply = try transport.request(ip: ip, payload: WizProtocol.getPilotRequest)
        return try WizProtocol.parsePilot(reply, ip: ip)
    }

    static func setPilot(
        ip: String,
        parameters: [WizParameter],
        signingKey: String?,
        transport: WizTransport = BSDWizTransport(),
        now: () -> Date = Date.init
    ) throws {
        let body = try WizProtocol.setPilotBody(
            parameters: parameters,
            signingKey: signingKey,
            timestamp: Int(now().timeIntervalSince1970)
        )
        let reply = try transport.request(ip: ip, payload: Data(body.utf8))
        try WizProtocol.validateSetPilotReply(reply, signingKey: signingKey)
    }
}

/// Thin wrappers over BSD UDP socket calls.
enum BSDSocket {
    static func make(broadcast: Bool) throws -> Int32 {
        let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard fd >= 0 else { throw WizConnectionError.socket(String(cString: strerror(errno))) }
        if broadcast {
            var yes: Int32 = 1
            _ = setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &yes, socklen_t(MemoryLayout<Int32>.size))
            _ = setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        }
        return fd
    }

    static func setReceiveTimeout(_ fd: Int32, milliseconds: Int32) throws {
        // tv_usec must stay below 1_000_000, or setsockopt fails with EDOM.
        var timeout = timeval(tv_sec: Int(milliseconds / 1000), tv_usec: Int32(milliseconds % 1000) * 1000)
        guard setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size)) == 0 else {
            throw lastError()
        }
    }

    /// Builds an IPv4 address; rejects anything that is not a dotted-quad literal.
    static func address(ip: String, port: UInt16) throws -> sockaddr_in {
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        guard inet_pton(AF_INET, ip, &address.sin_addr) == 1 else {
            throw WizConnectionError.socket("Invalid IPv4 address: \(ip)")
        }
        return address
    }

    static func connect(_ fd: Int32, to address: sockaddr_in) throws {
        var target = address
        let result = withUnsafePointer(to: &target) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { socketAddress in
                Darwin.connect(fd, socketAddress, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard result == 0 else { throw lastError() }
    }

    /// Sends a datagram; `address` is nil for a connected socket.
    static func send(_ data: Data, through fd: Int32, to address: sockaddr_in?) throws {
        let sent: Int = data.withUnsafeBytes { bytes in
            guard var destination = address else { return Darwin.send(fd, bytes.baseAddress, bytes.count, 0) }
            return withUnsafePointer(to: &destination) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { socketAddress in
                    Darwin.sendto(fd, bytes.baseAddress, bytes.count, 0, socketAddress, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }
        guard sent >= 0 else { throw lastError() }
    }

    /// Returns nil when the receive timeout expires; throws on real socket errors
    /// (e.g. network down, ICMP port unreachable on a connected socket).
    static func receive(from fd: Int32) throws -> (Data, sockaddr_in)? {
        var buffer = [UInt8](repeating: 0, count: 8192)
        var source = sockaddr_in()
        var sourceLength = socklen_t(MemoryLayout<sockaddr_in>.size)
        let received = buffer.withUnsafeMutableBytes { bytes in
            withUnsafeMutablePointer(to: &source) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { socketAddress in
                    recvfrom(fd, bytes.baseAddress, bytes.count, 0, socketAddress, &sourceLength)
                }
            }
        }
        if received < 0 {
            if errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR { return nil }
            throw lastError()
        }
        guard received > 0 else { return nil }
        return (Data(buffer.prefix(Int(received))), source)
    }

    private static func lastError() -> WizConnectionError {
        .socket(String(cString: strerror(errno)))
    }

    static func ip(of address: sockaddr_in) -> String {
        var ip = address.sin_addr
        var text = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
        _ = inet_ntop(AF_INET, &ip, &text, socklen_t(INET_ADDRSTRLEN))
        return String(cString: text)
    }
}

private extension Data {
    init?(hexString: String) {
        let cleaned = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
        // UInt8(_:radix:) accepts a leading +/-, so check the characters explicitly.
        guard cleaned.count.isMultiple(of: 2),
              cleaned.unicodeScalars.allSatisfy({ CharacterSet(charactersIn: "0123456789abcdefABCDEF").contains($0) }) else { return nil }
        var data = Data(capacity: cleaned.count / 2)
        var index = cleaned.startIndex
        while index < cleaned.endIndex {
            let next = cleaned.index(index, offsetBy: 2)
            guard let byte = UInt8(cleaned[index..<next], radix: 16) else { return nil }
            data.append(byte)
            index = next
        }
        self = data
    }
}
