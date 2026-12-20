import SwiftUI
import WiZKontrolCore

struct ScenePresetsView: View {
    @ObservedObject var store: LightStore
    let compact: Bool

    var body: some View {
        HStack(spacing: compact ? 8 : 9) {
            ForEach(ScenePreset.allCases) { scene in
                Button { store.scene(scene) } label: {
                    Text(title(for: scene))
                        .font(.system(size: compact ? 10 : 12, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, compact ? 7 : 10)
                        .padding(.horizontal, 7)
                        .homeGlass(cornerRadius: 9)
                }
                .buttonStyle(.plain)
                // Read the scene name, not the decorative symbol.
                .accessibilityLabel(scene.title(store.language))
            }
        }
    }

    private func title(for scene: ScenePreset) -> String {
        let symbol: String
        switch scene {
        case .relax: symbol = "☀︎"
        case .focus: symbol = "◉"
        case .night: symbol = "☾"
        }
        return "\(symbol)  \(scene.title(store.language))"
    }
}
