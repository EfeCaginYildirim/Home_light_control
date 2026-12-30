import XCTest
@testable import WiZKontrolCore

private struct PilotCall: Equatable {
    let ip: String
    let parameters: [WizParameter]
    let signingKey: String?
}

private func currentQueueLabel() -> String {
    String(cString: __dispatch_queue_get_label(nil))
}

private struct ServiceCall {
    let server: String
    let token: String
    let entityID: String
    let service: String
    let data: [String: Any]
}

@MainActor
final class LightStoreTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!
    private var secrets: InMemorySecretStore!
    private var pilotCalls: Recorder<PilotCall>!
    private var serviceCalls: Recorder<ServiceCall>!
    private var wizLights: [SmartLight] = []
    private var homeAssistantResult: Result<[SmartLight], Error> = .success([])
    private var wizError: Error = WizConnectionError.noDevices
    private var homeAssistantServers: Recorder<String>!
    /// Decides how each fake setPilot call behaves; nil means success.
    private var pilotHandler: (@Sendable (PilotCall) throws -> Void)?

    override func setUp() async throws {
        suiteName = "LightStoreTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        defaults.set("tr", forKey: "appLanguage")
        secrets = InMemorySecretStore()
        pilotCalls = Recorder()
        serviceCalls = Recorder()
        wizLights = []
        homeAssistantResult = .success([])
        wizError = WizConnectionError.noDevices
        homeAssistantServers = Recorder()
        pilotHandler = nil
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func makeStore() -> LightStore {
        let wiz = wizLights
        let homeAssistant = homeAssistantResult
        let wizError = wizError
        let homeAssistantServers = homeAssistantServers!
        let pilotHandler = pilotHandler
        let pilotCalls = pilotCalls!
        let serviceCalls = serviceCalls!
        let dependencies = LightStoreDependencies(
            discoverWiz: {
                if wiz.isEmpty { throw wizError }
                return wiz
            },
            setPilot: { ip, parameters, key in
                let call = PilotCall(ip: ip, parameters: parameters, signingKey: key)
                pilotCalls.append(call)
                try pilotHandler?(call)
            },
            discoverHomeAssistant: { server, _ in
                homeAssistantServers.append(server)
                return try homeAssistant.get()
            },
            callHomeAssistant: { server, token, entityID, service, data in
                serviceCalls.append(ServiceCall(server: server, token: token, entityID: entityID, service: service, data: data))
            },
            secrets: secrets
        )
        return LightStore(dependencies: dependencies, defaults: defaults, autoScan: false)
    }

    private func scannedStore() async -> LightStore {
        let store = makeStore()
        store.scan()
        await waitUntil { !store.isScanning }
        return store
    }

    private func configureHomeAssistant(server: String = "http://ha.local:8123", token: String = "tok") throws {
        defaults.set(server, forKey: "homeAssistantURL")
        try secrets.save(token, service: KeychainStore.homeAssistantService, account: KeychainStore.homeAssistantAccount)
    }

    // MARK: init

    func testInitLoadsDraftsFromSettingsAndSecrets() throws {
        try configureHomeAssistant()
        try secrets.save("00112233445566778899aabbccddeeff", service: KeychainStore.wizService, account: KeychainStore.wizAccount)
        let store = makeStore()
        XCTAssertEqual(store.homeAssistantURLDraft, "http://ha.local:8123")
        XCTAssertEqual(store.homeAssistantTokenDraft, "tok")
        XCTAssertEqual(store.signingKeyDraft, "00112233445566778899aabbccddeeff")
        XCTAssertEqual(store.language, .turkish)
        XCTAssertFalse(store.isScanning)
    }

    func testLanguageChangeIsPersisted() {
        let store = makeStore()
        store.language = .french
        XCTAssertEqual(defaults.string(forKey: "appLanguage"), "fr")
    }

    // MARK: scan

    func testScanMergesProvidersAndAppliesSavedNames() async throws {
        wizLights = [makeLight(id: "aa", name: "WiZ ampul")]
        homeAssistantResult = .success([makeLight(id: "ha:light.desk", provider: .homeAssistant, name: "Desk")])
        defaults.set(["aa": "Salon"], forKey: "lightNames")
        try configureHomeAssistant()

        let store = await scannedStore()

        XCTAssertEqual(store.lights.map(\.id), ["aa", "ha:light.desk"])
        XCTAssertEqual(store.lights.map(\.name), ["Salon", "Desk"])
        XCTAssertEqual(store.statusMessage, LF("%d ampul bağlandı", .turkish, 2))
        XCTAssertFalse(store.statusIsError)
    }

    func testScanSkipsHomeAssistantWhenNotConfigured() async {
        homeAssistantResult = .failure(HomeAssistantError.unauthorized)
        let store = await scannedStore()
        XCTAssertTrue(store.lights.isEmpty)
        XCTAssertEqual(store.statusMessage, L("Ampul bulunamadı.", .turkish))
        XCTAssertFalse(store.statusIsError)
    }

    func testHomeAssistantFailureKeepsWiZLightsAndShowsError() async throws {
        wizLights = [makeLight(id: "aa")]
        homeAssistantResult = .failure(HomeAssistantError.unauthorized)
        try configureHomeAssistant()

        let store = await scannedStore()

        XCTAssertEqual(store.lights.map(\.id), ["aa"])
        XCTAssertTrue(store.statusIsError)
        XCTAssertEqual(store.statusMessage, HomeAssistantError.unauthorized.message(language: .turkish))
    }

    // MARK: commands

    func testSetPowerOnWiZLightUpdatesStateAndSendsSignedPilot() async throws {
        let key = "00112233445566778899aabbccddeeff"
        try secrets.save(key, service: KeychainStore.wizService, account: KeychainStore.wizAccount)
        wizLights = [makeLight(id: "aa", ip: "10.0.0.9", isOn: true)]
        let store = await scannedStore()

        store.setPower(store.lights[0], isOn: false)

        XCTAssertFalse(store.lights[0].isOn)
        await waitUntil { self.pilotCalls.values.count == 1 }
        XCTAssertEqual(pilotCalls.values, [PilotCall(ip: "10.0.0.9", parameters: [.bool("state", false)], signingKey: key)])
    }

    func testSetPowerOnHomeAssistantLightCallsTurnOff() async throws {
        try configureHomeAssistant()
        homeAssistantResult = .success([makeLight(id: "ha:light.desk", provider: .homeAssistant, isOn: true)])
        let store = await scannedStore()

        store.setPower(store.lights[0], isOn: false)

        await waitUntil { self.serviceCalls.values.count == 1 }
        let call = try XCTUnwrap(serviceCalls.values.first)
        XCTAssertEqual(call.server, "http://ha.local:8123")
        XCTAssertEqual(call.token, "tok")
        XCTAssertEqual(call.entityID, "light.desk")
        XCTAssertEqual(call.service, "turn_off")
    }

    func testBrightnessIsOnlySentOnCommit() async {
        wizLights = [makeLight(id: "aa")]
        let store = await scannedStore()

        store.setBrightness(store.lights[0], value: 33.4, commit: false)
        XCTAssertEqual(store.lights[0].brightness, 33.4)
        store.setBrightness(store.lights[0], value: 33.4, commit: true)

        await waitUntil { self.pilotCalls.values.count == 1 }
        XCTAssertEqual(pilotCalls.values.first?.parameters, [.bool("state", true), .integer("dimming", 33)])
    }

    func testFocusSceneUpdatesAllLightsAndRespectsCapabilities() async throws {
        try configureHomeAssistant()
        wizLights = [makeLight(id: "aa")]
        homeAssistantResult = .success([
            makeLight(id: "ha:light.desk", provider: .homeAssistant, supportsColorTemperature: false)
        ])
        let store = await scannedStore()

        store.scene(.focus)

        XCTAssertTrue(store.lights.allSatisfy { $0.isOn && $0.brightness == 100 })
        XCTAssertEqual(store.lights.map(\.temperature), [5000, 3000], "a temperature that isn't sent must not be recorded")
        await waitUntil { self.pilotCalls.values.count == 1 && self.serviceCalls.values.count == 1 }
        XCTAssertEqual(pilotCalls.values.first?.parameters, [.bool("state", true), .integer("temp", 5000), .integer("dimming", 100)])
        let data = try XCTUnwrap(serviceCalls.values.first?.data)
        XCTAssertEqual(data["brightness_pct"] as? Int, 100)
        XCTAssertNil(data["color_temp_kelvin"])
    }

    func testFailedCommandShowsLocalizedError() async {
        pilotHandler = { _ in throw WizConnectionError.timeout }
        wizLights = [makeLight(id: "aa")]
        let store = await scannedStore()

        store.setPower(store.lights[0], isOn: true)

        await waitUntil { store.statusIsError }
        XCTAssertEqual(store.statusMessage, L("Ampul yanıt vermedi. Wi-Fi bağlantısını kontrol edip yeniden dene.", .turkish))
    }

    /// Blocking UDP calls must not run on Swift's cooperative thread pool,
    /// otherwise a few silent bulbs starve every other async task in the app.
    func testBlockingWiZCallsRunOnDedicatedQueue() async {
        let queues = Recorder<String>()
        let store = LightStore(
            dependencies: LightStoreDependencies(
                discoverWiz: {
                    queues.append(currentQueueLabel())
                    return [makeLight(id: "aa")]
                },
                setPilot: { _, _, _ in queues.append(currentQueueLabel()) },
                discoverHomeAssistant: { _, _ in [] },
                callHomeAssistant: { _, _, _, _, _ in },
                secrets: secrets
            ),
            defaults: defaults,
            autoScan: false
        )

        store.scan()
        await waitUntil { !store.isScanning }
        store.setPower(store.lights[0], isOn: true)
        await waitUntil { queues.values.count == 2 }

        XCTAssertEqual(queues.values, [BlockingIO.queueLabel, BlockingIO.queueLabel])
    }

    // MARK: consistency

    func testScanUsesSavedHomeAssistantURLNotUnsavedDraft() async throws {
        try configureHomeAssistant(server: "http://saved.local:8123")
        let store = makeStore()
        store.homeAssistantURLDraft = "http://typing-in-progress"

        store.scan()
        await waitUntil { !store.isScanning }

        XCTAssertEqual(homeAssistantServers.values, ["http://saved.local:8123"])
    }

    func testWiZSocketErrorIsReportedWhileOtherLightsStay() async throws {
        try configureHomeAssistant()
        wizError = WizConnectionError.socket("Network is down")
        homeAssistantResult = .success([makeLight(id: "ha:light.desk", provider: .homeAssistant)])

        let store = await scannedStore()

        XCTAssertEqual(store.lights.map(\.id), ["ha:light.desk"])
        XCTAssertTrue(store.statusIsError)
        XCTAssertEqual(store.statusMessage, LF("Ağ bağlantısı kurulamadı: %@", .turkish, "Network is down"))
    }

    func testNoWiZDevicesIsNotAnError() async {
        let store = await scannedStore()
        XCTAssertFalse(store.statusIsError)
    }

    func testFailedCommandRollsBackOptimisticState() async {
        pilotHandler = { _ in throw WizConnectionError.timeout }
        wizLights = [makeLight(id: "aa", isOn: false)]
        let store = await scannedStore()

        store.setPower(store.lights[0], isOn: true)
        XCTAssertTrue(store.lights[0].isOn)

        await waitUntil { store.statusIsError }
        XCTAssertFalse(store.lights[0].isOn, "failed command should restore the previous state")
    }

    func testFailedOlderCommandDoesNotRollBackNewerOne() async {
        let slowFailure = Recorder<Int>()
        pilotHandler = { call in
            if call.parameters.contains(.integer("dimming", 20)) {
                Thread.sleep(forTimeInterval: 0.3)
                slowFailure.append(1)
                throw WizConnectionError.timeout
            }
        }
        wizLights = [makeLight(id: "aa")]
        let store = await scannedStore()

        store.setBrightness(store.lights[0], value: 20, commit: true)
        store.setBrightness(store.lights[0], value: 80, commit: true)

        await waitUntil { slowFailure.values.count == 1 }
        try? await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(store.lights[0].brightness, 80)
    }

    /// Command 1 (power off) succeeds after command 2 (brightness) was sent;
    /// command 2 then fails. The rollback must keep the confirmed power-off.
    func testLateSuccessOfOlderCommandIsKeptWhenNewerCommandFails() async {
        let release = DispatchSemaphore(value: 0)
        pilotHandler = { call in
            if call.parameters == [.bool("state", false)] {
                release.wait()
            } else {
                throw WizConnectionError.timeout
            }
        }
        wizLights = [makeLight(id: "aa", isOn: true)]
        let store = await scannedStore()

        store.setPower(store.lights[0], isOn: false)
        await waitUntil { self.pilotCalls.values.count == 1 }
        store.setBrightness(store.lights[0], value: 20, commit: true)
        await waitUntil { store.statusIsError }
        release.signal()
        try? await Task.sleep(nanoseconds: 100_000_000)

        store.setTemperature(store.lights[0], value: 4000, commit: true)
        await waitUntil { self.pilotCalls.values.count == 3 }
        try? await Task.sleep(nanoseconds: 50_000_000)

        XCTAssertFalse(store.lights[0].isOn, "power-off succeeded on the bulb; rollback must not turn it back on")
        XCTAssertEqual(store.lights[0].brightness, 70)
    }

    /// An uncommitted slider value must not become 'confirmed' when another
    /// command for the same light succeeds.
    func testUncommittedSliderValueIsNotConfirmedByOtherCommand() async {
        let failNext = Recorder<Bool>()
        pilotHandler = { _ in if failNext.values.count == 1 { throw WizConnectionError.timeout } }
        wizLights = [makeLight(id: "aa")]
        let store = await scannedStore()

        store.setBrightness(store.lights[0], value: 10, commit: false) // drag, not sent
        store.setPower(store.lights[0], isOn: true)                    // succeeds
        await waitUntil { self.pilotCalls.values.count == 1 }
        try? await Task.sleep(nanoseconds: 50_000_000)

        failNext.append(true)
        store.setTemperature(store.lights[0], value: 5000, commit: true) // fails -> rollback
        await waitUntil { store.statusIsError }

        XCTAssertTrue(store.lights[0].isOn)
        XCTAssertEqual(store.lights[0].brightness, 70, "brightness 10 was never sent to the bulb")
        XCTAssertEqual(store.lights[0].temperature, 3000)
    }

    func testScanRequestedDuringScanRunsAgainAfterward() async throws {
        let store = makeStore()
        store.scan()
        try configureHomeAssistant()
        store.homeAssistantURLDraft = "http://ha.local:8123"
        store.homeAssistantTokenDraft = "tok"
        homeAssistantResult = .success([makeLight(id: "ha:light.desk", provider: .homeAssistant)])

        store.connectHomeAssistant() // while the first scan is still running

        await waitUntil { self.homeAssistantServers.values.count == 1 && !store.isScanning }
        XCTAssertEqual(homeAssistantServers.values, ["http://ha.local:8123"])
    }

    func testRefreshIfIdleScansWhenNoScanIsRunning() async throws {
        try configureHomeAssistant()
        homeAssistantResult = .success([makeLight(id: "ha:light.desk", provider: .homeAssistant)])
        let store = makeStore()

        store.refreshIfIdle()

        XCTAssertTrue(store.isScanning)
        await waitUntil { !store.isScanning }
        XCTAssertEqual(homeAssistantServers.values.count, 1)
        XCTAssertEqual(store.lights.map(\.id), ["ha:light.desk"])
    }

    func testRefreshIfIdleDoesNotQueueASecondScanWhileOneIsRunning() async throws {
        try configureHomeAssistant()
        let store = makeStore()
        store.scan() // e.g. the launch scan

        store.refreshIfIdle() // popover opened while it is still running

        await waitUntil { !store.isScanning }
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertFalse(store.isScanning)
        XCTAssertEqual(homeAssistantServers.values.count, 1, "opening the menu mid-scan must not trigger another scan")
    }

    func testSuccessForOneLightKeepsAnotherLightsError() async {
        pilotHandler = { call in
            if call.ip == "10.0.0.1" { throw WizConnectionError.timeout }
        }
        wizLights = [makeLight(id: "a", ip: "10.0.0.1"), makeLight(id: "b", ip: "10.0.0.2")]
        let store = await scannedStore()

        store.setPower(store.lights[0], isOn: true)
        await waitUntil { store.statusIsError }
        store.setPower(store.lights[1], isOn: true)
        await waitUntil { self.pilotCalls.values.count == 2 }
        try? await Task.sleep(nanoseconds: 50_000_000)

        XCTAssertTrue(store.statusIsError)
        XCTAssertNotNil(store.statusMessage)
    }

    func testSecretsAreCachedInsteadOfReadPerCommand() async {
        wizLights = [makeLight(id: "a", ip: "10.0.0.1"), makeLight(id: "b", ip: "10.0.0.2")]
        let store = await scannedStore()
        let readsBefore = secrets.readCount

        store.setAllPower(true)
        store.setAllPower(false)
        await waitUntil { self.pilotCalls.values.count == 4 }

        XCTAssertEqual(secrets.readCount, readsBefore)
    }

    func testSavedSigningKeyIsUsedByLaterCommands() async {
        wizLights = [makeLight(id: "a")]
        let store = await scannedStore()
        store.signingKeyDraft = "00112233445566778899aabbccddeeff"
        store.saveSigningKey()

        store.setPower(store.lights[0], isOn: true)

        await waitUntil { self.pilotCalls.values.count == 1 }
        XCTAssertEqual(pilotCalls.values.first?.signingKey, "00112233445566778899aabbccddeeff")
    }

    func testImportReportsInvalidKeyFormatDistinctlyFromMissingKey() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
        try json(["udp_signing_key": "abc"]).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let store = makeStore()
        store.importSigningKey(from: url)

        XCTAssertEqual(store.statusMessage, L("WiZ bağlantı anahtarı geçersiz. Anahtar 32 karakterlik onaltılık bir değer olmalı.", .turkish))
    }

    func testFailedDisconnectIsReported() async throws {
        try configureHomeAssistant()
        let store = makeStore()
        secrets.failSaves = true

        store.disconnectHomeAssistant()

        XCTAssertTrue(store.statusIsError)
        await waitUntil { !store.isScanning }
    }

    func testWiZRejectionsAreLocalizedFromTypedErrors() async {
        let cases: [(WizConnectionError, String)] = [
            (.signedCommandsRequired, "Your WiZ home requires signed commands. Import the WiZ export JSON in Connection Settings."),
            (.keyRejected, "The WiZ key was rejected. Export a fresh JSON file from the WiZ app and import it again."),
            (.device("busy"), "busy"),
            (.device(nil), L("Ampul komutu kabul etmedi.", .english)),
        ]
        for (error, expected) in cases {
            pilotHandler = { _ in throw error }
            wizLights = [makeLight(id: "aa")]
            let store = await scannedStore()
            store.language = .english

            store.setPower(store.lights[0], isOn: true)

            await waitUntil { store.statusIsError }
            XCTAssertEqual(store.statusMessage, expected)
        }
    }

    func testScenePresetsDefineTemperatureAndBrightness() {
        XCTAssertEqual(ScenePreset.allCases, [.relax, .focus, .night])
        XCTAssertEqual(ScenePreset.relax.kelvin, 2700)
        XCTAssertEqual(ScenePreset.relax.brightness, 55)
        XCTAssertEqual(ScenePreset.focus.kelvin, 5000)
        XCTAssertEqual(ScenePreset.focus.brightness, 100)
        XCTAssertEqual(ScenePreset.night.kelvin, 2400)
        XCTAssertEqual(ScenePreset.night.brightness, 12)
        XCTAssertEqual(ScenePreset.focus.title(.english), "Focus")
    }

    func testNightSceneIsSentForNightPreset() async {
        wizLights = [makeLight(id: "aa")]
        let store = await scannedStore()

        store.scene(.night)

        await waitUntil { self.pilotCalls.values.count == 1 }
        XCTAssertEqual(pilotCalls.values.first?.parameters, [.bool("state", true), .integer("temp", 2400), .integer("dimming", 12)])
    }

    func testSceneLeavesOutTemperatureForDimmableOnlyWiZBulb() async {
        wizLights = [makeLight(id: "aa", supportsColorTemperature: false)]
        let store = await scannedStore()

        store.scene(.relax)

        await waitUntil { self.pilotCalls.values.count == 1 }
        XCTAssertEqual(pilotCalls.values.first?.parameters, [.bool("state", true), .integer("dimming", 55)])
        XCTAssertEqual(store.lights[0].temperature, 3000)
        XCTAssertEqual(store.lights[0].brightness, 55)
    }

    // MARK: brightness range

    func testBrightnessIsLimitedToWhatTheProviderAccepts() async throws {
        try configureHomeAssistant()
        wizLights = [makeLight(id: "aa")]
        homeAssistantResult = .success([makeLight(id: "ha:light.desk", provider: .homeAssistant)])
        let store = await scannedStore()

        for light in store.lights { store.setBrightness(light, value: 1, commit: true) }

        XCTAssertEqual(store.lights.map(\.brightness), [10, 1])
        await waitUntil { self.pilotCalls.values.count == 1 && self.serviceCalls.values.count == 1 }
        XCTAssertEqual(pilotCalls.values.first?.parameters, [.bool("state", true), .integer("dimming", 10)])
        XCTAssertEqual(serviceCalls.values.first?.data["brightness_pct"] as? Int, 1)
    }

    /// Presets read back from UserDefaults are not normalized again.
    func testPresetBrightnessIsLimitedToWhatTheProviderAccepts() async {
        wizLights = [makeLight(id: "aa")]
        let store = await scannedStore()

        store.apply(CustomPreset(name: "Film", light: .white(kelvin: 2500), brightness: 3))

        XCTAssertEqual(store.lights[0].brightness, 10)
        await waitUntil { self.pilotCalls.values.count == 1 }
        XCTAssertEqual(pilotCalls.values.first?.parameters, [.bool("state", true), .integer("temp", 2500), .integer("dimming", 10)])
    }

    // MARK: custom presets

    func testCustomPresetsPersistUpdateAndDelete() async throws {
        let store = await scannedStore()
        var preset = CustomPreset(name: "  Film  ", light: .white(kelvin: 9000), brightness: 3)

        XCTAssertFalse(store.savePreset(CustomPreset(name: "  ", light: .white(kelvin: 3000), brightness: 50)))
        XCTAssertTrue(store.savePreset(preset))
        XCTAssertEqual(store.customPresets, [CustomPreset(id: preset.id, name: "Film", light: .white(kelvin: 6500), brightness: 10)])

        preset.name = "Parti"
        preset.light = .color(red: 255, green: 0, blue: 128)
        preset.brightness = 80
        store.savePreset(preset)
        let reopened = await scannedStore()
        XCTAssertEqual(reopened.customPresets, [preset])

        reopened.deletePreset(preset.id)
        let afterDelete = await scannedStore()
        XCTAssertEqual(afterDelete.customPresets, [])
    }

    func testColorPresetRespectsCapabilities() async throws {
        try configureHomeAssistant()
        var whiteOnly = makeLight(id: "ha:light.desk", provider: .homeAssistant)
        whiteOnly.supportsColor = false
        wizLights = [makeLight(id: "aa")]
        homeAssistantResult = .success([whiteOnly])
        let store = await scannedStore()

        store.apply(CustomPreset(name: "Parti", light: .color(red: 255, green: 0, blue: 128), brightness: 80))

        await waitUntil { self.pilotCalls.values.count == 1 && self.serviceCalls.values.count == 1 }
        XCTAssertEqual(pilotCalls.values.first?.parameters, [
            .bool("state", true), .integer("r", 255), .integer("g", 0), .integer("b", 128), .integer("dimming", 80)
        ])
        let data = try XCTUnwrap(serviceCalls.values.first?.data)
        XCTAssertNil(data["rgb_color"])
        XCTAssertEqual(data["brightness_pct"] as? Int, 80)
    }

    func testWhitePresetSendsTemperatureAndUpdatesLights() async {
        wizLights = [makeLight(id: "aa")]
        let store = await scannedStore()

        store.apply(CustomPreset(name: "Film", light: .white(kelvin: 2500), brightness: 30))

        XCTAssertTrue(store.lights[0].isOn)
        XCTAssertEqual(store.lights[0].temperature, 2500)
        XCTAssertEqual(store.lights[0].brightness, 30)
        await waitUntil { self.pilotCalls.values.count == 1 }
        XCTAssertEqual(pilotCalls.values.first?.parameters, [.bool("state", true), .integer("temp", 2500), .integer("dimming", 30)])
    }

    // MARK: settings

    func testRenameTrimsAndPersistsName() async {
        wizLights = [makeLight(id: "aa")]
        let store = await scannedStore()

        store.rename("aa", to: "  Mutfak  ")
        store.rename("aa", to: "   ")

        XCTAssertEqual(store.lights[0].name, "Mutfak")
        XCTAssertEqual(defaults.dictionary(forKey: "lightNames") as? [String: String], ["aa": "Mutfak"])
    }

    func testEmptyNameIsRejectedWithMessage() async {
        wizLights = [makeLight(id: "aa", name: "Salon")]
        let store = await scannedStore()

        store.rename("aa", to: "   ")

        XCTAssertEqual(store.lights[0].name, "Salon")
        XCTAssertTrue(store.statusIsError)
        XCTAssertEqual(store.statusMessage, L("Ampul adı boş olamaz.", .turkish))
    }

    func testDefaultWiZNamesFollowTheAppLanguage() async {
        wizLights = [makeLight(id: "a", name: "WiZ ampul"), makeLight(id: "b", name: "WiZ şerit"), makeLight(id: "c", name: "WiZ ampul")]
        defaults.set(["c": "Mutfak"], forKey: "lightNames")
        defaults.set("en", forKey: "appLanguage")
        let store = await scannedStore()

        XCTAssertEqual(store.lights.map(\.name), ["WiZ bulb", "WiZ strip", "Mutfak"])

        store.language = .french
        XCTAssertEqual(store.lights.map(\.name), ["Ampoule WiZ", "Ruban WiZ", "Mutfak"])
    }

    func testSaveSigningKeyRejectsInvalidKey() {
        let store = makeStore()
        store.signingKeyDraft = "not-a-key"
        store.saveSigningKey()
        XCTAssertTrue(store.statusIsError)
        XCTAssertNil(secrets.read(service: KeychainStore.wizService, account: KeychainStore.wizAccount))
    }

    func testSaveSigningKeyStoresAndClearsKey() {
        let store = makeStore()
        store.signingKeyDraft = " 00112233445566778899AABBCCDDEEFF "
        store.saveSigningKey()
        XCTAssertFalse(store.statusIsError)
        XCTAssertEqual(secrets.read(service: KeychainStore.wizService, account: KeychainStore.wizAccount), "00112233445566778899AABBCCDDEEFF")

        store.signingKeyDraft = ""
        store.saveSigningKey()
        XCTAssertNil(secrets.read(service: KeychainStore.wizService, account: KeychainStore.wizAccount))
    }

    func testImportSigningKeyFindsNestedKey() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
        try json(["home": ["integrations": [["udp_signing_key": "00112233445566778899aabbccddeeff"]]]]).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let store = makeStore()
        store.importSigningKey(from: url)

        XCTAssertEqual(store.signingKeyDraft, "00112233445566778899aabbccddeeff")
        XCTAssertEqual(secrets.read(service: KeychainStore.wizService, account: KeychainStore.wizAccount), "00112233445566778899aabbccddeeff")
    }

    func testImportSigningKeyReportsMissingKey() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
        try json(["home": [:]]).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let store = makeStore()
        store.importSigningKey(from: url)

        XCTAssertTrue(store.statusIsError)
        XCTAssertEqual(store.statusMessage, L("Dosyada udp_signing_key bulunamadı. WiZ uygulamasından yeni bir yerel entegrasyon dışa aktarımı al.", .turkish))
    }

    func testPlainHTTPHomeAssistantURLIsFlaggedAsInsecure() {
        let store = makeStore()
        let cases = [
            "http://ha.local:8123": true,
            " HTTP://192.168.1.2:8123 ": true,
            "https://ha.example": false,
            "": false,
            "not a url": false,
        ]
        for (url, insecure) in cases {
            store.homeAssistantURLDraft = url
            XCTAssertEqual(store.homeAssistantURLIsInsecure, insecure, url)
        }
    }

    func testConnectHomeAssistantRequiresURLAndToken() {
        let store = makeStore()
        store.connectHomeAssistant()
        XCTAssertTrue(store.statusIsError)
        XCTAssertNil(defaults.string(forKey: "homeAssistantURL"))
    }

    func testConnectHomeAssistantPersistsAndScans() async {
        homeAssistantResult = .success([makeLight(id: "ha:light.desk", provider: .homeAssistant)])
        let store = makeStore()
        store.homeAssistantURLDraft = " http://ha.local:8123 "
        store.homeAssistantTokenDraft = " tok "

        store.connectHomeAssistant()

        XCTAssertEqual(defaults.string(forKey: "homeAssistantURL"), "http://ha.local:8123")
        XCTAssertEqual(secrets.read(service: KeychainStore.homeAssistantService, account: KeychainStore.homeAssistantAccount), "tok")
        await waitUntil { !store.isScanning }
        XCTAssertEqual(store.lights.map(\.id), ["ha:light.desk"])
    }

    func testDisconnectHomeAssistantClearsSettings() async throws {
        try configureHomeAssistant()
        let store = makeStore()

        store.disconnectHomeAssistant()

        XCTAssertNil(defaults.string(forKey: "homeAssistantURL"))
        XCTAssertNil(secrets.read(service: KeychainStore.homeAssistantService, account: KeychainStore.homeAssistantAccount))
        XCTAssertEqual(store.homeAssistantURLDraft, "")
        XCTAssertEqual(store.homeAssistantTokenDraft, "")
        await waitUntil { !store.isScanning }
    }
}
