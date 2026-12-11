import Dispatch
import Foundation
#if os(Linux)
import Glibc
#elseif os(Windows)
import WinSDK
#else
import Darwin
#endif
import InkWandCore

final class UDPDiscoveryResponder: @unchecked Sendable {
    #if os(Windows)
    private typealias SocketHandle = SOCKET
    private static let invalidSocket: SocketHandle = INVALID_SOCKET
    #else
    private typealias SocketHandle = Int32
    private static let invalidSocket: SocketHandle = -1
    #endif

    private let advertisementProvider: @Sendable () -> ServerAdvertisement
    private let verbose: Bool
    private var fd: SocketHandle = invalidSocket

    #if os(Windows)
    private static let socketStartup: Bool = {
        var wsaData = WSAData()
        _ = WSAStartup(UInt16(0x0202), &wsaData)
        return true
    }()
    #endif

    init(
        advertisementProvider: @escaping @Sendable () -> ServerAdvertisement,
        verbose: Bool
    ) {
        self.advertisementProvider = advertisementProvider
        self.verbose = verbose
    }

    func start() {
        Self.ensureSocketStartup()
        #if os(Linux)
        fd = socket(AF_INET, Int32(SOCK_DGRAM.rawValue), 0)
        #elseif os(Windows)
        fd = WinSDK.socket(AF_INET, Int32(SOCK_DGRAM), Int32(IPPROTO_UDP.rawValue))
        #else
        fd = socket(AF_INET, SOCK_DGRAM, 0)
        #endif
        guard fd != Self.invalidSocket else {
            print("UDP discovery unavailable: \(Self.lastSocketError())")
            return
        }

        var yes: Int32 = 1
        #if os(Windows)
        _ = withUnsafePointer(to: &yes) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: MemoryLayout<Int32>.size) { bytes in
                setsockopt(fd, Int32(SOL_SOCKET), Int32(SO_REUSEADDR), bytes, Int32(MemoryLayout<Int32>.size))
            }
        }
        #else
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        #endif

        var address = sockaddr_in()
        #if os(Windows)
        address.sin_family = ADDRESS_FAMILY(AF_INET)
        address.sin_port = advertisementProvider().port.bigEndian
        var anyAddr = in_addr()
        _ = "0.0.0.0".withCString(encodedAs: UTF16.self) { InetPtonW(Int32(AF_INET), $0, &anyAddr) }
        address.sin_addr = anyAddr
        #else
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = advertisementProvider().port.bigEndian
        address.sin_addr = in_addr(s_addr: INADDR_ANY.bigEndian)
        #endif

        let bindResult = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPointer in
                #if os(Windows)
                WinSDK.bind(fd, sockaddrPointer, Int32(MemoryLayout<sockaddr_in>.size))
                #elseif os(Linux)
                Glibc.bind(fd, sockaddrPointer, socklen_t(MemoryLayout<sockaddr_in>.size))
                #else
                Darwin.bind(fd, sockaddrPointer, socklen_t(MemoryLayout<sockaddr_in>.size))
                #endif
            }
        }

        #if os(Windows)
        guard bindResult == 0 else {
            print("UDP discovery bind failed: \(Self.lastSocketError())")
            stop()
            return
        }
        #else
        guard bindResult == 0 else {
            print("UDP discovery bind failed: \(String(cString: strerror(errno)))")
            stop()
            return
        }
        #endif

        if verbose {
            print("UDP discovery ready on 0.0.0.0:\(advertisementProvider().port).")
        }

        DispatchQueue.global(qos: .utility).async { [weak self] in
            self?.receiveLoop()
        }
    }

    func stop() {
        if fd != Self.invalidSocket {
            #if os(Windows)
            _ = WinSDK.closesocket(fd)
            #elseif os(Linux)
            _ = Glibc.close(fd)
            #else
            _ = Darwin.close(fd)
            #endif
            fd = Self.invalidSocket
        }
    }

    private func receiveLoop() {
        var buffer = [UInt8](repeating: 0, count: 512)

        while fd != Self.invalidSocket {
            var sender = sockaddr_in()
            #if os(Windows)
            var senderLength: Int32 = Int32(MemoryLayout<sockaddr_in>.size)
            #else
            var senderLength = socklen_t(MemoryLayout<sockaddr_in>.size)
            #endif
            let count: Int
            #if os(Windows)
            count = buffer.withUnsafeMutableBytes { raw in
                withUnsafeMutablePointer(to: &sender) { pointer in
                    pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPointer in
                        Int(WinSDK.recvfrom(fd, raw.baseAddress?.assumingMemoryBound(to: CChar.self), Int32(raw.count), 0, sockaddrPointer, &senderLength))
                    }
                }
            }
            #elseif os(Linux)
            count = withUnsafeMutablePointer(to: &sender) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPointer in
                    Glibc.recvfrom(fd, &buffer, buffer.count, 0, sockaddrPointer, &senderLength)
                }
            }
            #else
            count = withUnsafeMutablePointer(to: &sender) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPointer in
                    Darwin.recvfrom(fd, &buffer, buffer.count, 0, sockaddrPointer, &senderLength)
                }
            }
            #endif

            guard count > 0 else {
                let err = Self.lastSocketError()
                if Self.isInterrupted(err) {
                    continue
                }
                if verbose, fd != Self.invalidSocket {
                    #if os(Windows)
                    print("UDP discovery receive failed: \(err)")
                    #else
                    print("UDP discovery receive failed: \(String(cString: strerror(errno)))")
                    #endif
                }
                Thread.sleep(forTimeInterval: 1.0)
                continue
            }

            let request = String(decoding: buffer.prefix(Int(count)), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard request == InkWandDiscoveryProtocol.request else {
                continue
            }

            let advertisement = advertisementProvider()
            guard let data = try? JSONEncoder().encode(advertisement),
                  let body = String(data: data, encoding: .utf8) else {
                continue
            }
            let response = Array("\(InkWandDiscoveryProtocol.response) \(body)\n".utf8)
            var replyAddress = sender
            _ = withUnsafePointer(to: &replyAddress) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPointer in
                    #if os(Windows)
                    response.withUnsafeBytes { raw in
                        WinSDK.sendto(fd, raw.baseAddress?.assumingMemoryBound(to: CChar.self), Int32(response.count), 0, sockaddrPointer, senderLength)
                    }
                    #elseif os(Linux)
                    Glibc.sendto(fd, response, response.count, 0, sockaddrPointer, senderLength)
                    #else
                    Darwin.sendto(fd, response, response.count, 0, sockaddrPointer, senderLength)
                    #endif
                }
            }

            if verbose {
                print("Answered UDP discovery from \(Self.ipString(from: sender)).")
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
}
