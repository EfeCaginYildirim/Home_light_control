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

/// Prominent button that stays readable with the Graphite accent color. The
/// system style loses its label there: white on mid gray at best, and no visible
/// label at all on the popover's vibrant material. Other accents keep the system style.
struct ReadableProminentButtonModifier: ViewModifier {
    @State private var isGraphite = Self.accentIsGraphite

    func body(content: Content) -> some View {
        Group {
            if isGraphite {
                content.buttonStyle(GraphiteProminentButtonStyle())
            } else {
                content.buttonStyle(.borderedProminent)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSColor.systemColorsDidChangeNotification)
            .receive(on: RunLoop.main)) { _ in
            isGraphite = Self.accentIsGraphite
        }
    }

    private static var accentIsGraphite: Bool {
        guard let accent = NSColor.controlAccentColor.usingColorSpace(.sRGB) else { return false }
        return accent.saturationComponent < 0.1
    }
}

/// Draws its own opaque background and label, so neither depends on the accent
/// color or on the material behind the button.
private struct GraphiteProminentButtonStyle: ButtonStyle {
    @Environment(\.controlSize) private var controlSize
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        configuration.label
            .foregroundStyle(Color.white)
            .lineLimit(1)
            .padding(.horizontal, controlSize == .small ? 8 : 10)
            .padding(.vertical, controlSize == .small ? 4 : 3)
            .background(shape.fill(Color(white: configuration.isPressed ? 0.28 : 0.38)))
            .overlay(shape.strokeBorder(Color.white.opacity(0.22), lineWidth: 0.8))
            .contentShape(shape)
            .opacity(isEnabled ? 1 : 0.5)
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
