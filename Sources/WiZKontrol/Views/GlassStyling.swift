import SwiftUI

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

extension View {
    func homeGlass(cornerRadius: CGFloat = 14) -> some View {
        modifier(HomeGlassModifier(cornerRadius: cornerRadius))
    }
}
