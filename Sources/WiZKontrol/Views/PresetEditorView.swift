import SwiftUI
import AppKit
import WiZKontrolCore

/// Sheet for creating, changing or deleting a custom preset.
struct PresetEditorView: View {
    @ObservedObject var store: LightStore
    @State private var name: String
    @State private var isColor: Bool
    @State private var kelvin: Double
    @State private var color: Color
    @State private var brightness: Double
    private let id: UUID

    init(store: LightStore, preset: CustomPreset) {
        self.store = store
        id = preset.id
        _name = State(initialValue: preset.name)
        _brightness = State(initialValue: Double(preset.brightness))
        switch preset.light {
        case .white(let kelvin):
            _isColor = State(initialValue: false)
            _kelvin = State(initialValue: Double(kelvin))
            _color = State(initialValue: .orange)
        case .color(let red, let green, let blue):
            _isColor = State(initialValue: true)
            _kelvin = State(initialValue: 3000)
            _color = State(initialValue: Color(red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255))
        }
    }

    private var isExisting: Bool { store.customPresets.contains { $0.id == id } }

    private var preset: CustomPreset {
        let light: CustomPreset.Light
        if isColor {
            let rgb = NSColor(color).usingColorSpace(.deviceRGB) ?? .white
            light = .color(
                red: Int((rgb.redComponent * 255).rounded()),
                green: Int((rgb.greenComponent * 255).rounded()),
                blue: Int((rgb.blueComponent * 255).rounded())
            )
        } else {
            light = .white(kelvin: Int(kelvin.rounded()))
        }
        return CustomPreset(id: id, name: name, light: light, brightness: Int(brightness.rounded()))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(isExisting ? L("Preseti düzenle", store.language) : L("Yeni preset", store.language))
                .font(.system(size: 15, weight: .bold))

            TextField(L("Preset adı", store.language), text: $name)
                .textFieldStyle(.roundedBorder)

            Picker(L("Işık türü", store.language), selection: $isColor) {
                Text(L("Beyaz", store.language)).tag(false)
                Text(L("Renk", store.language)).tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if isColor {
                ColorPicker(L("Renk seç", store.language), selection: $color, supportsOpacity: false)
            } else {
                slider(L("Beyaz tonu", store.language), value: $kelvin, range: CustomPreset.kelvinRange,
                       text: "\(Int(kelvin.rounded())) K")
            }
            slider(L("Parlaklık", store.language), value: $brightness, range: CustomPreset.brightnessRange,
                   text: "\(Int(brightness.rounded()))%")

            HStack {
                if isExisting {
                    Button(L("Sil", store.language), role: .destructive) {
                        store.deletePreset(id)
                        store.presetDraft = nil
                    }
                }
                Spacer()
                Button(L("Vazgeç", store.language)) { store.presetDraft = nil }
                    .keyboardShortcut(.cancelAction)
                Button(L("Kaydet", store.language)) {
                    if store.savePreset(preset) { store.presetDraft = nil }
                }
                .readableProminentButton()
                .keyboardShortcut(.defaultAction)
                .disabled(!preset.hasValidName)
            }
        }
        .padding(20)
        .frame(width: 380)
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Int>, text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(text).monospacedDigit().foregroundStyle(.secondary)
            }
            .font(.system(size: 12))
            .accessibilityHidden(true)
            Slider(value: value, in: Double(range.lowerBound)...Double(range.upperBound))
                .accessibilityLabel(title)
                .accessibilityValue(text)
        }
    }
}
