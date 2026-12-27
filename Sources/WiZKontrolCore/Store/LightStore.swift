import Foundation
import Combine

@MainActor
public final class LightStore: ObservableObject {
    @Published public private(set) var lights: [SmartLight] = []
    @Published public var isScanning = false
    @Published public private(set) var statusMessage: String?
    @Published public private(set) var statusIsError = false
    @Published public var isShowingSettings = false
    @Published public private(set) var customPresets: [CustomPreset] = []
    /// The preset open in the editor; nil when the editor is closed.
    @Published public var presetDraft: CustomPreset?
    @Published public var signingKeyDraft = ""
    @Published public var homeAssistantURLDraft: String
    @Published public var homeAssistantTokenDraft = ""
    @Published public var language: AppLanguage {
        didSet {
            defaults.set(language.rawValue, forKey: AppLanguage.defaultsKey)
            applyDisplayNames()
        }
    }

    private let dependencies: LightStoreDependencies
    private let defaults: UserDefaults
    private let namesKey = "lightNames"
    private let customPresetsKey = "customPresets"
    private var savedNames: [String: String]
    /// Names as reported by discovery, before custom names or translation.
    private var discoveredNames: [String: String] = [:]
    /// Generic names the WiZ client assigns; shown translated unless renamed.
    private static let defaultNameKeys: Set<String> = ["WiZ ampul", "WiZ şerit"]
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
    /// A scan was requested while one was running (e.g. after changing settings).
    private var rescanRequested = false

    /// Creates the store with live Keychain, UserDefaults and network access and starts a scan.
    public convenience init() {
        self.init(dependencies: .live, defaults: .standard, autoScan: true)
    }

    init(dependencies: LightStoreDependencies, defaults: UserDefaults, autoScan: Bool) {
        self.dependencies = dependencies
        self.defaults = defaults
        savedNames = defaults.dictionary(forKey: namesKey) as? [String: String] ?? [:]
        customPresets = defaults.data(forKey: customPresetsKey)
            .flatMap { try? JSONDecoder().decode([CustomPreset].self, from: $0) } ?? []
        signingKey = dependencies.secrets.read(service: KeychainStore.wizService, account: KeychainStore.wizAccount)
        homeAssistantToken = dependencies.secrets.read(service: KeychainStore.homeAssistantService, account: KeychainStore.homeAssistantAccount)
        homeAssistantURL = defaults.string(forKey: savedHomeAssistantURLKey) ?? ""
        signingKeyDraft = signingKey ?? ""
        homeAssistantTokenDraft = homeAssistantToken ?? ""
        homeAssistantURLDraft = homeAssistantURL
        language = AppLanguage.saved(in: defaults)
        if autoScan { scan() }
    }

    /// Refreshes the light list when the menu opens. Unlike `scan()`, it does
    /// nothing while a scan is already running (for example the launch scan),
    /// so opening the menu never stacks a second scan on top.
    public func refreshIfIdle() {
        guard !isScanning else { return }
        scan()
    }

    public func scan() {
        guard !isScanning else {
            rescanRequested = true
            return
        }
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
            self.discoveredNames = Dictionary(found.map { ($0.id, $0.name) }, uniquingKeysWith: { $1 })
            self.lights = found
            self.applyDisplayNames()
            self.confirmedLights = Dictionary(self.lights.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
            if self.rescanRequested {
                self.rescanRequested = false
                self.scan()
                return
            }
            if errors.isEmpty {
                self.statusMessage = found.isEmpty ? L("Ampul bulunamadı.", self.language) : LF("%d ampul bağlandı", self.language, found.count)
                self.statusIsError = false
            } else {
                self.statusMessage = errors.joined(separator: "\n")
                self.statusIsError = true
            }
        }
    }

    /// True when the Home Assistant URL being edited uses plain HTTP, so the
    /// access token would travel unencrypted on the network.
    public var homeAssistantURLIsInsecure: Bool {
        let text = homeAssistantURLDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        return URL(string: text)?.scheme?.lowercased() == "http"
    }

