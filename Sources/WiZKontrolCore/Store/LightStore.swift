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

    // Saved connection settings, cached so commands don't hit the Keychain each time.
    private var signingKey: String?
    private var homeAssistantToken: String?
    private var homeAssistantURL: String

    /// Last state each light is known to be in (from a scan or a successful command),
    /// used to roll back optimistic UI updates when a command fails.
    private var confirmedLights: [String: SmartLight] = [:]
    /// Per-light command counter; only the newest command may roll back or report.
    private var commandGeneration: [String: Int] = [:]
    /// The light whose failed command produced the current error, if any.
    private var errorLightID: String?

    /// Creates the store with live Keychain, UserDefaults and network access and starts a scan.
    public convenience init() {
        self.init(dependencies: .live, defaults: .standard, autoScan: true)
    }

    init(dependencies: LightStoreDependencies, defaults: UserDefaults, autoScan: Bool) {
        self.dependencies = dependencies
        self.defaults = defaults
        savedNames = defaults.dictionary(forKey: namesKey) as? [String: String] ?? [:]
        signingKey = dependencies.secrets.read(service: KeychainStore.wizService, account: KeychainStore.wizAccount)
        homeAssistantToken = dependencies.secrets.read(service: KeychainStore.homeAssistantService, account: KeychainStore.homeAssistantAccount)
        homeAssistantURL = defaults.string(forKey: savedHomeAssistantURLKey) ?? ""
        signingKeyDraft = signingKey ?? ""
        homeAssistantTokenDraft = homeAssistantToken ?? ""
        homeAssistantURLDraft = homeAssistantURL
        language = AppLanguage.saved(in: defaults)
        if autoScan { scan() }
    }

    public func scan() {
        guard !isScanning else { return }
        isScanning = true
        statusMessage = nil
        errorLightID = nil
        // Use the saved connection, not a URL the user may still be typing.
        let server = homeAssistantURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let token = homeAssistantToken ?? ""

        let dependencies = dependencies
        let wizTask = Task.detached(priority: .userInitiated) { () -> Result<[SmartLight], Error> in
            do { return .success(try await BlockingIO.run(dependencies.discoverWiz)) }
            catch WizConnectionError.noDevices { return .success([]) }
            catch { return .failure(error) }
        }
        let homeAssistantTask = Task.detached(priority: .userInitiated) { () -> Result<[SmartLight], Error>? in
            guard !server.isEmpty, !token.isEmpty else { return nil }
            do { return .success(try await dependencies.discoverHomeAssistant(server, token)) }
            catch let error as HomeAssistantError { return .failure(error) }
            catch { return .failure(HomeAssistantError.server(error.localizedDescription)) }
        }

        Task { [weak self] in
            let (wizResult, homeAssistantResult) = await (wizTask.value, homeAssistantTask.value)
            guard let self else { return }
            self.isScanning = false
            let results = [wizResult] + (homeAssistantResult.map { [$0] } ?? [])
            let found = results.flatMap { (try? $0.get()) ?? [] }
            let errors = results.compactMap { result -> String? in
                guard case .failure(let error) = result else { return nil }
                return localizedErrorMessage(error, language: self.language)
            }
            self.lights = found.map { light in
                var copy = light
                if let name = self.savedNames[light.id] { copy.name = name }
                return copy
            }
            self.confirmedLights = Dictionary(self.lights.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
            if errors.isEmpty {
                self.statusMessage = found.isEmpty ? L("Ampul bulunamadı.", self.language) : LF("%d ampul bağlandı", self.language, found.count)
                self.statusIsError = false
            } else {
                self.statusMessage = errors.joined(separator: "\n")
                self.statusIsError = true
            }
        }
    }

    public func rename(_ id: String, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        savedNames[id] = name
        defaults.set(savedNames, forKey: namesKey)
        update(id) { $0.name = name }
        confirmedLights[id]?.name = name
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
            homeAssistantToken = token
            homeAssistantURL = server
            homeAssistantURLDraft = server
            homeAssistantTokenDraft = token
            statusMessage = nil
            scan()
        } catch {
            statusMessage = LF("Home Assistant belirteci kaydedilemedi: %@", language, error.localizedDescription)
            statusIsError = true
        }
    }

    public func disconnectHomeAssistant() {
        do {
            try dependencies.secrets.save(nil, service: KeychainStore.homeAssistantService, account: KeychainStore.homeAssistantAccount)
        } catch {
            statusMessage = LF("Home Assistant belirteci kaydedilemedi: %@", language, error.localizedDescription)
            statusIsError = true
            return
        }
        defaults.removeObject(forKey: savedHomeAssistantURLKey)
        homeAssistantToken = nil
        homeAssistantURL = ""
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
            signingKey = key.isEmpty ? nil : key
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
        let json: Any
        do {
            json = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
        } catch {
            statusMessage = LF("Dosya okunamadı: %@", language, error.localizedDescription)
            statusIsError = true
            return
        }
        guard let key = findSigningKey(in: json) else {
            statusMessage = L("Dosyada udp_signing_key bulunamadı. WiZ uygulamasından yeni bir yerel entegrasyon dışa aktarımı al.", language)
            statusIsError = true
            return
        }
        guard key.count == 32, key.allSatisfy(\.isHexDigit) else {
            statusMessage = localizedErrorMessage(WizConnectionError.signingKey, language: language)
            statusIsError = true
            return
        }
        signingKeyDraft = key
        saveSigningKey()
    }

    private func send(_ light: SmartLight, parameters: [WizParameter], service: String = "turn_on", data: [String: Any] = [:]) {
        let id = light.id
        let generation = (commandGeneration[id] ?? 0) + 1
        commandGeneration[id] = generation
        let expected = lights.first { $0.id == id }
        let signingKey = signingKey
        let server = homeAssistantURL
        let token = homeAssistantToken ?? ""
        let dependencies = dependencies
        Task { [weak self] in
            do {
                if light.provider == .wiz {
                    try await BlockingIO.run {
                        try dependencies.setPilot(light.ipAddress ?? "", parameters, signingKey)
                    }
                } else {
                    try await dependencies.callHomeAssistant(server, token, light.nativeID, service, data)
                }
                self?.commandSucceeded(id: id, generation: generation, state: expected)
            } catch {
                self?.commandFailed(id: id, generation: generation, error: error)
            }
        }
    }

    private func commandSucceeded(id: String, generation: Int, state: SmartLight?) {
        guard commandGeneration[id] == generation else { return }
        if let state { confirmedLights[id] = state }
        // Clear informational messages and this light's own error, but keep
        // an error that another light's command is still showing.
        if !statusIsError || errorLightID == id {
            statusMessage = nil
            statusIsError = false
            errorLightID = nil
        }
    }

    private func commandFailed(id: String, generation: Int, error: Error) {
        guard commandGeneration[id] == generation else { return }
        if let confirmed = confirmedLights[id], let index = lights.firstIndex(where: { $0.id == id }) {
            var restored = confirmed
            restored.name = lights[index].name
            lights[index] = restored
        }
        statusMessage = localizedErrorMessage(error, language: language)
        statusIsError = true
        errorLightID = id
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
