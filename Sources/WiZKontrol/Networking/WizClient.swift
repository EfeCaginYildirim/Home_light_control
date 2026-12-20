import Foundation
import CryptoKit
import Darwin

struct WizParameter {
    let name: String
    let jsonValue: String

    static func bool(_ name: String, _ value: Bool) -> WizParameter {
        WizParameter(name: name, jsonValue: value ? "true" : "false")
    }

    static func integer(_ name: String, _ value: Int) -> WizParameter {
        WizParameter(name: name, jsonValue: String(value))
    }
}

enum LightProvider: String, Codable {
    case wiz
    case homeAssistant
}

struct SmartLight: Identifiable {
    let id: String
    let provider: LightProvider
    let nativeID: String
    let ipAddress: String?
    let model: String
    var name: String
    var isOn: Bool
    var brightness: Double
    var red: Int
    var green: Int
    var blue: Int
    var temperature: Double
    var supportsBrightness: Bool
    var supportsColor: Bool
    var supportsColorTemperature: Bool
}

enum WizConnectionError: LocalizedError {
    case socket(String)
    case noDevices
    case timeout
    case invalidResponse
    case rejected(String)
    case signingKey

    var errorDescription: String? {
        switch self {
        case .socket(let message): return "Ağ bağlantısı kurulamadı: \(message)"
        case .noDevices: return "WiZ ampul bulunamadı. Mac ve ampuller aynı Wi-Fi ağında olmalı."
        case .timeout: return "Ampul yanıt vermedi. Wi-Fi bağlantısını kontrol edip yeniden dene."
        case .invalidResponse: return "Ampulden anlaşılmayan bir yanıt geldi."
        case .rejected(let message): return message
        case .signingKey: return "WiZ bağlantı anahtarı geçersiz. Anahtar 32 karakterlik onaltılık bir değer olmalı."
        }
    }
}

enum WizClient {
    private static let port: UInt16 = 38899

    static func discover() throws -> [SmartLight] {
        let fd = try makeSocket(broadcast: true)
        defer { close(fd) }
        setReceiveTimeout(fd, milliseconds: 300)

        let request = Data("{\"method\":\"getSystemConfig\",\"params\":{}}".utf8)
        let destination = makeAddress(ip: "255.255.255.255", port: port)
        var found: [String: SmartLight] = [:]
        let endTime = Date().addingTimeInterval(3.2)

        while Date() < endTime {
            send(request, through: fd, to: destination)
            let roundEnd = Date().addingTimeInterval(0.9)
            while Date() < roundEnd {
                guard let (data, address) = receive(from: fd) else { continue }
                guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let result = root["result"] as? [String: Any] else { continue }
                let ip = addressIP(address)
                let mac = (result["mac"] as? String)?.lowercased() ?? ip
                let model = result["moduleName"] as? String ?? "WiZ"
                found[mac] = SmartLight(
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
                    supportsColor: true,
                    supportsColorTemperature: true
                )
            }
        }

        guard !found.isEmpty else { throw WizConnectionError.noDevices }
        return found.values.sorted { ($0.ipAddress ?? "").localizedStandardCompare($1.ipAddress ?? "") == .orderedAscending }.map { light in
            var updated = light
            if let ipAddress = light.ipAddress, let state = try? readState(ip: ipAddress) {
                updated.isOn = state.isOn
                updated.brightness = state.brightness
                updated.red = state.red
                updated.green = state.green
                updated.blue = state.blue
                updated.temperature = state.temperature
            }
            return updated
        }
    }

