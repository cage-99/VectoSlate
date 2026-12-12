#if os(Linux) || os(macOS)
    import Foundation

    #if canImport(Glibc)
        import Glibc
    #elseif canImport(Darwin)
        import Darwin
    #endif

    /// A single action the desktop server hands to the InkWand Krita plugin.
    ///
    /// Pad buttons used to be typed as virtual key strokes, which only lands on the
    /// right Krita command when the keyboard layout, the XKB mapping and the user's
    /// shortcuts all agree. The plugin owns those commands directly, so the pad can
    /// ask for the command instead of imitating a keyboard.
    public enum KritaPadCommand: Equatable, Sendable {
        case pad(PadAction)
        case tool(PencilTool)

        /// The JSON line the plugin reads, or `nil` for actions the plugin does not own.
        ///
        /// Panning is a held key on the virtual keyboard; the plugin has no equivalent
        /// hold, so pan stays on the key path.
        public var payload: [UInt8]? {
            switch self {
            case let .pad(action):
                switch action {
                case .undo, .redo, .brushSmaller, .brushLarger, .opacityLower, .opacityHigher:
                    return Array(#"{"action":"\#(action.rawValue)"}"#.utf8)
                case .panBegan, .panEnded:
                    return nil
                }
            case let .tool(tool):
                return Array(#"{"action":"tool","tool":"\#(tool.rawValue)"}"#.utf8)
            }
        }
    }

    public struct KritaCanvasGeometry: Decodable, Equatable, Sendable {
        public var x: Int
        public var y: Int
        public var width: Int
        public var height: Int

        public init(x: Int, y: Int, width: Int, height: Int) {
            self.x = x
            self.y = y
            self.width = width
            self.height = height
        }
    }

    /// Forwards pad actions to the InkWand Krita plugin over a loopback socket.
    ///
    /// Every send opens a short-lived connection to `127.0.0.1:<port>`, writes one
    /// JSON line and closes it again. That keeps the server stateless: when Krita is
    /// closed the connect fails immediately and the caller falls back to key strokes.
    public final class KritaPadBridge: @unchecked Sendable {
        /// Must match `DEFAULT_PORT` in the Krita plugin (`pykrita/inkwand/bridge.py`).
        public static let defaultPort: UInt16 = 24819

        /// Host the plugin listens on. Loopback only: the bridge must never be reachable
        /// from the network.
        public static let host = "127.0.0.1"

        private let port: UInt16
        private let timeout: TimeInterval

        /// - Returns: `nil` when the bridge is switched off (`INKWAND_KRITA_BRIDGE=0`).
        public init?(
            environment: [String: String] = ProcessInfo.processInfo.environment,
            timeout: TimeInterval = 0.25
        ) {
            if environment["INKWAND_KRITA_BRIDGE"] == "0" {
                return nil
            }

            if let raw = environment["INKWAND_KRITA_BRIDGE_PORT"] {
                guard let parsed = UInt16(raw), parsed > 0 else {
                    return nil
                }
                port = parsed
            } else {
                port = Self.defaultPort
            }

            self.timeout = timeout
        }

        public var portNumber: UInt16 { port }

        /// Sends one command to the plugin.
        ///
        /// - Returns: `true` when the plugin accepted the command, `false` when it is
        ///   unreachable (Krita closed, plugin disabled) or the action has no plugin
        ///   equivalent. Callers must keep their own fallback for `false`.
        @discardableResult
        public func send(_ command: KritaPadCommand) -> Bool {
            guard let payload = command.payload else {
                return false
            }
            return sendLine(payload)
        }

        /// Requests the Krita canvas geometry in global screen coordinates.
        /// Returns nil when the plugin is unreachable, times out, or returns invalid data.
        public func requestCanvasGeometry(timeout: TimeInterval? = nil) -> KritaCanvasGeometry? {
            let payload = Array(#"{"action":"canvasGeometry"}"#.utf8)
            guard let line = Self.requestLine(payload, port: port, timeout: timeout ?? self.timeout) else {
                return nil
            }
            return try? JSONDecoder().decode(KritaCanvasGeometry.self, from: Data(line.utf8))
        }

        func sendLine(_ payload: [UInt8]) -> Bool {
            var bytes = payload
            bytes.append(0x0A)
            return Self.write(bytes, port: port, timeout: timeout)
        }

        private static func write(_ bytes: [UInt8], port: UInt16, timeout: TimeInterval) -> Bool {
            guard let descriptor = connectSocket(port: port, timeout: timeout) else { return false }
            defer { _ = close(descriptor) }
            return writeAll(bytes, to: descriptor, timeout: timeout)
        }

        private static func requestLine(_ payload: [UInt8], port: UInt16, timeout: TimeInterval) -> String? {
            guard let descriptor = connectSocket(port: port, timeout: timeout) else { return nil }
            defer { _ = close(descriptor) }
            var bytes = payload
            bytes.append(0x0A)
            guard writeAll(bytes, to: descriptor, timeout: timeout) else { return nil }
            return readLine(from: descriptor, timeout: timeout)
        }

        private static func connectSocket(port: UInt16, timeout: TimeInterval) -> Int32? {
            #if os(Linux)
                let descriptor = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
            #else
                let descriptor = socket(AF_INET, SOCK_STREAM, 0)
            #endif
            guard descriptor >= 0 else {
                return nil
            }

            #if os(macOS)
                var noSignal: Int32 = 1
                _ = setsockopt(
                    descriptor,
                    SOL_SOCKET,
                    SO_NOSIGPIPE,
                    &noSignal,
                    socklen_t(MemoryLayout<Int32>.size)
                )
            #endif

            let flags = fcntl(descriptor, F_GETFL, 0)
            guard flags >= 0, fcntl(descriptor, F_SETFL, flags | O_NONBLOCK) >= 0 else {
                _ = close(descriptor)
                return nil
            }

            var address = sockaddr_in()
            address.sin_family = sa_family_t(AF_INET)
            address.sin_port = port.bigEndian
            address.sin_addr = in_addr(s_addr: inet_addr(host))

            let connected = withUnsafePointer(to: &address) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    connect(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }

            if connected != 0 {
                guard errno == EINPROGRESS else {
                    _ = close(descriptor)
                    return nil
                }
                guard waitForWrite(descriptor, timeout: timeout) else {
                    _ = close(descriptor)
                    return nil
                }
                var socketError: Int32 = 0
                var length = socklen_t(MemoryLayout<Int32>.size)
                guard getsockopt(descriptor, SOL_SOCKET, SO_ERROR, &socketError, &length) == 0,
                      socketError == 0
                else {
                    _ = close(descriptor)
                    return nil
                }
            }

            return descriptor
        }

        private static func readLine(from descriptor: Int32, timeout: TimeInterval) -> String? {
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 512)
            let deadline = Date().addingTimeInterval(timeout)
            while Date() < deadline {
                let remaining = max(0, Int(deadline.timeIntervalSinceNow * 1000))
                guard waitForRead(descriptor, timeoutMilliseconds: Int32(min(remaining, 250))) else {
                    continue
                }
                let count = criticalRecv(descriptor, &buffer, buffer.count)
                if count > 0 {
                    data.append(buffer, count: count)
                    if let newline = data.firstIndex(of: 0x0A) {
                        let line = data.prefix(upTo: newline)
                        return String(data: line, encoding: .utf8)
                    }
                    if data.count > 4096 { return nil }
                    continue
                }
                if count == 0 { break }
                if errno == EAGAIN || errno == EWOULDBLOCK { continue }
                return nil
            }
            return nil
        }

        private static func waitForRead(_ descriptor: Int32, timeoutMilliseconds: Int32) -> Bool {
            var pollDescriptor = pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0)
            let ready = poll(&pollDescriptor, 1, timeoutMilliseconds)
            guard ready > 0 else { return false }
            return pollDescriptor.revents & Int16(POLLIN) != 0
        }

        private static func writeAll(_ bytes: [UInt8], to descriptor: Int32, timeout: TimeInterval) -> Bool {
            var written = 0
            while written < bytes.count {
                let result = bytes.withUnsafeBytes { buffer -> Int in
                    guard let base = buffer.baseAddress else {
                        return -1
                    }
                    return criticalSend(
                        descriptor,
                        base.advanced(by: written),
                        bytes.count - written
                    )
                }

                if result > 0 {
                    written += result
                    continue
                }

                if result < 0, errno == EAGAIN || errno == EWOULDBLOCK {
                    guard waitForWrite(descriptor, timeout: timeout) else {
                        return false
                    }
                    continue
                }

                return false
            }
            return true
        }

        private static func waitForWrite(_ descriptor: Int32, timeout: TimeInterval) -> Bool {
            var pollDescriptor = pollfd(
                fd: descriptor,
                events: Int16(POLLOUT),
                revents: 0
            )
            let milliseconds = Int32((timeout * 1000).rounded(.up))
            let ready = poll(&pollDescriptor, 1, milliseconds)
            guard ready > 0 else {
                return false
            }
            return pollDescriptor.revents & Int16(POLLOUT) != 0
        }
    }

    /// `send` that never raises `SIGPIPE`; a closed reader must not kill the server.
    private func criticalSend(_ descriptor: Int32, _ bytes: UnsafeRawPointer, _ count: Int) -> Int {
        #if os(Linux)
            return Glibc.send(descriptor, bytes, count, Int32(MSG_NOSIGNAL))
        #else
            return Darwin.send(descriptor, bytes, count, 0)
        #endif
    }

    private func criticalRecv(_ descriptor: Int32, _ bytes: UnsafeMutableRawPointer, _ count: Int) -> Int {
        #if os(Linux)
            return Glibc.recv(descriptor, bytes, count, 0)
        #else
            return Darwin.recv(descriptor, bytes, count, 0)
        #endif
    }
#endif
