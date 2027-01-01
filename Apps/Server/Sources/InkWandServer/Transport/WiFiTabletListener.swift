import Dispatch
import Foundation
#if os(Linux)
import Glibc
#elseif os(Windows)
import WinSDK
#else
import Darwin
#endif

final class WiFiTabletListener: @unchecked Sendable {
    #if os(Windows)
    private typealias SocketHandle = SOCKET
    private static let invalidSocket: SocketHandle = INVALID_SOCKET
    #else
    private typealias SocketHandle = Int32
    private static let invalidSocket: SocketHandle = -1
    #endif

    private let port: UInt16
    private let verbose: Bool
    private let coordinator: TabletSessionCoordinator
    private var listenFD: SocketHandle = invalidSocket

    #if os(Windows)
    private static let socketStartup: Bool = {
        var wsaData = WSAData()
        _ = WSAStartup(UInt16(0x0202), &wsaData)
        return true
    }()
    #endif

    init(port: UInt16, verbose: Bool, coordinator: TabletSessionCoordinator) {
        self.port = port
        self.verbose = verbose
        self.coordinator = coordinator
    }

    func start() throws {
        Self.ensureSocketStartup()
        #if os(Linux)
        listenFD = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
        #elseif os(Windows)
        listenFD = WinSDK.socket(AF_INET, Int32(SOCK_STREAM), Int32(IPPROTO_TCP.rawValue))
        #else
        listenFD = socket(AF_INET, SOCK_STREAM, 0)
        #endif
        guard listenFD != Self.invalidSocket else {
            throw ServerError.posix("wifi socket", Self.lastSocketError())
        }

        // Apply low-latency socket options
        Self.setLowLatency(listenFD)

        var yes: Int32 = 1
        #if os(Windows)
        _ = withUnsafePointer(to: &yes) { pointer in
            pointer.withMemoryRebound(to: CChar.self, capacity: MemoryLayout<Int32>.size) { bytes in
                setsockopt(listenFD, Int32(SOL_SOCKET), Int32(SO_REUSEADDR), bytes, Int32(MemoryLayout<Int32>.size))
            }
        }
        #else
        setsockopt(listenFD, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        #endif

        var address = sockaddr_in()
        #if os(Windows)
        address.sin_family = ADDRESS_FAMILY(AF_INET)
        address.sin_port = port.bigEndian
        var anyAddr = in_addr()
        _ = "0.0.0.0".withCString(encodedAs: UTF16.self) { InetPtonW(Int32(AF_INET), $0, &anyAddr) }
        address.sin_addr = anyAddr
        #else
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr = in_addr(s_addr: INADDR_ANY.bigEndian)
        #endif

        let bindResult = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPointer in
                #if os(Windows)
                WinSDK.bind(listenFD, sockaddrPointer, Int32(MemoryLayout<sockaddr_in>.size))
                #elseif os(Linux)
                Glibc.bind(listenFD, sockaddrPointer, socklen_t(MemoryLayout<sockaddr_in>.size))
                #else
                Darwin.bind(listenFD, sockaddrPointer, socklen_t(MemoryLayout<sockaddr_in>.size))
                #endif
            }
        }
        guard bindResult == 0 else {
            let code = Self.lastSocketError()
            stop()
            #if os(Windows)
            if code == Int32(WSAEADDRINUSE) {
                throw ServerError.portInUse(port)
            }
            #else
            if code == EADDRINUSE {
                throw ServerError.portInUse(port)
            }
            #endif
            throw ServerError.posix("wifi bind", code)
        }

        #if os(Linux)
        let listenResult = Glibc.listen(listenFD, 4)
        #elseif os(Windows)
        let listenResult = WinSDK.listen(listenFD, 4)
        #else
        let listenResult = Darwin.listen(listenFD, 4)
        #endif
        guard listenResult == 0 else {
            let code = Self.lastSocketError()
            stop()
            throw ServerError.posix("wifi listen", code)
        }

