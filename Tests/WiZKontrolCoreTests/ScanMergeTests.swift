import Combine
import XCTest
@testable import WiZKontrolCore

/// What a scan may and may not replace when lights are used while it runs.
@MainActor
final class ScanMergeTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!
    private var wizLights: Shared<[SmartLight]>!
    private var homeAssistantLights: Shared<[SmartLight]>!
    /// When set, WiZ discovery reads its lights only after the gate opens.
    private var discoveryGate: Shared<Gate?>!
    private var homeAssistantReads: Recorder<Int>!
    private var pilotCalls: Recorder<[WizParameter]>!
    private var pilotHandler: Shared<@Sendable ([WizParameter]) throws -> Void>!
    private var commandResults: Recorder<String?>!
    private var subscription: AnyCancellable?

    override func setUp() async throws {
        suiteName = "ScanMergeTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        defaults.set("tr", forKey: "appLanguage")
        wizLights = Shared([])
        homeAssistantLights = Shared([])
        discoveryGate = Shared(nil)
        homeAssistantReads = Recorder()
        pilotCalls = Recorder()
        pilotHandler = Shared({ @Sendable _ in })
        commandResults = Recorder()
    }

    override func tearDown() async throws {
        subscription = nil
        defaults.removePersistentDomain(forName: suiteName)
    }

    // MARK: helpers

    private func scannedStore(homeAssistant: Bool = false) async throws -> LightStore {
        let secrets = InMemorySecretStore()
        if homeAssistant {
            defaults.set("http://ha.local:8123", forKey: "homeAssistantURL")
            try secrets.save("tok", service: KeychainStore.homeAssistantService, account: KeychainStore.homeAssistantAccount)
        }
        let (wizLights, homeAssistantLights) = (wizLights!, homeAssistantLights!)
        let (discoveryGate, homeAssistantReads) = (discoveryGate!, homeAssistantReads!)
        let (pilotCalls, pilotHandler) = (pilotCalls!, pilotHandler!)
        let store = LightStore(
            dependencies: LightStoreDependencies(
                discoverWiz: {
                    discoveryGate.value?.pass()
                    return wizLights.value
                },
                setPilot: { _, parameters, _ in
                    pilotCalls.append(parameters)
                    try pilotHandler.value(parameters)
                },
                discoverHomeAssistant: { _, _ in
                    let lights = homeAssistantLights.value
                    homeAssistantReads.append(1)
                    return lights
                },
                callHomeAssistant: { _, _, _, _, _ in },
                secrets: secrets
            ),
            defaults: defaults,
            autoScan: false
        )
        store.scan()
        await waitUntil { !store.isScanning }
        return store
    }

    /// Starts a scan that stays open until the returned gate is opened.
    private func startScan(_ store: LightStore) -> Gate {
        let gate = Gate()
        discoveryGate.value = gate
        store.scan()
        // Every finished command sets the status message, even to the same value.
        subscription = store.$statusMessage.dropFirst().sink { [commandResults] in commandResults!.append($0) }
        return gate
    }

    private func finishScan(_ store: LightStore, _ gate: Gate) async {
        gate.open()
        await waitUntil { !store.isScanning }
    }

    /// Lets a held reply through. A reply to an older command doesn't touch the
    /// status message, but every reply republishes the lights.
    private func openAndWaitForUpdate(_ gate: Gate, _ store: LightStore) async {
        let updates = Recorder<Int>()
        let subscription = store.$lights.dropFirst().sink { _ in updates.append(1) }
        gate.open()
        await waitUntil { !updates.values.isEmpty }
        subscription.cancel()
    }

    private func light(_ id: String = "aa", isOn: Bool = false, brightness: Double = 70, temperature: Double = 3000) -> SmartLight {
        var light = makeLight(id: id, provider: id.hasPrefix("ha:") ? .homeAssistant : .wiz, isOn: isOn)
        light.brightness = brightness
        light.temperature = temperature
        return light
    }

    private nonisolated static let powerOn: [WizParameter] = [.bool("state", true)]
    private nonisolated static let powerOff: [WizParameter] = [.bool("state", false)]

    // MARK: commands during a scan

    /// Home Assistant answers at once, but the result waits for WiZ discovery.
    func testCommandThatSucceedsDuringScanIsNotOverwritten() async throws {
        homeAssistantLights.value = [light("ha:light.desk", isOn: false)]
        let store = try await scannedStore(homeAssistant: true)
        let gate = startScan(store)
        await waitUntil { self.homeAssistantReads.values.count == 2 }

        store.setPower(store.lights[0], isOn: true)
        await waitUntil { self.commandResults.values.count == 1 }
        await finishScan(store, gate)

        XCTAssertTrue(store.lights[0].isOn, "the scan read the light before it was turned on")
    }

    func testCommandStillPendingWhenScanEndsStaysVisible() async throws {
        wizLights.value = [light(isOn: false)]
        let store = try await scannedStore()
        let reply = Gate()
        pilotHandler.value = { _ in reply.pass() }
        let gate = startScan(store)

        store.setPower(store.lights[0], isOn: true)
        await waitUntil { self.pilotCalls.values.count == 1 }
        await finishScan(store, gate)
        XCTAssertTrue(store.lights[0].isOn)

        let finished = commandResults.values.count
        reply.open()
        await waitUntil { self.commandResults.values.count > finished }
        XCTAssertTrue(store.lights[0].isOn)
    }

    func testCommandThatFailsDuringScanTakesTheScannedState() async throws {
        wizLights.value = [light(isOn: false, brightness: 70)]
        let store = try await scannedStore()
        pilotHandler.value = { _ in throw WizConnectionError.timeout }
        wizLights.value = [light(isOn: false, brightness: 40)]
        let gate = startScan(store)

        store.setPower(store.lights[0], isOn: true)
        await waitUntil { store.statusIsError }
        await finishScan(store, gate)

        XCTAssertFalse(store.lights[0].isOn)
        XCTAssertEqual(store.lights[0].brightness, 40)
    }

    func testCommandThatFailsAfterScanRollsBackToTheScannedState() async throws {
        wizLights.value = [light(isOn: false, brightness: 70)]
        let store = try await scannedStore()
        let reply = Gate()
        pilotHandler.value = { _ in reply.pass(); throw WizConnectionError.timeout }
        wizLights.value = [light(isOn: false, brightness: 40)]
        let gate = startScan(store)

        store.setPower(store.lights[0], isOn: true)
        await finishScan(store, gate)
        XCTAssertTrue(store.lights[0].isOn)
        XCTAssertEqual(store.lights[0].brightness, 40, "the pending command didn't set brightness")

        reply.open()
        await waitUntil { store.statusIsError }
        XCTAssertFalse(store.lights[0].isOn)
        XCTAssertEqual(store.lights[0].brightness, 40)
    }

    /// A rollback after the scan must keep what another command achieved during it.
    func testRollbackAfterScanKeepsCommandThatSucceededDuringIt() async throws {
        wizLights.value = [light(isOn: false)]
        let store = try await scannedStore()
        let gate = startScan(store)
        store.setPower(store.lights[0], isOn: true)
        await waitUntil { self.commandResults.values.count == 1 }
        await finishScan(store, gate)

        pilotHandler.value = { _ in throw WizConnectionError.timeout }
        store.setTemperature(store.lights[0], value: 5000, commit: true)
        await waitUntil { store.statusIsError }

        XCTAssertTrue(store.lights[0].isOn)
        XCTAssertEqual(store.lights[0].temperature, 3000)
    }

    /// Replies can arrive out of order; the last command the user sent wins.
    func testLateReplyToOlderCommandDoesNotWinOverNewerOne() async throws {
        wizLights.value = [light(isOn: true)]
        let store = try await scannedStore()
        let slowReply = Gate()
        pilotHandler.value = { if $0 == Self.powerOff { slowReply.pass() } }
        let gate = startScan(store)

        store.setPower(store.lights[0], isOn: false)
        store.setPower(store.lights[0], isOn: true)
        await waitUntil { self.commandResults.values.count == 1 }
        wizLights.value = [light(isOn: false)]
        await finishScan(store, gate)
        XCTAssertTrue(store.lights[0].isOn)

        await openAndWaitForUpdate(slowReply, store)
        XCTAssertTrue(store.lights[0].isOn)
    }

    /// The newer command succeeded before the scan started, the older one is
    /// still unanswered when it ends.
    func testScanDoesNotBringBackAnOlderUnansweredCommand() async throws {
        wizLights.value = [light(isOn: true)]
        let store = try await scannedStore()
        let slowReply = Gate()
        pilotHandler.value = { if $0 == Self.powerOff { slowReply.pass() } }
        store.setPower(store.lights[0], isOn: false)
        store.setPower(store.lights[0], isOn: true)
        // The first scan's message is cleared when the newest command succeeds.
        await waitUntil { store.statusMessage == nil }

        await finishScan(store, startScan(store))
        XCTAssertTrue(store.lights[0].isOn)

        await openAndWaitForUpdate(slowReply, store)
        XCTAssertTrue(store.lights[0].isOn)
    }

    /// Two commands outlive the scan and both fail: nothing optimistic may stay.
    func testAllCommandsFailingAfterScanLeaveTheScannedState() async throws {
        wizLights.value = [light(isOn: false)]
        let store = try await scannedStore()
        let (first, second) = (Gate(), Gate())
        pilotHandler.value = {
            ($0 == Self.powerOn ? first : second).pass()
            throw WizConnectionError.timeout
        }
        let gate = startScan(store)
        store.setPower(store.lights[0], isOn: true)
        store.setTemperature(store.lights[0], value: 5000, commit: true)
        await finishScan(store, gate)

        second.open()
        await waitUntil { store.statusIsError }
        first.open()
        await waitUntil { !store.lights[0].isOn }
        XCTAssertEqual(store.lights[0].temperature, 3000)
    }

    // MARK: slider

    func testSliderBeingDraggedDuringScanKeepsItsValue() async throws {
        wizLights.value = [light(isOn: false, brightness: 70)]
        let store = try await scannedStore()
        wizLights.value = [light(isOn: true, brightness: 40, temperature: 4000)]
        let gate = startScan(store)

        store.setBrightness(store.lights[0], value: 25, commit: false)
        await finishScan(store, gate)

        XCTAssertEqual(store.lights[0].brightness, 25)
        XCTAssertTrue(store.lights[0].isOn, "fields the slider doesn't touch still update")
        XCTAssertEqual(store.lights[0].temperature, 4000)

        store.setBrightness(store.lights[0], value: store.lights[0].brightness, commit: true)
        await waitUntil { self.pilotCalls.values.count == 1 }
        XCTAssertEqual(pilotCalls.values.first, [.bool("state", true), .integer("dimming", 25)])
    }

    /// The card disappears with the light, so the drag never ends with a commit.
    func testUnsentSliderValueIsDroppedWhenAScanMissesTheLight() async throws {
        wizLights.value = [light(brightness: 70)]
        let store = try await scannedStore()
        store.setBrightness(store.lights[0], value: 25, commit: false)
        wizLights.value = []
        await finishScan(store, startScan(store))
        XCTAssertTrue(store.lights.isEmpty)

        wizLights.value = [light(brightness: 70)]
        await finishScan(store, startScan(store))
        XCTAssertEqual(store.lights[0].brightness, 70)
    }

    // MARK: what a scan still updates

    func testLightsAndFieldsNotTouchedDuringScanUpdate() async throws {
        wizLights.value = [light("aa", isOn: false), light("bb", isOn: false)]
        let store = try await scannedStore()
        wizLights.value = [light("aa", isOn: false, brightness: 40), light("bb", isOn: true, brightness: 20)]
        let gate = startScan(store)

        store.setPower(store.lights[0], isOn: true)
        await waitUntil { self.commandResults.values.count == 1 }
        await finishScan(store, gate)

        XCTAssertEqual(store.lights.map(\.isOn), [true, true])
        XCTAssertEqual(store.lights.map(\.brightness), [40, 20])
    }

    func testNextScanReplacesStateFromAnEarlierCommand() async throws {
        wizLights.value = [light(isOn: false)]
        let store = try await scannedStore()
        let gate = startScan(store)
        store.setPower(store.lights[0], isOn: true)
        await waitUntil { self.commandResults.values.count == 1 }
        await finishScan(store, gate)

        // Turned off at the wall switch, then the popover is opened again.
        await finishScan(store, startScan(store))
        XCTAssertFalse(store.lights[0].isOn)
    }
}
