import AppKit
import SwiftUI

/// The icon macOS shows in the menu bar for Protection Override: the custom symbol
/// "autonomous-control" from AXVisualSupportAgent. Falls back to an SF Symbol if it moves.
struct MenuBarGlyph: View {
    private static let image: NSImage? = {
        let agent = "/System/Library/PrivateFrameworks/UniversalAccess.framework/Versions/A/Resources/AXVisualSupportAgent.app"
        let image = Bundle(path: agent)?.image(forResource: "autonomous-control")
        image?.isTemplate = true
        return image
    }()

    var body: some View {
        if let image = Self.image {
            Image(nsImage: image)
                .resizable()
                .scaledToFit()
                .accessibilityLabel("Protection Override menu bar icon")
        } else {
            Image(systemName: "menubar.rectangle")
                .resizable()
                .scaledToFit()
        }
    }
}