        print("Wi-Fi listener ready on 0.0.0.0:\(port).")

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.acceptLoop()
        }
    }

    func stop() {
        if listenFD != Self.invalidSocket {
            #if os(Windows)
            _ = WinSDK.closesocket(listenFD)
            #elseif os(Linux)
            _ = Glibc.close(listenFD)
            #else
            _ = Darwin.close(listenFD)
            #endif
            listenFD = Self.invalidSocket
        }
    }

    private func acceptLoop() {
        while listenFD != Self.invalidSocket {
            var address = sockaddr_in()
            #if os(Windows)
            var length: Int32 = Int32(MemoryLayout<sockaddr_in>.size)
            #else
            var length = socklen_t(MemoryLayout<sockaddr_in>.size)
            #endif
            let acceptedFD = withUnsafeMutablePointer(to: &address) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPointer in
                    #if os(Windows)
                    WinSDK.accept(listenFD, sockaddrPointer, &length)
                    #elseif os(Linux)
                    Glibc.accept(listenFD, sockaddrPointer, &length)
                    #else
                    Darwin.accept(listenFD, sockaddrPointer, &length)
                    #endif
                }
            }

            #if os(Windows)
            guard acceptedFD != Self.invalidSocket else {
                let code = Self.lastSocketError()
                if Self.isInterrupted(code) { continue }
                if verbose { print("wifi accept failed: \(code)") }
                Thread.sleep(forTimeInterval: 1.0)
                continue
            }
            #else
            guard acceptedFD >= 0 else {
                let code = Self.lastSocketError()
                if Self.isInterrupted(code) { continue }
                if verbose { print("wifi accept failed: \(String(cString: strerror(code)))") }
                Thread.sleep(forTimeInterval: 1.0)
                continue
            }
            #endif

            if verbose {
                print("Accepted Wi-Fi TCP connection from \(Self.ipString(from: address)).")
            }

            #if os(Windows)
            let client = TabletClient(acceptedSocket: acceptedFD, verbose: verbose)
            #else
            let client = TabletClient(acceptedFileDescriptor: acceptedFD, verbose: verbose)
            #endif
            DispatchQueue.global(qos: .userInitiated).async { [coordinator] in
                coordinator.runSession(client, transport: "Wi-Fi")
            }
        }
    }

    private static func ensureSocketStartup() {
        #if os(Windows)
        _ = socketStartup
        #endif
    }

    private static func lastSocketError() -> Int32 {
        #if os(Windows)
        return Int32(WSAGetLastError())
        #else
        return errno
        #endif
    }

    private static func isInterrupted(_ code: Int32) -> Bool {
        #if os(Windows)
        return code == Int32(WSAEINTR)
        #else
        return code == EINTR
        #endif
    }

    private static func ipString(from address: sockaddr_in) -> String {
        var addr = address.sin_addr
        #if os(Windows)
        var buffer = [WCHAR](repeating: 0, count: Int(INET_ADDRSTRLEN))
        let result = InetNtopW(Int32(AF_INET), &addr, &buffer, Int(INET_ADDRSTRLEN))
        if result != nil {
            return String(decoding: buffer.prefix { $0 != 0 }.map { UInt16($0) }, as: UTF16.self)
        }
        return "unknown"
        #else
        var ipBuffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
        inet_ntop(AF_INET, &addr, &ipBuffer, socklen_t(INET_ADDRSTRLEN))
        let ipBytes = ipBuffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        return String(decoding: ipBytes, as: UTF8.self)
        #endif
    }

    // Apply low-latency socket options (copied from TabletClient)
    private static func setLowLatency(_ fd: SocketHandle) {
        var enabled: Int32 = 1
        #if os(Windows)
        _ = withUnsafePointer(to: &enabled) { pointer in
            pointer.withMemoryRebound(to: CChar.self, capacity: MemoryLayout<Int32>.size) { bytes in
                setsockopt(fd, Int32(IPPROTO_TCP.rawValue), Int32(TCP_NODELAY), bytes, Int32(MemoryLayout<Int32>.size))
            }
        }
        #else
        _ = setsockopt(fd, Int32(IPPROTO_TCP), TCP_NODELAY, &enabled, socklen_t(MemoryLayout<Int32>.size))
        #endif

        #if !os(Windows)
        #if os(Linux)
        _ = setsockopt(fd, Int32(IPPROTO_TCP), TCP_QUICKACK, &enabled, socklen_t(MemoryLayout<Int32>.size))
        #endif
        var bufferSize: Int32 = 65536
        _ = setsockopt(fd, SOL_SOCKET, SO_SNDBUF, &bufferSize, socklen_t(MemoryLayout<Int32>.size))
        _ = setsockopt(fd, SOL_SOCKET, SO_RCVBUF, &bufferSize, socklen_t(MemoryLayout<Int32>.size))
        #endif
    }
}
