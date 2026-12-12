import Foundation

struct CapturedFrame: Sendable {
    var jpeg: Data
    var width: Int
    var height: Int
}

enum DisplayCapture {
    static func grimCommand(capture: ScaledCapture, qualityPercent: Int) -> [String] {
        let q = min(100, max(1, qualityPercent))
        var command = ["grim", "-g", capture.region.grimGeometry()]
        if capture.width != capture.region.width || capture.height != capture.region.height {
            // grim scales with one factor; the aspect ratio is preserved by
            // DisplayScaling, so a small rounding difference in height is fine.
            let factor = Double(capture.width) / Double(capture.region.width)
            command += ["-s", String(format: "%.5f", factor)]
        }
        command += ["-t", "jpeg", "-q", String(q), "-"]
        return command
    }

    static func ffmpegCommand(capture: ScaledCapture, qualityPercent: Int) -> [String] {
        let q = min(31, max(2, 31 - (qualityPercent * 29 / 100))) // ffmpeg mjpeg qscale 2(best)-31(worst)
        return [
            "ffmpeg", "-hide_banner", "-loglevel", "error",
            "-f", "x11grab",
            "-video_size", "\(capture.region.width)x\(capture.region.height)",
            "-i", ":0.0+\(capture.region.x),\(capture.region.y)",
            "-frames:v", "1",
            "-vf", "scale=\(capture.width):\(capture.height)",
            "-c:v", "mjpeg",
            "-q:v", String(q),
            "-f", "image2pipe",
            "-",
        ]
    }

    /// Captures one JPEG frame of the region.
    ///
    /// grim is the only backend that works on Wayland (it uses the compositor's
    /// screencopy protocol). ffmpeg's x11grab sees an empty XWayland root and
    /// yields black frames, so it is used only when grim is missing.
    static func capture(
        capture: ScaledCapture,
        quality: Double,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) throws -> CapturedFrame {
        let qualityPercent = Int((min(1.0, max(0.0, quality)) * 100).rounded())
        let command: [String]
        if commandExists("grim", environment: environment) {
            command = grimCommand(capture: capture, qualityPercent: qualityPercent)
        } else if commandExists("ffmpeg", environment: environment) {
            command = ffmpegCommand(capture: capture, qualityPercent: qualityPercent)
        } else {
            throw DisplayStreamerError.noCaptureBackend
        }

        let data = try run(command: command)
        guard !data.isEmpty else { throw DisplayStreamerError.emptyCapture }
        return CapturedFrame(jpeg: data, width: capture.width, height: capture.height)
    }

    static func commandExists(_ name: String, environment: [String: String] = ProcessInfo.processInfo.environment) -> Bool {
        let path = environment["PATH"] ?? "/usr/bin:/bin:/usr/local/bin"
        for dir in path.split(separator: ":") {
            let candidate = String(dir) + "/" + name
            if FileManager.default.isExecutableFile(atPath: candidate) {
                return true
            }
        }
        return false
    }

    private static func run(command: [String]) throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = command
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr
        try process.run()
        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        let errorData = stderr.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let detail = String(data: errorData, encoding: .utf8) ?? ""
            throw DisplayStreamerError.captureFailed(
                command: command.first ?? "capture",
                detail: detail.trimmingCharacters(in: .whitespacesAndNewlines)
            )
        }
        return data
    }
}

enum DisplayStreamerError: Error, CustomStringConvertible {
    case noCaptureBackend
    case emptyCapture
    case captureFailed(command: String, detail: String)
    case invalidRegion

    var description: String {
        switch self {
        case .noCaptureBackend:
            return "kein Capture-Backend (grim/ffmpeg fehlt)"
        case .emptyCapture:
            return "Capture lieferte keine Daten"
        case let .captureFailed(command, detail):
            return detail.isEmpty ? "\(command) fehlgeschlagen" : "\(command): \(detail)"
        case .invalidRegion:
            return "Keine gültige Aufnahme-Region"
        }
    }
}
