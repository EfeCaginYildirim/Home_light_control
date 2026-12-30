import XCTest
@testable import WiZKontrolCore

/// A WiZ bulb that is discovered but doesn't answer getPilot has no known state.
@MainActor
final class UnknownStateTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!
    /// Bulbs that answer discovery, and the getPilot result of those that reply.
    private var discovered: Shared<[String]>!
    private var pilots: Shared<[String: [String: Int]]>!
    private var pilotCalls: Recorder<[WizParameter]>!
    private var pilotError: Shared<WizConnectionError?>!

    override func setUp() async throws {
        suiteName = "UnknownStateTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        defaults.set("tr", forKey: "appLanguage")
        discovered = Shared(["aa"])
        pilots = Shared([:])
        pilotCalls = Recorder()
        pilotError = Shared(nil)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    /// Runs the real discovery parsing and state refresh on fake replies.
    private func makeStore() -> LightStore {
        let (discovered, pilots) = (discovered!, pilots!)
        let (pilotCalls, pilotError) = (pilotCalls!, pilotError!)
        return LightStore(
            dependencies: LightStoreDependencies(
                discoverWiz: {
                    let found = discovered.value.compactMap {
                        WizProtocol.parseDiscoveryReply(json(["result": ["mac": $0]]), ip: $0)
                    }
                    return WizClient.refreshStates(of: found) { ip in
                        guard var pilot = pilots.value[ip] as [String: Any]? else { throw WizConnectionError.timeout }
                        pilot["state"] = pilot["state"] as? Int == 1
                        return try WizProtocol.parsePilot(json(["result": pilot]), ip: ip)
                    }
                },
                setPilot: { _, parameters, _ in
                    pilotCalls.append(parameters)
                    if let error = pilotError.value { throw error }
                },
                discoverHomeAssistant: { _, _ in [] },
                callHomeAssistant: { _, _, _, _, _ in },
                secrets: InMemorySecretStore()
            ),
            defaults: defaults,
            autoScan: false
        )
    }

    private func scan(_ store: LightStore) async {
        store.scan()
        await waitUntil { !store.isScanning }
    }

    private static let onPilot = ["state": 1, "dimming": 40, "r": 1, "g": 2, "b": 3, "temp": 4200]

    // MARK: last known state

    func testSilentBulbKeepsItsLastKnownState() async {
        pilots.value = ["aa": Self.onPilot]
        let store = makeStore()
        await scan(store)

        pilots.value = [:]
        await scan(store)

        XCTAssertTrue(store.lights[0].isOn)
        XCTAssertEqual(store.lights[0].brightness, 40)
        XCTAssertEqual([store.lights[0].red, store.lights[0].green, store.lights[0].blue], [1, 2, 3])
        XCTAssertEqual(store.lights[0].temperature, 4200)
    }

    func testSilentBulbKeepsItsStateAfterMissingAScan() async {
        pilots.value = ["aa": Self.onPilot]
        let store = makeStore()
        await scan(store)
        discovered.value = []
        await scan(store)
        XCTAssertTrue(store.lights.isEmpty)

        discovered.value = ["aa"]
        pilots.value = [:]
        await scan(store)

        XCTAssertTrue(store.lights[0].isOn)
        XCTAssertEqual(store.lights[0].brightness, 40)
    }

    // MARK: unknown state

    func testSilentBulbWithoutHistoryIsUnknown() async {
        let store = makeStore()
        await scan(store)

        XCTAssertEqual(store.lights[0].knownState, [])
        XCTAssertFalse(store.lights[0].isOn)
    }

    func testBulbThatAnswersIsKnown() async {
        pilots.value = ["aa": Self.onPilot]
        let store = makeStore()
        await scan(store)
        XCTAssertEqual(store.lights[0].knownState, .all)
    }

    func testSuccessfulCommandMakesOnlyItsFieldsKnown() async {
        let store = makeStore()
        await scan(store)

        store.setBrightness(store.lights[0], value: 30, commit: true)
        // The scan's message is cleared when the command succeeds.
        await waitUntil { store.statusMessage == nil }

        XCTAssertEqual(store.lights[0].knownState, [.power, .brightness])
        XCTAssertTrue(store.lights[0].isOn)

        // Still silent: the next scan keeps what the command set.
        await scan(store)
        XCTAssertEqual(store.lights[0].knownState, [.power, .brightness])
        XCTAssertEqual(store.lights[0].brightness, 30)
    }

    func testFailedCommandLeavesStateUnknown() async {
        pilotError.value = .timeout
        let store = makeStore()
        await scan(store)

        store.setPower(store.lights[0], isOn: true)
        await waitUntil { store.statusIsError }

        XCTAssertEqual(store.lights[0].knownState, [])
        XCTAssertFalse(store.lights[0].isOn)
    }

    // MARK: readers of the state

    func testSetAllPowerAlsoReachesUnknownBulbs() async {
        let store = makeStore()
        await scan(store)

        store.setAllPower(false)
        await waitUntil { self.pilotCalls.values.count == 1 }

        XCTAssertEqual(pilotCalls.values, [[.bool("state", false)]])
        XCTAssertEqual(store.lights[0].knownState, .power)
    }

    func testNewPresetDraftSkipsBulbsWithUnknownState() async {
        discovered.value = ["aa", "bb"]
        pilots.value = ["bb": ["state": 0, "dimming": 25, "temp": 5000]]
        let store = makeStore()
        await scan(store)

        let draft = store.newPresetDraft()

        XCTAssertEqual(draft.brightness, 25)
        XCTAssertEqual(draft.light, .white(kelvin: 5000))
    }

    /// "On" was sent to a silent bulb, so only its power is known.
    func testNewPresetDraftSkipsUnknownValuesOfALightThatIsOn() async {
        discovered.value = ["aa", "bb"]
        pilots.value = ["bb": ["state": 0, "dimming": 25, "temp": 5000]]
        let store = makeStore()
        await scan(store)
        store.setPower(store.lights[0], isOn: true)

        let draft = store.newPresetDraft()

        XCTAssertEqual(draft.brightness, 25)
        XCTAssertEqual(draft.light, .white(kelvin: 5000))
    }

    // MARK: partial replies

    /// The reply only has the values of the bulb's current mode.
    func testValuesMissingFromAReplyKeepTheirLastKnownState() async {
        pilots.value = ["aa": ["state": 1, "dimming": 40, "temp": 4200]]
        let store = makeStore()
        await scan(store)
        XCTAssertEqual(store.lights[0].knownState, [.power, .brightness, .temperature])

        pilots.value = ["aa": ["state": 1, "dimming": 60, "r": 1, "g": 2, "b": 3]]
        await scan(store)

        XCTAssertEqual(store.lights[0].knownState, .all)
        XCTAssertEqual(store.lights[0].temperature, 4200)
        XCTAssertEqual(store.lights[0].brightness, 60)
        XCTAssertEqual(store.lights[0].red, 1)
    }

    func testUnknownStateTextIsLocalized() {
        let unknown = WizProtocol.parseDiscoveryReply(json(["result": ["mac": "aa"]]), ip: "10.0.0.2")!
        XCTAssertEqual(unknown.unknownPowerText(.turkish), "Durum bilinmiyor")
        XCTAssertEqual(unknown.unknownPowerText(.english), "State unknown")
        XCTAssertEqual(unknown.unknownPowerText(.french), "État inconnu")
        XCTAssertEqual(unknown.brightnessText, "—")
        XCTAssertEqual(unknown.temperatureText, "—")
        // VoiceOver would skip or misread the dash.
        XCTAssertEqual(unknown.spokenBrightness(.english), "unknown")
        XCTAssertEqual(unknown.spokenTemperature(.french), "inconnue")

        let known = makeLight(id: "aa")
        XCTAssertNil(known.unknownPowerText(.english))
        XCTAssertEqual(known.brightnessText, "70%")
        XCTAssertEqual(known.spokenBrightness(.english), "70%")
        XCTAssertEqual(known.temperatureText, "3000K")
        XCTAssertEqual(known.spokenTemperature(.english), "3000 K")
    }
}
