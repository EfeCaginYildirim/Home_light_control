import SwiftUI
import WiZKontrolCore

/// Built-in scenes, the user's own presets and a button to add one.
struct ScenePresetsView: View {
    @ObservedObject var store: LightStore
    let compact: Bool
    /// Called after the store's draft is set, so the popover can open the
    /// window that shows the editor.
    var onEdit: () -> Void = {}

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: compact ? 8 : 9), count: compact ? 3 : 4)
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: compact ? 8 : 9) {
            ForEach(ScenePreset.allCases) { scene in
                Button { store.scene(scene) } label: {
                    tile { Text(title(for: scene)) }
                }
                .buttonStyle(.plain)
                // Read the scene name, not the decorative symbol.
                .accessibilityLabel(scene.title(store.language))
            }
            ForEach(store.customPresets) { preset in
                Button { store.apply(preset) } label: {
                    tile {
                        HStack(spacing: 5) {
                            Circle().fill(swatch(for: preset)).frame(width: 8, height: 8)
                            Text(preset.name).truncationMode(.tail)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(preset.name)
                .help(preset.name)
                .contextMenu {
                    Button(L("Preseti düzenle", store.language)) { edit(preset) }
                    Button(L("Sil", store.language), role: .destructive) { store.deletePreset(preset.id) }
                }
                .overlay(alignment: .trailing) {
                    if !compact {
                        Button { edit(preset) } label: {
                            Image(systemName: "pencil")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .padding(8)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(L("Preseti düzenle", store.language))
                        .accessibilityLabel("\(L("Preseti düzenle", store.language)): \(preset.name)")
                    }
                }
            }
            Button { edit(store.newPresetDraft()) } label: {
                tile { Label(L("Preset ekle", store.language), systemImage: "plus") }
            }
            .buttonStyle(.plain)
        }
    }

    private func edit(_ preset: CustomPreset) {
        store.presetDraft = preset
        onEdit()
    }

    private func tile<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .font(.system(size: compact ? 10 : 12, weight: .semibold))
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .padding(.vertical, compact ? 7 : 10)
            // Leaves room for the edit button in the main window.
            .padding(.horizontal, compact ? 7 : 24)
            .homeGlass(cornerRadius: 9)
            .contentShape(Rectangle())
    }

    private func swatch(for preset: CustomPreset) -> Color {
        switch preset.light {
        case .color(let red, let green, let blue):
            return Color(red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255)
        case .white(let kelvin):
            // Warm orange to cool blue-white, only a visual hint.
            let range = CustomPreset.kelvinRange
            let cool = Double(kelvin - range.lowerBound) / Double(range.upperBound - range.lowerBound)
            return Color(red: 1 - 0.2 * cool, green: 0.7 + 0.2 * cool, blue: 0.35 + 0.65 * cool)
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