    public func rename(_ id: String, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            statusMessage = L("Ampul adı boş olamaz.", language)
            statusIsError = true
            return
        }
        savedNames[id] = name
        defaults.set(savedNames, forKey: namesKey)
        update(id) { $0.name = name }
        confirmedLights[id]?.name = name
        statusMessage = L("Ampul adı kaydedildi. Bu ad bu Mac'te WiZ Kontrol için geçerlidir.", language)
        statusIsError = false
    }

    public func setPower(_ light: SmartLight, isOn: Bool) {
        let change: (inout SmartLight) -> Void = { $0.isOn = isOn }
        update(light.id, change: change)
        send(light, parameters: [.bool("state", isOn)], service: isOn ? "turn_on" : "turn_off", applies: change)
    }

    public func setBrightness(_ light: SmartLight, value: Double, commit: Bool) {
        update(light.id) { $0.brightness = value }
        if commit {
            send(light, parameters: [.bool("state", true), .integer("dimming", Int(value.rounded()))], data: ["brightness_pct": Int(value.rounded())],
                 applies: { $0.isOn = true; $0.brightness = value })
        }
    }

    public func setTemperature(_ light: SmartLight, value: Double, commit: Bool) {
        update(light.id) { $0.temperature = value }
        if commit {
            send(light, parameters: [.bool("state", true), .integer("temp", Int(value.rounded()))], data: ["color_temp_kelvin": Int(value.rounded())],
                 applies: { $0.isOn = true; $0.temperature = value })
        }
    }

    public func setColor(_ light: SmartLight, red: Int, green: Int, blue: Int) {
        let change: (inout SmartLight) -> Void = { $0.red = red; $0.green = green; $0.blue = blue; $0.isOn = true }
        update(light.id, change: change)
        send(light, parameters: [.bool("state", true), .integer("r", red), .integer("g", green), .integer("b", blue)], data: ["rgb_color": [red, green, blue]],
             applies: change)
    }

    public func setAllPower(_ isOn: Bool) {
        for light in lights { setPower(light, isOn: isOn) }
    }

    public func scene(_ preset: ScenePreset) {
        for light in lights {
            let change: (inout SmartLight) -> Void = {
                $0.isOn = true; $0.temperature = Double(preset.kelvin); $0.brightness = Double(preset.brightness)
            }
            update(light.id, change: change)
            send(
                light,
                parameters: [.bool("state", true), .integer("temp", preset.kelvin), .integer("dimming", preset.brightness)],
                data: sceneData(light, kelvin: preset.kelvin, brightness: preset.brightness),
                applies: change
            )
        }
    }

    /// Applies a custom preset to every light, leaving out what a light can't do.
    public func apply(_ preset: CustomPreset) {
        for light in lights {
            var parameters: [WizParameter] = [.bool("state", true)]
            var data: [String: Any] = [:]
            switch preset.light {
            case .white(let kelvin) where light.supportsColorTemperature:
                parameters.append(.integer("temp", kelvin))
                data["color_temp_kelvin"] = kelvin
            case .color(let red, let green, let blue) where light.supportsColor:
                parameters += [.integer("r", red), .integer("g", green), .integer("b", blue)]
                data["rgb_color"] = [red, green, blue]
            default: break
            }
            if light.supportsBrightness {
                parameters.append(.integer("dimming", preset.brightness))
                data["brightness_pct"] = preset.brightness
            }
            let change: (inout SmartLight) -> Void = {
                $0.isOn = true
                if $0.supportsBrightness { $0.brightness = Double(preset.brightness) }
                switch preset.light {
                case .white(let kelvin) where $0.supportsColorTemperature:
                    $0.temperature = Double(kelvin)
                case .color(let red, let green, let blue) where $0.supportsColor:
                    $0.red = red; $0.green = green; $0.blue = blue
                default: break
                }
            }
            update(light.id, change: change)
            send(light, parameters: parameters, data: data, applies: change)
        }
    }

    /// A new, unnamed preset that starts from a light that is currently on.
    public func newPresetDraft() -> CustomPreset {
        let light = lights.first(where: \.isOn) ?? lights.first
        return CustomPreset(
            name: "",
            light: .white(kelvin: Int((light?.temperature ?? 3000).rounded())),
            brightness: Int((light?.brightness ?? 70).rounded())
        ).normalized
    }

    /// Adds the preset, or replaces the one with the same id. Returns false
    /// without saving when the name is empty.
    @discardableResult
    public func savePreset(_ preset: CustomPreset) -> Bool {
        guard preset.hasValidName else { return false }
        let preset = preset.normalized
        if let index = customPresets.firstIndex(where: { $0.id == preset.id }) {
            customPresets[index] = preset
        } else {
            customPresets.append(preset)
        }
        persistCustomPresets()
        return true
    }

    public func deletePreset(_ id: UUID) {
        customPresets.removeAll { $0.id == id }
        persistCustomPresets()
    }

    private func persistCustomPresets() {
        defaults.set(try? JSONEncoder().encode(customPresets), forKey: customPresetsKey)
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

    /// Sends a command; `applies` describes exactly the fields it sets on the bulb,
    /// which become the confirmed state once the bulb accepts it.
    private func send(
        _ light: SmartLight,
        parameters: [WizParameter],
        service: String = "turn_on",
        data: [String: Any] = [:],
        applies: @escaping (inout SmartLight) -> Void
    ) {
        let id = light.id
        let generation = (commandGeneration[id] ?? 0) + 1
        commandGeneration[id] = generation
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
                self?.commandSucceeded(id: id, generation: generation, applies: applies)
            } catch {
                self?.commandFailed(id: id, generation: generation, error: error)
            }
        }
    }

    private func commandSucceeded(id: String, generation: Int, applies: (inout SmartLight) -> Void) {
        // The bulb accepted these fields even if a newer command is still pending.
        if confirmedLights[id] != nil { applies(&confirmedLights[id]!) }
        guard commandGeneration[id] == generation else { return }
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

    /// Shows the user's custom name, or the discovered name (translated if generic).
    private func applyDisplayNames() {
        for index in lights.indices {
            let id = lights[index].id
            let discovered = discoveredNames[id] ?? lights[index].name
            let name = savedNames[id] ?? (Self.defaultNameKeys.contains(discovered) ? L(discovered, language) : discovered)
            lights[index].name = name
            confirmedLights[id]?.name = name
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
    switch error {
    case let error as HomeAssistantError: error.message(language: language)
    case let error as WizConnectionError: error.message(language: language)
    default: error.localizedDescription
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
