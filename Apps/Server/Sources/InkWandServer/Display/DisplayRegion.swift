import Foundation

struct DisplayRegion: Equatable, Sendable {
    var x: Int
    var y: Int
    var width: Int
    var height: Int

    var isValid: Bool { width > 0 && height > 0 }

    func grimGeometry() -> String {
        "\(x),\(y) \(width)x\(height)"
    }
}

struct ScaledCapture: Equatable, Sendable {
    var region: DisplayRegion
    var width: Int
    var height: Int
}

enum DisplayScaling {
    /// Scales a source region to fit inside maxWidth/maxHeight while preserving aspect ratio.
    /// Returns integer pixel sizes, never upscales beyond the source region.
    static func fit(region: DisplayRegion, maxWidth: Int, maxHeight: Int) -> ScaledCapture? {
        guard region.width > 0, region.height > 0 else { return nil }
        let maxW = maxWidth > 0 ? maxWidth : region.width
        let maxH = maxHeight > 0 ? maxHeight : region.height

        let scale = min(
            1.0,
            min(Double(maxW) / Double(region.width), Double(maxH) / Double(region.height))
        )
        let width = max(1, Int((Double(region.width) * scale).rounded(.down)))
        let height = max(1, Int((Double(region.height) * scale).rounded(.down)))
        return ScaledCapture(region: region, width: width, height: height)
    }
}

struct DisplayGeometryResponse: Decodable, Equatable, Sendable {
    var x: Int
    var y: Int
    var width: Int
    var height: Int

    var region: DisplayRegion {
        DisplayRegion(x: x, y: y, width: width, height: height)
    }
}
