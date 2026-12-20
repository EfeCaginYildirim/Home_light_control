import SwiftUI
import WiZKontrolCore

struct ScenePresetsView: View {
    @ObservedObject var store: LightStore
    let compact: Bool

    var body: some View {
        HStack(spacing: compact ? 8 : 9) {
            ForEach(["Rahatla", "Odak", "Gece"], id: \.self) { scene in
                Button { store.scene(scene) } label: {
                    Text(title(for: scene))
                        .font(.system(size: compact ? 10 : 12, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, compact ? 7 : 10)
                        .padding(.horizontal, 7)
                        .homeGlass(cornerRadius: 9)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func title(for scene: String) -> String {
        switch scene {
        case "Rahatla": return "☀︎  \(L(scene, store.language))"
        case "Odak": return "◉  \(L(scene, store.language))"
        default: return "☾  \(L(scene, store.language))"
        }
    }
}
