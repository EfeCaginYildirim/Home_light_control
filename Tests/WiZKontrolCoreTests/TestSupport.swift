import Foundation
import XCTest
@testable import WiZKontrolCore

/// Thread-safe call recorder usable from `@Sendable` closures.
final class Recorder<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Value] = []

    func append(_ value: Value) {
        lock.lock(); defer { lock.unlock() }
        storage.append(value)
    }

    var values: [Value] {
        lock.lock(); defer { lock.unlock() }
        return storage
    }
}

/// A thread-safe value the fakes read while a test changes it.
final class Shared<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: Value

    init(_ value: Value) { storage = value }

    var value: Value {
        get { lock.lock(); defer { lock.unlock() }; return storage }
        set { lock.lock(); defer { lock.unlock() }; storage = newValue }
    }
}

/// Holds a blocking fake until the test opens it. Gives up after a few seconds
/// so a failing test can't leave a thread parked forever.
final class Gate: Sendable {
    private let semaphore = DispatchSemaphore(value: 0)
    func open() { semaphore.signal() }
    func pass() { _ = semaphore.wait(timeout: .now() + 5) }
}

final class InMemorySecretStore: SecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private var items: [String: String] = [:]
    private var reads = 0
    var failSaves = false

    var readCount: Int {
        lock.lock(); defer { lock.unlock() }
        return reads
    }

    func read(service: String, account: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        reads += 1
        return items["\(service)/\(account)"]
    }

    func save(_ value: String?, service: String, account: String) throws {
        lock.lock(); defer { lock.unlock() }
        if failSaves { throw NSError(domain: "test", code: 1) }
        items["\(service)/\(account)"] = value
    }
}

func makeLight(
    id: String,
    provider: LightProvider = .wiz,
    ip: String? = "192.168.1.10",
    name: String = "Light",
    isOn: Bool = false,
    supportsColorTemperature: Bool = true,
    supportsBrightness: Bool = true
) -> SmartLight {
    SmartLight(
        id: id,
        provider: provider,
        nativeID: provider == .homeAssistant ? String(id.dropFirst(3)) : id,
        ipAddress: provider == .wiz ? ip : nil,
        model: provider == .wiz ? "WiZ" : "Home Assistant",
        name: name,
        isOn: isOn,
        brightness: 70,
        red: 255,
        green: 224,
        blue: 176,
        temperature: 3000,
        supportsBrightness: supportsBrightness,
        supportsColor: true,
        supportsColorTemperature: supportsColorTemperature
    )
}

/// Polls a main-actor condition until it holds or the timeout expires.
@MainActor
func waitUntil(
    timeout: TimeInterval = 2,
    file: StaticString = #filePath,
    line: UInt = #line,
    _ condition: () -> Bool
) async {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() {
        if Date() > deadline {
            XCTFail("Condition not met within \(timeout)s", file: file, line: line)
            return
        }
        try? await Task.sleep(nanoseconds: 5_000_000)
    }
}

func json(_ object: Any) -> Data {
    try! JSONSerialization.data(withJSONObject: object)
}
