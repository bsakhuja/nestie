import Foundation
import os

/// DEBUG-only lag diagnostics. Filter Xcode's console on "[Perf]" or use
/// Console.app: subsystem com.bsakhuja.nestie, category Perf.
///
/// - `Perf.log` prints a timestamped line (ms since launch).
/// - `Perf.measure` times a block and warns when it exceeds `warnAfter`.
/// - `Perf.startStallMonitor()` pings the main thread every 50 ms and logs
///   any gap over 100 ms along with the last `Perf.mark` seen, so a hitch
///   points at the code that was running or about to run.
/// Everything compiles to nothing in Release.
enum Perf {
    #if DEBUG
    private static let logger = Logger(subsystem: "com.bsakhuja.nestie", category: "Perf")
    private static let launch = ContinuousClock.now
    private static let lock = OSAllocatedUnfairLock(initialState: "launch")

    private static func ms() -> Int {
        let d = ContinuousClock.now - launch
        return Int(d.components.seconds * 1000 + d.components.attoseconds / 1_000_000_000_000_000)
    }

    static func log(_ message: @autoclosure () -> String) {
        let text = message()
        logger.notice("[Perf] +\(ms())ms \(text, privacy: .public)")
        print("[Perf] +\(ms())ms \(text)")
    }

    /// Records the most recent app-level event for the stall monitor.
    static func mark(_ label: String) {
        lock.withLock { $0 = label }
        log("mark: \(label)")
    }

    @discardableResult
    static func measure<T>(_ label: String, warnAfter: Double = 8, _ body: () -> T) -> T {
        let start = ContinuousClock.now
        let result = body()
        let d = ContinuousClock.now - start
        let elapsed = Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15
        log("\(label) took \(String(format: "%.1f", elapsed)) ms\(elapsed > warnAfter ? "  <-- SLOW" : "")")
        return result
    }

    /// Reports main-thread stalls (> 100 ms) with the last mark.
    static func startStallMonitor() {
        let thread = Thread {
            while true {
                let sent = ContinuousClock.now
                nonisolated(unsafe) var answered = false
                DispatchQueue.main.async { answered = true }
                Thread.sleep(forTimeInterval: 0.05)
                while !answered {
                    Thread.sleep(forTimeInterval: 0.01)
                    let waited = ContinuousClock.now - sent
                    let waitedMs = Int(waited.components.seconds * 1000 + waited.components.attoseconds / 1_000_000_000_000_000)
                    if waitedMs > 100, waitedMs % 50 < 12 {
                        log("MAIN THREAD STALLED \(waitedMs) ms; last mark: \(lock.withLock { $0 })")
                    }
                }
            }
        }
        thread.qualityOfService = .utility
        thread.start()
    }
    #else
    static func log(_ message: @autoclosure () -> String) {}
    static func mark(_ label: String) {}
    @discardableResult
    static func measure<T>(_ label: String, warnAfter: Double = 8, _ body: () -> T) -> T { body() }
    static func startStallMonitor() {}
    #endif
}
