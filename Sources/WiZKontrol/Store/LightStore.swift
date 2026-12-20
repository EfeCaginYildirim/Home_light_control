import Foundation
import Combine
import Security
import AppKit
import UniformTypeIdentifiers

@MainActor
final class LightStore: ObservableObject {
    @Published private(set) var lights: [SmartLight] = []
    @Published var isScanning = false
    @Published var statusMessage: String?
    @Published var statusIsError = false
    @Published var isShowingSettings = false
    @Published var signingKeyDraft = ""
    @Published var homeAssistantURLDraft: String
    @Published var homeAssistantTokenDraft = ""
    @Published var language: AppLanguage {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: "appLanguage") }
    }

    private let namesKey = "lightNames"
    private var savedNames: [String: String] = UserDefaults.standard.dictionary(forKey: "lightNames") as? [String: String] ?? [:]
    private let savedHomeAssistantURLKey = "homeAssistantURL"

    init() {
        signingKeyDraft = KeychainStore.read(service: KeychainStore.wizService, account: KeychainStore.wizAccount) ?? ""
        homeAssistantTokenDraft = KeychainStore.read(service: KeychainStore.homeAssistantService, account: KeychainStore.homeAssistantAccount) ?? ""
        homeAssistantURLDraft = UserDefaults.standard.string(forKey: "homeAssistantURL") ?? ""
        language = .saved
        scan()
    }

    func scan() {
        guard !isScanning else { return }
        isScanning = true
        statusMessage = nil
        let server = homeAssistantURLDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let token = KeychainStore.read(service: KeychainStore.homeAssistantService, account: KeychainStore.homeAssistantAccount) ?? ""

        let wizTask = Task.detached(priority: .userInitiated) { try? WizClient.discover() }
        let homeAssistantTask = Task.detached(priority: .userInitiated) { () -> Result<[SmartLight], HomeAssistantError>? in
            guard !server.isEmpty, !token.isEmpty else { return nil }
            do { return .success(try await HomeAssistantClient.discover(server: server, token: token)) }
            catch let error as HomeAssistantError { return .failure(error) }
            catch { return .failure(.server(error.localizedDescription)) }
        }

        Task { [weak self] in
            let (wizLights, homeAssistantResult) = await (wizTask.value, homeAssistantTask.value)
            guard let self else { return }
            self.isScanning = false
            var found = wizLights ?? []
            if case .success(let homeAssistantLights)? = homeAssistantResult {
                found.append(contentsOf: homeAssistantLights)
            }
            self.lights = found.map { light in
                var copy = light
                if let name = self.savedNames[light.id] { copy.name = name }
                return copy
            }
            if case .failure(let error)? = homeAssistantResult {
                self.statusMessage = error.message(language: self.language)
                self.statusIsError = true
            } else {
                self.statusMessage = found.isEmpty ? L("Ampul bulunamadı.", self.language) : LF("%d ampul bağlandı", self.language, found.count)
                self.statusIsError = false
            }
        }
    }

    func rename(_ id: String, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        savedNames[id] = name
        UserDefaults.standard.set(savedNames, forKey: namesKey)
        update(id) { $0.name = name }
        statusMessage = L("Ampul adı kaydedildi. Bu ad bu Mac'te WiZ Kontrol için geçerlidir.", language)
        statusIsError = false
    }

    func setPower(_ light: SmartLight, isOn: Bool) {
        update(light.id) { $0.isOn = isOn }
        send(light, parameters: [.bool("state", isOn)], service: isOn ? "turn_on" : "turn_off")
    }

    func setBrightness(_ light: SmartLight, value: Double, commit: Bool) {
        update(light.id) { $0.brightness = value }
        if commit {
            send(light, parameters: [.bool("state", true), .integer("dimming", Int(value.rounded()))], data: ["brightness_pct": Int(value.rounded())])
        }
    }

    func setTemperature(_ light: SmartLight, value: Double, commit: Bool) {
        update(light.id) { $0.temperature = value }
        if commit {
            send(light, parameters: [.bool("state", true), .integer("temp", Int(value.rounded()))], data: ["color_temp_kelvin": Int(value.rounded())])
        }
    }

    func setColor(_ light: SmartLight, red: Int, green: Int, blue: Int) {
        update(light.id) { $0.red = red; $0.green = green; $0.blue = blue; $0.isOn = true }
        send(light, parameters: [.bool("state", true), .integer("r", red), .integer("g", green), .integer("b", blue)], data: ["rgb_color": [red, green, blue]])
    }

    func setAllPower(_ isOn: Bool) {
        for light in lights { setPower(light, isOn: isOn) }
    }

    func scene(_ name: String) {
        for light in lights {
            switch name {
            case "Rahatla":
                update(light.id) { $0.isOn = true; $0.temperature = 2700; $0.brightness = 55 }
                send(light, parameters: [.bool("state", true), .integer("temp", 2700), .integer("dimming", 55)], data: sceneData(light, kelvin: 2700, brightness: 55))
            case "Odak":
                update(light.id) { $0.isOn = true; $0.temperature = 5000; $0.brightness = 100 }
                send(light, parameters: [.bool("state", true), .integer("temp", 5000), .integer("dimming", 100)], data: sceneData(light, kelvin: 5000, brightness: 100))
            default:
                update(light.id) { $0.isOn = true; $0.temperature = 2400; $0.brightness = 12 }
                send(light, parameters: [.bool("state", true), .integer("temp", 2400), .integer("dimming", 12)], data: sceneData(light, kelvin: 2400, brightness: 12))
            }
        }
    }

    func connectHomeAssistant() {
        let server = homeAssistantURLDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let token = homeAssistantTokenDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !server.isEmpty, !token.isEmpty else {
            statusMessage = L("Home Assistant sunucu adresini ve erişim belirtecini gir.", language)
            statusIsError = true
            return
        }
        do {
            try KeychainStore.save(token, service: KeychainStore.homeAssistantService, account: KeychainStore.homeAssistantAccount)
            UserDefaults.standard.set(server, forKey: savedHomeAssistantURLKey)
            statusMessage = nil
            scan()
        } catch {
            statusMessage = LF("Home Assistant belirteci kaydedilemedi: %@", language, error.localizedDescription)
            statusIsError = true
        }
    }

    func disconnectHomeAssistant() {
        UserDefaults.standard.removeObject(forKey: savedHomeAssistantURLKey)
        try? KeychainStore.save(nil, service: KeychainStore.homeAssistantService, account: KeychainStore.homeAssistantAccount)
        homeAssistantURLDraft = ""
        homeAssistantTokenDraft = ""
        scan()
    }

    func saveSigningKey() {
        let key = signingKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard key.isEmpty || (key.count == 32 && key.allSatisfy(\.isHexDigit)) else {
            statusMessage = L("Anahtar 32 karakterlik onaltılık değer olmalı.", language)
            statusIsError = true
            return
        }
        do {
            try KeychainStore.save(key.isEmpty ? nil : key, service: KeychainStore.wizService, account: KeychainStore.wizAccount)
            statusMessage = L(key.isEmpty ? "İmzalı bağlantı anahtarı kaldırıldı." : "Bağlantı anahtarı güvenli şekilde kaydedildi.", language)
            statusIsError = false
        } catch {
            statusMessage = LF("Anahtar kaydedilemedi: %@", language, error.localizedDescription)
            statusIsError = true
        }
    }

    func importSigningKeyFile() {
        let panel = NSOpenPanel()
        panel.title = L("WiZ yerel entegrasyon dosyasını seç", language)
        panel.message = L("WiZ uygulamasından indirilen ev dışa aktarım JSON dosyasını seç.", language)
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
                ? L("Dosyada udp_signing_key bulunamadı. WiZ uygulamasından yeni bir yerel entegrasyon dışa aktarımı al.", language)
                : LF("Dosya okunamadı: %@", language, error.localizedDescription)
            statusIsError = true
        }
    }

    private func send(_ light: SmartLight, parameters: [WizParameter], service: String = "turn_on", data: [String: Any] = [:]) {
        let signingKey = KeychainStore.read(service: KeychainStore.wizService, account: KeychainStore.wizAccount)
        let server = UserDefaults.standard.string(forKey: savedHomeAssistantURLKey) ?? ""
        let token = KeychainStore.read(service: KeychainStore.homeAssistantService, account: KeychainStore.homeAssistantAccount) ?? ""
        Task { [weak self] in
            do {
                if light.provider == .wiz {
                    try await Task.detached(priority: .userInitiated) {
                        try WizClient.setPilot(ip: light.ipAddress ?? "", parameters: parameters, signingKey: signingKey)
                    }.value
                } else {
                    try await HomeAssistantClient.call(server: server, token: token, entityID: light.nativeID, service: service, data: data)
                }
                self?.statusMessage = nil
                self?.statusIsError = false
            } catch {
                self?.statusMessage = localizedErrorMessage(error, language: self?.language ?? .turkish)
                self?.statusIsError = true
            }
        }
    }

    private func update(_ id: String, change: (inout SmartLight) -> Void) {
        guard let index = lights.firstIndex(where: { $0.id == id }) else { return }
        change(&lights[index])
    }

    private func sceneData(_ light: SmartLight, kelvin: Int, brightness: Int) -> [String: Any] {
        var data: [String: Any] = [:]
        if light.supportsBrightness { data["brightness_pct"] = brightness }
        if light.supportsColorTemperature { data["color_temp_kelvin"] = kelvin }
        return data
    }
}

private func localizedErrorMessage(_ error: Error, language: AppLanguage) -> String {
    if let error = error as? HomeAssistantError { return error.message(language: language) }
    if let error = error as? WizConnectionError {
        switch error {
        case .socket(let detail): return LF("Ağ bağlantısı kurulamadı: %@", language, detail)
        case .noDevices: return L("WiZ ampul bulunamadı. Mac ve ampuller aynı Wi-Fi ağında olmalı.", language)
        case .timeout: return L("Ampul yanıt vermedi. Wi-Fi bağlantısını kontrol edip yeniden dene.", language)
        case .invalidResponse: return L("Ampulden anlaşılmayan bir yanıt geldi.", language)
        case .signingKey: return L("WiZ bağlantı anahtarı geçersiz. Anahtar 32 karakterlik onaltılık bir değer olmalı.", language)
        case .rejected(let detail):
            if detail.contains("imzalı komut") { return L("WiZ evin imzalı komut istiyor.", language) }
            if detail.contains("WiZ anahtarı reddedildi") { return L("WiZ anahtarı reddedildi.", language) }
            return detail
        }
    }
    return error.localizedDescription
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
