import Foundation
import InkWandCore
#if os(Windows)
import WinSDK
#endif

enum ServerError: Error, CustomStringConvertible {
    case commandFailed(String, Int32)
    case connectionClosed
    case invalidHost(String)
    case messageTooLarge(limit: Int)
    case portInUse(UInt16)
    case posix(String, Int32)
    case unsupportedProtocolVersion(Int)
    case uinputUnavailable(Int32)

    var description: String {
        switch self {
        case let .commandFailed(command, status):
            return "Command failed with status \(status): \(command)"
        case .connectionClosed:
            return "Connection closed by the iPad."
        case let .invalidHost(host):
            return "Invalid host: \(host)."
        case let .messageTooLarge(limit):
            return "Incoming message exceeded the \(limit)-byte limit without a newline; closing the connection."
        case let .portInUse(port):
            return "Port \(port) is already in use. Stop the process using that port, or run InkWandServer --port <other-port>."
        case let .posix(operation, code):
            return "\(operation) failed: \(Self.errorMessage(code))"
        case let .unsupportedProtocolVersion(version):
            return "Unsupported InkWand protocol version \(version); expected \(inkWandProtocolVersion)."
        case let .uinputUnavailable(code):
            return "Could not open /dev/uinput: \(Self.errorMessage(code)). Check Linux uinput permissions, group membership, or udev rules."
        }
    }

    private static func errorMessage(_ code: Int32) -> String {
        #if os(Windows)
        let flags = DWORD(FORMAT_MESSAGE_ALLOCATE_BUFFER | FORMAT_MESSAGE_FROM_SYSTEM | FORMAT_MESSAGE_IGNORE_INSERTS)
        var buffer: UnsafeMutablePointer<WCHAR>? = nil
        let length = withUnsafeMutablePointer(to: &buffer) { ptr in
            ptr.withMemoryRebound(to: WCHAR.self, capacity: 1) { wcharPtr in
                FormatMessageW(flags, nil, DWORD(bitPattern: code), 0, wcharPtr, 0, nil)
            }
        }
        if length > 0, let buffer {
            let message = String(decodingCString: buffer, as: UTF16.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            LocalFree(buffer)
            if !message.isEmpty {
                return "\(message) (\(code))"
            }
        }
        return "error \(code)"
        #else
        return String(cString: strerror(code))
        #endif
    }
}
