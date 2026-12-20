import Foundation

/// Runs blocking calls (BSD UDP sockets) off Swift's cooperative thread pool.
///
/// The cooperative pool has one thread per core; parking those threads in
/// `recvfrom` for a silent bulb stalls every other `async` task in the app.
enum BlockingIO {
    static let queueLabel = "com.codex.wiz-kontrol.blocking-io"
    private static let queue = DispatchQueue(label: queueLabel, qos: .userInitiated, attributes: .concurrent)

    static func run<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { continuation.resume(with: Result { try work() }) }
        }
    }
}
