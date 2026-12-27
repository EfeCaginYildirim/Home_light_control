import SwiftUI
import AppKit

struct HomeGlassModifier: ViewModifier {
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        content
            .background {
                shape
                    .fill(.regularMaterial)
                    .overlay {
                        shape.fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.10), Color.white.opacity(0.025)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    }
            }
            .overlay {
                shape.strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8)
            }
    }
}

/// Prominent button that stays readable with the Graphite accent color, whose
/// mid gray gives the white label too little contrast (about 3.4:1).
struct ReadableProminentButtonModifier: ViewModifier {
    @State private var tint = Self.currentTint

    func body(content: Content) -> some View {
        content
            .buttonStyle(.borderedProminent)
            .tint(tint)
            .onReceive(NotificationCenter.default.publisher(for: NSColor.systemColorsDidChangeNotification)
                .receive(on: RunLoop.main)) { _ in
                tint = Self.currentTint
            }
    }

    /// Dark gray for a colorless accent; nil keeps the system accent.
    private static var currentTint: Color? {
        guard let accent = NSColor.controlAccentColor.usingColorSpace(.sRGB),
              accent.saturationComponent < 0.1 else { return nil }
        return Color(white: 0.36)
    }
}

extension View {
    func readableProminentButton() -> some View {
        modifier(ReadableProminentButtonModifier())
    }

    func homeGlass(cornerRadius: CGFloat = 14) -> some View {
        modifier(HomeGlassModifier(cornerRadius: cornerRadius))
    }
}
