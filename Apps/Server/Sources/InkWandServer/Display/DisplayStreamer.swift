import Foundation
import InkWandCore

/// Captures the mirrored monitor and pushes MJPEG frames to one tablet client.
///
/// One streamer exists per active session. It is created lazily when the iPad asks
/// for the graphics screen mode and is dropped as soon as the session ends.
final class DisplayStreamer: @unchecked Sendable {
    private let lock = NSLock()
    private let queue = DispatchQueue(label: "inkwand.display-streamer")
    private let send: (InkMessage) throws -> Void
    private let regionProvider: () -> DisplayRegion
    private let environment: [String: String]
    private let regionRefreshInterval: TimeInterval = 5

    private var running = false
    private var control: DisplayControl?
    private var inFlight = false
    private var sequence: UInt64 = 0
    private var lastStatsAt: Date = .distantPast
    private var framesSent: UInt64 = 0
    private var framesDropped: UInt64 = 0
    private var cachedRegion: DisplayRegion?
    private var regionResolvedAt: Date = .distantPast

    init(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        regionProvider: @escaping () -> DisplayRegion,
        send: @escaping (InkMessage) throws -> Void
    ) {
        self.environment = environment
        self.regionProvider = regionProvider
        self.send = send
    }

    static func isEnabled(environment: [String: String] = ProcessInfo.processInfo.environment) -> Bool {
        environment["INKWAND_DISPLAY_STREAM"] != "0"
    }

    func start(control: DisplayControl) {
        guard Self.isEnabled(environment: environment) else {
            ServerLog.info("display stream disabled (INKWAND_DISPLAY_STREAM=0)")
            return
        }
        lock.lock()
        self.control = control
        let shouldStart = !running
        running = true
        if shouldStart {
            // Re-resolve the monitor on every (re)start: the Krita window may have
            // moved to another screen since the last session.
            cachedRegion = nil
        }
        lock.unlock()
        guard shouldStart else { return }

        let region = currentRegion()
        ServerLog.info("display stream started (region \(region.grimGeometry()) @ \(Int(normalizedFPS(control.framesPerSecond)))fps)")
        scheduleNext(after: 0)
    }

    func update(control: DisplayControl) {
        lock.lock()
        self.control = control
        let wasRunning = running
        if control.action == .stop {
            running = false
        }
        lock.unlock()
        if control.action == .stop, wasRunning {
            ServerLog.info("display stream stopped")
        }
    }

    func stop() {
        lock.lock()
        let wasRunning = running
        running = false
        control = nil
        lock.unlock()
        if wasRunning {
            ServerLog.info("display stream stopped")
        }
    }

    private func scheduleNext(after delay: TimeInterval) {
        queue.asyncAfter(deadline: .now() + delay) { [weak self] in
            self?.tick()
        }
    }

    private func tick() {
        lock.lock()
        let control = running ? self.control : nil
        let busy = inFlight
        if control != nil, busy {
            framesDropped += 1
        }
        if control != nil, !busy {
            inFlight = true
        }
        lock.unlock()

        guard let control else { return }
        let interval = 1.0 / normalizedFPS(control.framesPerSecond)
        guard !busy else {
            scheduleNext(after: interval)
            return
        }

        let started = Date()
        defer {
            lock.lock()
            inFlight = false
            let stillRunning = running
            lock.unlock()
            if stillRunning {
                let elapsed = Date().timeIntervalSince(started)
                scheduleNext(after: max(0, interval - elapsed))
            }
        }

        let region = currentRegion()
        do {
            guard region.isValid else { throw DisplayStreamerError.invalidRegion }
            guard let scaled = DisplayScaling.fit(
                region: region,
                maxWidth: Int(control.maxWidth),
                maxHeight: Int(control.maxHeight)
            ) else {
                throw DisplayStreamerError.invalidRegion
            }
            let frame = try DisplayCapture.capture(
                capture: scaled,
                quality: control.quality,
                environment: environment
            )
            try send(.displayFrame(DisplayFrame(
                sequence: nextSequence(),
                width: Double(frame.width),
                height: Double(frame.height),
                capturedAt: Date().timeIntervalSinceReferenceDate,
                jpeg: frame.jpeg
            )))
            noteSent()
        } catch {
            ServerLog.info("display stream capture failed: \(error)")
            try? send(.displayStatus(DisplayStatus(
                streaming: false,
                sourceX: Double(region.x),
                sourceY: Double(region.y),
                sourceWidth: Double(region.width),
                sourceHeight: Double(region.height),
                message: "Capture fehlgeschlagen: \(error)"
            )))
            stop()
        }
    }

    /// Resolves the mirrored monitor lazily. `regionProvider` shells out to
    /// `hyprctl`, so it must never run once per frame or while holding the lock.
    private func currentRegion() -> DisplayRegion {
        lock.lock()
        let cached = cachedRegion
        let resolvedAt = regionResolvedAt
        lock.unlock()

        if let cached, Date().timeIntervalSince(resolvedAt) < regionRefreshInterval {
            return cached
        }

        let fresh = regionProvider()
        lock.lock()
        cachedRegion = fresh
        regionResolvedAt = Date()
        lock.unlock()
        return fresh
    }

    private func nextSequence() -> UInt64 {
        lock.lock(); defer { lock.unlock() }
        sequence &+= 1
        return sequence
    }

    private func noteSent() {
        lock.lock()
        framesSent += 1
        let now = Date()
        let shouldLog = now.timeIntervalSince(lastStatsAt) >= 5
        let sent = framesSent
        let dropped = framesDropped
        if shouldLog { lastStatsAt = now }
        lock.unlock()
        if shouldLog {
            ServerLog.info("display frame stats sent=\(sent) dropped=\(dropped)")
        }
    }

    private func normalizedFPS(_ fps: Double) -> Double {
        min(60, max(1, fps.isFinite ? fps : 15))
    }
}