    static func readState(ip: String) throws -> SmartLight {
        let reply = try request(ip: ip, json: Data("{\"method\":\"getPilot\",\"params\":{}}".utf8))
        guard let root = try JSONSerialization.jsonObject(with: reply) as? [String: Any],
              let result = root["result"] as? [String: Any] else { throw WizConnectionError.invalidResponse }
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
            supportsColorTemperature: true
        )
    }

    static func setPilot(ip: String, parameters: [WizParameter], signingKey: String?) throws {
        let paramsJSON = "{" + parameters.map { "\(quote($0.name)):\($0.jsonValue)" }.joined(separator: ",") + "}"
        let body: String
        if let signingKey, !signingKey.isEmpty {
            guard let key = Data(hexString: signingKey), key.count == 16 else { throw WizConnectionError.signingKey }
            let signedParams = String(paramsJSON.dropLast()) + (parameters.isEmpty ? "" : ",") + "\"sigTs\":\(Int(Date().timeIntervalSince1970))}"
            let auth = HMAC<SHA256>.authenticationCode(for: Data(signedParams.utf8), using: SymmetricKey(data: key))
            let signature = Data(auth).base64EncodedString()
            body = "{\"method\":\"setPilot\",\"env\":\"pro\",\"params\":\(signedParams),\"hmac\":\(quote(signature))}"
        } else {
            body = "{\"method\":\"setPilot\",\"params\":\(paramsJSON)}"
        }
        let reply = try request(ip: ip, json: Data(body.utf8))
        guard let root = try? JSONSerialization.jsonObject(with: reply) as? [String: Any] else { throw WizConnectionError.invalidResponse }
        if let error = root["error"] as? [String: Any] {
            let code = error["code"] as? Int ?? 0
            if code == -32602 || code == -32605 {
                if signingKey == nil || signingKey?.isEmpty == true {
                    throw WizConnectionError.rejected("Ampuller bulundu; WiZ evin imzalı komut istiyor. Bağlantı ayarlarından WiZ dışa aktarım JSON dosyasını içe aktar.")
                }
                throw WizConnectionError.rejected("WiZ anahtarı reddedildi. WiZ uygulamasından güncel dışa aktarım JSON dosyasını alıp yeniden içe aktar.")
            }
            throw WizConnectionError.rejected(error["message"] as? String ?? "Ampul komutu kabul etmedi.")
        }
    }

    private static func request(ip: String, json: Data) throws -> Data {
        let fd = try makeSocket(broadcast: false)
        defer { close(fd) }
        setReceiveTimeout(fd, milliseconds: 1100)
        let target = makeAddress(ip: ip, port: port)
        send(json, through: fd, to: target)
        guard let (data, _) = receive(from: fd) else { throw WizConnectionError.timeout }
        return data
    }

    private static func makeSocket(broadcast: Bool) throws -> Int32 {
        let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard fd >= 0 else { throw WizConnectionError.socket(String(cString: strerror(errno))) }
        if broadcast {
            var yes: Int32 = 1
            _ = setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &yes, socklen_t(MemoryLayout<Int32>.size))
            _ = setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        }
        return fd
    }

    private static func setReceiveTimeout(_ fd: Int32, milliseconds: Int32) {
        var timeout = timeval(tv_sec: 0, tv_usec: Int32(milliseconds * 1000))
        _ = setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
    }

    private static func makeAddress(ip: String, port: UInt16) -> sockaddr_in {
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr = in_addr(s_addr: inet_addr(ip))
        return address
    }

    private static func send(_ data: Data, through fd: Int32, to address: sockaddr_in) {
        var destination = address
        data.withUnsafeBytes { bytes in
            withUnsafePointer(to: &destination) { pointer in
                _ = pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { socketAddress in
                    Darwin.sendto(fd, bytes.baseAddress, bytes.count, 0, socketAddress, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }
    }

    private static func receive(from fd: Int32) -> (Data, sockaddr_in)? {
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
        guard received > 0 else { return nil }
        return (Data(buffer.prefix(Int(received))), source)
    }

    private static func addressIP(_ address: sockaddr_in) -> String {
        var ip = address.sin_addr
        var text = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
        _ = inet_ntop(AF_INET, &ip, &text, socklen_t(INET_ADDRSTRLEN))
        return String(cString: text)
    }

    private static func quote(_ string: String) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: [string])) ?? Data("[\"\"]".utf8)
        let array = String(data: data, encoding: .utf8) ?? "[\"\"]"
        return String(array.dropFirst().dropLast())
    }
}

private extension Data {
    init?(hexString: String) {
        let cleaned = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleaned.count.isMultiple(of: 2) else { return nil }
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
