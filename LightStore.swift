import Foundation
import Combine
import Security
import AppKit
import UniformTypeIdentifiers

@MainActor
final class LightStore: ObservableObject {
    @Published private(set) var lights: [WizDiscoveredLight] = []
    @Published var isScanning = false
    @Published var statusMessage: String?
    @Published var statusIsError = false
    @Published var isShowingSettings = false
    @Published var signingKeyDraft = ""

    private let namesKey = "lightNames"
    private var savedNames: [String: String] = UserDefaults.standard.dictionary(forKey: "lightNames") as? [String: String] ?? [:]

    init() {
        signingKeyDraft = KeychainStore.read() ?? ""
        scan()
    }

    func scan() {
        guard !isScanning else { return }
        isScanning = true
        statusMessage = nil
        Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) { Result { try WizClient.discover() } }.value
            guard let self else { return }
            self.isScanning = false
            switch result {
            case .success(let found):
                self.lights = found.map { light in
                    var copy = light
                    if let name = self.savedNames[light.id] { copy.name = name }
                    return copy
                }
                self.statusMessage = found.isEmpty ? "Ampul bulunamadı." : "\(found.count) ampul bağlandı"
                self.statusIsError = false
            case .failure(let error):
                self.lights = []
                self.statusMessage = error.localizedDescription
                self.statusIsError = true
            }
        }
    }

    func rename(_ id: String, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        savedNames[id] = name
        UserDefaults.standard.set(savedNames, forKey: namesKey)
        update(id) { $0.name = name }
        statusMessage = "Ampul adı kaydedildi. Bu ad bu Mac'te WiZ Kontrol için geçerlidir."
        statusIsError = false
    }

    func setPower(_ light: WizDiscoveredLight, isOn: Bool) {
        update(light.id) { $0.isOn = isOn }
        send(light, parameters: [.bool("state", isOn)])
    }

    func setBrightness(_ light: WizDiscoveredLight, value: Double, commit: Bool) {
        update(light.id) { $0.brightness = value }
        if commit { send(light, parameters: [.bool("state", true), .integer("dimming", Int(value.rounded()))]) }
    }

    func setTemperature(_ light: WizDiscoveredLight, value: Double, commit: Bool) {
        update(light.id) { $0.temperature = value }
        if commit { send(light, parameters: [.bool("state", true), .integer("temp", Int(value.rounded()))]) }
    }

    func setColor(_ light: WizDiscoveredLight, red: Int, green: Int, blue: Int) {
        update(light.id) { $0.red = red; $0.green = green; $0.blue = blue; $0.isOn = true }
        send(light, parameters: [.bool("state", true), .integer("r", red), .integer("g", green), .integer("b", blue)])
    }

    func setAllPower(_ isOn: Bool) {
        for light in lights { setPower(light, isOn: isOn) }
    }

    func scene(_ name: String) {
        for light in lights {
            switch name {
            case "Rahatla":
                send(light, parameters: [.bool("state", true), .integer("temp", 2700), .integer("dimming", 55)])
                update(light.id) { $0.isOn = true; $0.temperature = 2700; $0.brightness = 55 }
            case "Odak":
                send(light, parameters: [.bool("state", true), .integer("temp", 5000), .integer("dimming", 100)])
                update(light.id) { $0.isOn = true; $0.temperature = 5000; $0.brightness = 100 }
            default:
                send(light, parameters: [.bool("state", true), .integer("temp", 2400), .integer("dimming", 12)])
                update(light.id) { $0.isOn = true; $0.temperature = 2400; $0.brightness = 12 }
            }
        }
    }

    func saveSigningKey() {
        let key = signingKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard key.isEmpty || (key.count == 32 && key.allSatisfy(\.isHexDigit)) else {
            statusMessage = "Anahtar 32 karakterlik onaltılık değer olmalı."
            statusIsError = true
            return
        }
        do {
            try KeychainStore.save(key.isEmpty ? nil : key)
            statusMessage = key.isEmpty ? "İmzalı bağlantı anahtarı kaldırıldı." : "Bağlantı anahtarı güvenli şekilde kaydedildi."
            statusIsError = false
        } catch {
            statusMessage = "Anahtar kaydedilemedi: \(error.localizedDescription)"
            statusIsError = true
        }
    }

    func importSigningKeyFile() {
        let panel = NSOpenPanel()
        panel.title = "WiZ yerel entegrasyon dosyasını seç"
        panel.message = "WiZ uygulamasından indirilen ev dışa aktarım JSON dosyasını seç."
        panel.allowedContentTypes = [.json]
        panel.allowsOtherFileTypes = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let hasScope = url.startAccessingSecurityScopedResource()
        defer { if hasScope { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            let json = try JSONSerialization.jsonObject(with: data)
            guard let key = findSigningKey(in: json), key.count == 32, key.allSatisfy(\.isHexDigit) else {
                throw WizConnectionError.signingKey
            }
            signingKeyDraft = key
            saveSigningKey()
        } catch {
            statusMessage = error.localizedDescription == WizConnectionError.signingKey.localizedDescription
                ? "Dosyada udp_signing_key bulunamadı. WiZ uygulamasından yeni bir yerel entegrasyon dışa aktarımı al."
                : "Dosya okunamadı: \(error.localizedDescription)"
            statusIsError = true
        }
    }

    private func send(_ light: WizDiscoveredLight, parameters: [WizParameter]) {
        let key = KeychainStore.read()
        Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                Result { try WizClient.setPilot(ip: light.ipAddress, parameters: parameters, signingKey: key) }
            }.value
            guard let self else { return }
            if case .failure(let error) = result {
                self.statusMessage = error.localizedDescription
                self.statusIsError = true
            } else {
                self.statusMessage = nil
                self.statusIsError = false
            }
        }
    }

    private func update(_ id: String, change: (inout WizDiscoveredLight) -> Void) {
        guard let index = lights.firstIndex(where: { $0.id == id }) else { return }
        change(&lights[index])
    }
}

private func findSigningKey(in value: Any) -> String? {
    if let dictionary = value as? [String: Any] {
        if let key = dictionary["udp_signing_key"] as? String { return key }
        for child in dictionary.values {
            if let key = findSigningKey(in: child) { return key }
        }
    } else if let array = value as? [Any] {
        for child in array {
            if let key = findSigningKey(in: child) { return key }
        }
    }
    return nil
}

private enum KeychainStore {
    private static let service = "com.codex.wiz-kontrol"
    private static let account = "udp-signing-key"

    static func read() -> String? {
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

    static func save(_ value: String?) throws {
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
