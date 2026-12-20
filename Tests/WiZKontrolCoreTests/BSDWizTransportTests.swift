import Darwin
import XCTest
@testable import WiZKontrolCore

/// A UDP socket bound to 127.0.0.1 on an ephemeral port that plays the bulb.
private final class LoopbackUDPServer: @unchecked Sendable {
    let fd: Int32
    let port: UInt16

    init() throws {
        let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let bound = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { socketAddress -> Bool in
                bind(fd, socketAddress, length) == 0 && getsockname(fd, socketAddress, &length) == 0
            }
        }
        guard fd >= 0, bound else {
            close(fd)
            throw POSIXError(.EADDRNOTAVAIL)
        }
        self.fd = fd
        port = UInt16(bigEndian: address.sin_port)
    }

    /// Answers the next datagram with `reply`, from this server's address.
    func replyOnce(with reply: Data) {
        let fd = fd
        Thread.detachNewThread {
            var buffer = [UInt8](repeating: 0, count: 2048)
            var source = sockaddr_in()
            var length = socklen_t(MemoryLayout<sockaddr_in>.size)
            withUnsafeMutablePointer(to: &source) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { socketAddress in
                    guard recvfrom(fd, &buffer, buffer.count, 0, socketAddress, &length) > 0 else { return }
                    reply.withUnsafeBytes { bytes in
                        _ = sendto(fd, bytes.baseAddress, bytes.count, 0, socketAddress, length)
                    }
                }
            }
        }
    }

    deinit { close(fd) }
}

final class BSDWizTransportTests: XCTestCase {
    /// Runs a blocking call on its own thread so a hang fails the test instead of the run.
    private func run(
        timeout: TimeInterval,
        _ body: @escaping @Sendable () throws -> Data
    ) -> Result<Data, Error>? {
        let done = expectation(description: "request finished")
        let box = ResultBox()
        Thread.detachNewThread {
            box.result = Result { try body() }
            done.fulfill()
        }
        wait(for: [done], timeout: timeout)
        return box.result
    }

    func testRequestReturnsBulbReply() throws {
        let server = try LoopbackUDPServer()
        server.replyOnce(with: Data(#"{"result":{"success":true}}"#.utf8))
        let transport = BSDWizTransport(port: server.port, timeoutMilliseconds: 500)

        let result = run(timeout: 3) { try transport.request(ip: "127.0.0.1", payload: Data("{}".utf8)) }

        XCTAssertEqual(try result?.get(), Data(#"{"result":{"success":true}}"#.utf8))
    }

    /// Regression: 1100 ms was passed as tv_usec = 1_100_000, which setsockopt
    /// rejects (EDOM), so recvfrom blocked forever on a silent bulb.
    func testRequestTimesOutWhenBulbIsSilent() throws {
        let server = try LoopbackUDPServer()
        let transport = BSDWizTransport(port: server.port, timeoutMilliseconds: 1100)

        let started = Date()
        let result = run(timeout: 4) { try transport.request(ip: "127.0.0.1", payload: Data("{}".utf8)) }

        guard case .failure(WizConnectionError.timeout)? = result else {
            return XCTFail("expected timeout, got \(String(describing: result))")
        }
        XCTAssertEqual(Date().timeIntervalSince(started), 1.1, accuracy: 0.6)
        withExtendedLifetime(server) {}
    }

    /// An empty or malformed IP used to become 255.255.255.255 via inet_addr
    /// and then hang in recvfrom.
    func testRequestRejectsInvalidIPAddress() {
        let transport = BSDWizTransport(port: 9, timeoutMilliseconds: 200)
        for ip in ["", "not-an-ip", "300.1.1.1"] {
            let result = run(timeout: 3) { try transport.request(ip: ip, payload: Data("{}".utf8)) }
            guard case .failure(WizConnectionError.socket)? = result else {
                XCTFail("\(ip): expected socket error, got \(String(describing: result))")
                continue
            }
        }
    }
}

private final class ResultBox: @unchecked Sendable {
    var result: Result<Data, Error>?
}

final class WizDiscoveryStateRefreshTests: XCTestCase {
    func testRefreshStatesReadsBulbsConcurrentlyAndKeepsOrder() {
        let lights = (1...5).map { makeLight(id: "l\($0)", ip: "10.0.0.\($0)") }
        let started = Date()

        let refreshed = WizClient.refreshStates(of: lights) { ip in
            Thread.sleep(forTimeInterval: 0.3)
            var state = makeLight(id: "ignored", ip: ip, isOn: true)
            state.brightness = Double(ip.split(separator: ".").last!)! * 10
            return state
        }

        XCTAssertLessThan(Date().timeIntervalSince(started), 1.0, "5 × 0.3 s reads should overlap")
        XCTAssertEqual(refreshed.map(\.id), ["l1", "l2", "l3", "l4", "l5"])
        XCTAssertTrue(refreshed.allSatisfy(\.isOn))
        XCTAssertEqual(refreshed.map(\.brightness), [10, 20, 30, 40, 50])
    }

    func testRefreshStatesKeepsDiscoveryDefaultsWhenReadFails() {
        let lights = [makeLight(id: "l1", ip: "10.0.0.1")]
        let refreshed = WizClient.refreshStates(of: lights) { _ in throw WizConnectionError.timeout }
        XCTAssertEqual(refreshed.map(\.id), ["l1"])
        XCTAssertEqual(refreshed.first?.brightness, 70)
        XCTAssertEqual(refreshed.first?.isOn, false)
    }
}
