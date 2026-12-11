import Foundation

/// How the iPad is used together with the computer.
///
/// `graphicsTablet` is the original behaviour: the iPad is a blank sheet that
/// forwards stylus input to the computer, which draws into Krita.
///
/// `graphicsDisplay` adds a live video feed of the canvas back to the iPad, so the
/// screen under the stylus shows the real pixels the computer renders.
public enum DeviceMode: String, Codable, CaseIterable, Sendable {
    case graphicsTablet = "tablet"
    case graphicsDisplay = "display"

    public var title: String {
        switch self {
        case .graphicsTablet:
            return "Grafiktablet"
        case .graphicsDisplay:
            return "Grafikscreen"
        }
    }
}

/// iPad → computer request that starts, updates or stops the video feed.
public struct DisplayControl: Codable, Equatable, Sendable {
    public enum Action: String, Codable, Sendable {
        case start
        case update
        case stop
    }

    public var action: Action
    /// Upper bound for the streamed frame width in pixels.
    public var maxWidth: Double
    /// Upper bound for the streamed frame height in pixels.
    public var maxHeight: Double
    public var framesPerSecond: Double
    /// JPEG quality in `0...1`.
    public var quality: Double

    public init(
        action: Action,
        maxWidth: Double = 1600,
        maxHeight: Double = 1200,
        framesPerSecond: Double = 15,
        quality: Double = 0.55
    ) {
        self.action = action
        self.maxWidth = maxWidth
        self.maxHeight = maxHeight
        self.framesPerSecond = framesPerSecond
        self.quality = quality
    }

    public static var stopControl: DisplayControl {
        DisplayControl(action: .stop, maxWidth: 0, maxHeight: 0, framesPerSecond: 0, quality: 0)
    }

    private enum CodingKeys: String, CodingKey {
        case action
        case maxWidth
        case maxHeight
        case framesPerSecond
        case quality
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        action = try container.decode(Action.self, forKey: .action)
        maxWidth = try container.decodeIfPresent(Double.self, forKey: .maxWidth) ?? 1600
        maxHeight = try container.decodeIfPresent(Double.self, forKey: .maxHeight) ?? 1200
        framesPerSecond = try container.decodeIfPresent(Double.self, forKey: .framesPerSecond) ?? 15
        quality = try container.decodeIfPresent(Double.self, forKey: .quality) ?? 0.55
    }
}

/// One encoded frame of the computer's canvas, sent to the iPad.
public struct DisplayFrame: Codable, Equatable, Sendable {
    public var sequence: UInt64
    public var width: Double
    public var height: Double
    /// Capture time as seconds since 2001-01-01 (the Foundation reference date).
    public var capturedAt: Double
    public var jpeg: Data

    public init(sequence: UInt64, width: Double, height: Double, capturedAt: Double, jpeg: Data) {
        self.sequence = sequence
        self.width = width
        self.height = height
        self.capturedAt = capturedAt
        self.jpeg = jpeg
    }
}

/// Computer → iPad report about the video feed.
///
/// Sent once when the mode changes and whenever streaming starts or fails, so the
/// iPad can explain *why* nothing arrives instead of showing an empty surface.
public struct DisplayStatus: Codable, Equatable, Sendable {
    public var streaming: Bool
    /// The captured region in screen coordinates.
    public var sourceX: Double
    public var sourceY: Double
    public var sourceWidth: Double
    public var sourceHeight: Double
    public var message: String?

    public init(
        streaming: Bool,
        sourceX: Double = 0,
        sourceY: Double = 0,
        sourceWidth: Double = 0,
        sourceHeight: Double = 0,
        message: String? = nil
    ) {
        self.streaming = streaming
        self.sourceX = sourceX
        self.sourceY = sourceY
        self.sourceWidth = sourceWidth
        self.sourceHeight = sourceHeight
        self.message = message
    }
}
