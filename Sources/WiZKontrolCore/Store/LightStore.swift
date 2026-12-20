import Foundation
import Combine

@MainActor
public final class LightStore: ObservableObject {
    @Published public private(set) var lights: [SmartLight] = []
    @Published public var isScanning = false
    @Published public var statusMessage: String?
    @Published public var statusIsError = false
    @Published public var isShowingSettings = false
    @Published public var signingKeyDraft = ""
    @Published public var homeAssistantURLDraft: String
    @Published public var homeAssistantTokenDraft = ""
    @Published public var language: AppLanguage {
        didSet { defaults.set(language.rawValue, forKey: AppLanguage.defaultsKey) }
    }

    private let dependencies: LightStoreDependencies
    private let defaults: UserDefaults
    private let namesKey = "lightNames"
    private var savedNames: [String: String]
    private let savedHomeAssistantURLKey = "homeAssistantURL"

    /// Creates the store with live Keychain, UserDefaults and network access and starts a scan.
    public convenience init() {
        self.init(dependencies: .live, defaults: .standard, autoScan: true)
    }

    init(dependencies: LightStoreDependencies, defaults: UserDefaults, autoScan: Bool) {
        self.dependencies = dependencies
        self.defaults = defaults
        savedNames = defaults.dictionary(forKey: namesKey) as? [String: String] ?? [:]
        signingKeyDraft = dependencies.secrets.read(service: KeychainStore.wizService, account: KeychainStore.wizAccount) ?? ""
        homeAssistantTokenDraft = dependencies.secrets.read(service: KeychainStore.homeAssistantService, account: KeychainStore.homeAssistantAccount) ?? ""
        homeAssistantURLDraft = defaults.string(forKey: savedHomeAssistantURLKey) ?? ""
        language = AppLanguage.saved(in: defaults)
        if autoScan { scan() }
    }

    public func scan() {
        guard !isScanning else { return }
        isScanning = true
        statusMessage = nil
        let server = homeAssistantURLDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let token = dependencies.secrets.read(service: KeychainStore.homeAssistantService, account: KeychainStore.homeAssistantAccount) ?? ""

        let dependencies = dependencies
        let wizTask = Task.detached(priority: .userInitiated) { try? dependencies.discoverWiz() }
        let homeAssistantTask = Task.detached(priority: .userInitiated) { () -> Result<[SmartLight], HomeAssistantError>? in
            guard !server.isEmpty, !token.isEmpty else { return nil }
            do { return .success(try await dependencies.discoverHomeAssistant(server, token)) }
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

    public func rename(_ id: String, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        savedNames[id] = name
        defaults.set(savedNames, forKey: namesKey)
        update(id) { $0.name = name }
        statusMessage = L("Ampul adı kaydedildi. Bu ad bu Mac'te WiZ Kontrol için geçerlidir.", language)
        statusIsError = false
    }

    public func setPower(_ light: SmartLight, isOn: Bool) {
        update(light.id) { $0.isOn = isOn }
        send(light, parameters: [.bool("state", isOn)], service: isOn ? "turn_on" : "turn_off")
    }

    public func setBrightness(_ light: SmartLight, value: Double, commit: Bool) {
        update(light.id) { $0.brightness = value }
        if commit {
            send(light, parameters: [.bool("state", true), .integer("dimming", Int(value.rounded()))], data: ["brightness_pct": Int(value.rounded())])
        }
    }

    public func setTemperature(_ light: SmartLight, value: Double, commit: Bool) {
        update(light.id) { $0.temperature = value }
        if commit {
            send(light, parameters: [.bool("state", true), .integer("temp", Int(value.rounded()))], data: ["color_temp_kelvin": Int(value.rounded())])
        }
    }

    public func setColor(_ light: SmartLight, red: Int, green: Int, blue: Int) {
        update(light.id) { $0.red = red; $0.green = green; $0.blue = blue; $0.isOn = true }
        send(light, parameters: [.bool("state", true), .integer("r", red), .integer("g", green), .integer("b", blue)], data: ["rgb_color": [red, green, blue]])
    }

    public func setAllPower(_ isOn: Bool) {
        for light in lights { setPower(light, isOn: isOn) }
    }

    public func scene(_ name: String) {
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

    public func connectHomeAssistant() {
        let server = homeAssistantURLDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let token = homeAssistantTokenDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !server.isEmpty, !token.isEmpty else {
            statusMessage = L("Home Assistant sunucu adresini ve erişim belirtecini gir.", language)
            statusIsError = true
            return
        }
        do {
            try dependencies.secrets.save(token, service: KeychainStore.homeAssistantService, account: KeychainStore.homeAssistantAccount)
            defaults.set(server, forKey: savedHomeAssistantURLKey)
            statusMessage = nil
            scan()
        } catch {
            statusMessage = LF("Home Assistant belirteci kaydedilemedi: %@", language, error.localizedDescription)
            statusIsError = true
        }
    }

    public func disconnectHomeAssistant() {
        defaults.removeObject(forKey: savedHomeAssistantURLKey)
        try? dependencies.secrets.save(nil, service: KeychainStore.homeAssistantService, account: KeychainStore.homeAssistantAccount)
        homeAssistantURLDraft = ""
        homeAssistantTokenDraft = ""
        scan()
    }

    public func saveSigningKey() {
        let key = signingKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard key.isEmpty || (key.count == 32 && key.allSatisfy(\.isHexDigit)) else {
            statusMessage = L("Anahtar 32 karakterlik onaltılık değer olmalı.", language)
            statusIsError = true
            return
        }
        do {
            try dependencies.secrets.save(key.isEmpty ? nil : key, service: KeychainStore.wizService, account: KeychainStore.wizAccount)
            statusMessage = L(key.isEmpty ? "İmzalı bağlantı anahtarı kaldırıldı." : "Bağlantı anahtarı güvenli şekilde kaydedildi.", language)
            statusIsError = false
        } catch {
            statusMessage = LF("Anahtar kaydedilemedi: %@", language, error.localizedDescription)
            statusIsError = true
        }
    }

    public func importSigningKey(from url: URL) {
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
        let signingKey = dependencies.secrets.read(service: KeychainStore.wizService, account: KeychainStore.wizAccount)
        let server = defaults.string(forKey: savedHomeAssistantURLKey) ?? ""
        let token = dependencies.secrets.read(service: KeychainStore.homeAssistantService, account: KeychainStore.homeAssistantAccount) ?? ""
        let dependencies = dependencies
        Task { [weak self] in
            do {
                if light.provider == .wiz {
                    try await Task.detached(priority: .userInitiated) {
                        try dependencies.setPilot(light.ipAddress ?? "", parameters, signingKey)
                    }.value
                } else {
                    try await dependencies.callHomeAssistant(server, token, light.nativeID, service, data)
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
