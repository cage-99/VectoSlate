import Foundation

final class USBMuxTunnel {
    private let process: Process
    private let verbose: Bool

    private init(process: Process, verbose: Bool) {
        self.process = process
        self.verbose = verbose
    }

    static func startBestEffort(localPort: UInt16, devicePort: UInt16, verbose: Bool) -> USBMuxTunnel? {
        #if os(Windows)
        guard let iproxy = commandPath("iproxy.exe") ?? commandPath("iproxy") else {
            print("iproxy not found; using existing tunnel on 127.0.0.1:\(localPort) if available.")
            return nil
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: iproxy)
        process.arguments = ["\(localPort)", "\(devicePort)"]
        #else
        guard Self.commandExists("iproxy") else {
            print("iproxy not found; using existing tunnel on 127.0.0.1:\(localPort) if available.")
            return nil
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["iproxy", "\(localPort)", "\(devicePort)"]
        #endif
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            print("Could not start iproxy: \(error). Using existing tunnel on 127.0.0.1:\(localPort) if available.")
            return nil
        }

        if verbose {
            print("started iproxy \(localPort) \(devicePort)")
        }

        Thread.sleep(forTimeInterval: 0.4)

        if !process.isRunning {
            print("iproxy exited immediately with status \(process.terminationStatus); using existing tunnel on 127.0.0.1:\(localPort) if available.")
            return nil
        }

        return USBMuxTunnel(process: process, verbose: verbose)
    }

    func stop() {
        guard process.isRunning else { return }

        if verbose {
            print("stopping iproxy")
        }

        process.terminate()
        process.waitUntilExit()
    }

    #if !os(Windows)
    private static func commandExists(_ name: String) -> Bool {
        commandPath(name) != nil
    }
    #endif

    private static func commandPath(_ name: String) -> String? {
        #if os(Windows)
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "C:\\Windows\\System32\\where.exe")
        process.arguments = [name]
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        #else
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["which", name]
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        #endif

        do {
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { return nil }
            let data = output.fileHandleForReading.readDataToEndOfFile()
            let path = String(decoding: data, as: UTF8.self)
                .split(whereSeparator: \.isNewline)
                .map(String.init)
                .first?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return (path?.isEmpty == false) ? path : nil
        } catch {
            return nil
        }
    }
}
