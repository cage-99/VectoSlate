import Foundation
#if os(Linux)
import Glibc
#elseif os(Windows)
import WinSDK
#else
import Darwin
#endif

enum NetworkInterfaces {
    static func localIPv4Addresses() -> [String] {
        localIPv4AddressRecords().map { "\($0.address) (\($0.interfaceName))" }
    }

    static func localIPv4AddressRecords() -> [(address: String, interfaceName: String)] {
        #if os(Windows)
        return windowsLocalIPv4AddressRecords()
        #else
        var interfacesPointer: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&interfacesPointer) == 0, let firstInterface = interfacesPointer else {
            return []
        }
        defer {
            freeifaddrs(interfacesPointer)
        }

        var addresses: [(address: String, interfaceName: String)] = []
        var current: UnsafeMutablePointer<ifaddrs>? = firstInterface

        while let interface = current {
            defer {
                current = interface.pointee.ifa_next
            }

            guard let address = interface.pointee.ifa_addr else {
                continue
            }
            guard Int32(address.pointee.sa_family) == AF_INET else {
                continue
            }

            var socketAddress = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee }
            let flags = interface.pointee.ifa_flags
            guard flags & UInt32(IFF_UP) != 0, flags & UInt32(IFF_LOOPBACK) == 0 else {
                continue
            }

            var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            guard inet_ntop(AF_INET, &socketAddress.sin_addr, &buffer, socklen_t(INET_ADDRSTRLEN)) != nil else {
                continue
            }

            let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
            let ip = String(decoding: bytes, as: UTF8.self)
            let name = String(cString: interface.pointee.ifa_name)
            addresses.append((address: ip, interfaceName: name))
        }

        return addresses
        #endif
    }

    #if os(Windows)
    private static func windowsLocalIPv4AddressRecords() -> [(address: String, interfaceName: String)] {
        var size: ULONG = 0
        var hint = [UInt8](repeating: 0, count: Int(MemoryLayout<IP_ADAPTER_ADDRESSES>.size))
        let flags = ULONG(GAA_FLAG_SKIP_ANYCAST | GAA_FLAG_SKIP_MULTICAST | GAA_FLAG_SKIP_DNS_SERVER)
        var result = hint.withUnsafeMutableBytes { raw in
            GetAdaptersAddresses(ULONG(AF_UNSPEC), flags, nil, raw.baseAddress?.assumingMemoryBound(to: IP_ADAPTER_ADDRESSES.self), &size)
        }
        var buffer = [UInt8](repeating: 0, count: Int(size == 0 ? 15_000 : size))
        result = buffer.withUnsafeMutableBytes { raw in
            GetAdaptersAddresses(ULONG(AF_UNSPEC), flags, nil, raw.baseAddress?.assumingMemoryBound(to: IP_ADAPTER_ADDRESSES.self), &size)
        }
        guard result == ERROR_SUCCESS else { return [] }

        var addresses: [(address: String, interfaceName: String)] = []
        buffer.withUnsafeMutableBytes { raw in
            guard let base = raw.baseAddress?.assumingMemoryBound(to: IP_ADAPTER_ADDRESSES.self) else { return }
            var current: UnsafeMutablePointer<IP_ADAPTER_ADDRESSES>? = base
            while let adapter = current {
                let adapterName: String = {
                    guard let ptr = adapter.pointee.FriendlyName else { return "adapter" }
                    var chars: [UInt16] = []
                    var i = 0
                    while ptr[i] != 0 { chars.append(UInt16(ptr[i])); i += 1 }
                    return String(decoding: chars, as: UTF16.self)
                }()
                let isUp = adapter.pointee.OperStatus == IfOperStatusUp
                let isLoopback = adapter.pointee.IfType == IF_TYPE_SOFTWARE_LOOPBACK
                if isUp && !isLoopback {
                    var unicast = adapter.pointee.FirstUnicastAddress
                    while let ua = unicast {
                        let sa = ua.pointee.Address.lpSockaddr
                        if let sa, Int32(sa.pointee.sa_family) == AF_INET {
                            let ipv4 = sa.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee }
                            var addr = ipv4.sin_addr
                            var ipBuffer = [WCHAR](repeating: 0, count: Int(INET_ADDRSTRLEN))
                            let ok = InetNtopW(Int32(AF_INET), &addr, &ipBuffer, Int(INET_ADDRSTRLEN))
                            if ok != nil {
                                let ip = String(decoding: ipBuffer.prefix { $0 != 0 }.map { UInt16($0) }, as: UTF16.self)
                                if !ip.isEmpty {
                                    addresses.append((address: ip, interfaceName: adapterName))
                                }
                            }
                        }
                        unicast = ua.pointee.Next
                    }
                }
                current = adapter.pointee.Next
            }
        }
        return addresses
    }
    #endif
}
