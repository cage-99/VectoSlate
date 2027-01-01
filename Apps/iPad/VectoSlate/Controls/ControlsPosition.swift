import SwiftUI

enum ControlsPosition: String, CaseIterable, Identifiable {
    case top = "Top"
    case bottom = "Bottom"
    case left = "Left"
    case right = "Right"

    var id: String { rawValue }

    /// Shown in the deck picker; the raw value stays stable for storage.
    @MainActor
    var localizedTitle: String {
        switch self {
        case .top:
            return L("Deck at top")
        case .bottom:
            return L("Deck at bottom")
        case .left:
            return L("Deck at left")
        case .right:
            return L("Deck at right")
        }
    }

    var symbolName: String {
        switch self {
        case .top:
            return "rectangle.topthird.inset.filled"
        case .bottom:
            return "rectangle.bottomthird.inset.filled"
        case .left:
            return "rectangle.triangleleft.inset.filled"
        case .right:
            return "rectangle.triangleright.inset.filled"
        }
    }

    var alignment: Alignment {
        switch self {
        case .top:
            return .top
        case .bottom:
            return .bottom
        case .left:
            return .leading
        case .right:
            return .trailing
        }
    }
}
