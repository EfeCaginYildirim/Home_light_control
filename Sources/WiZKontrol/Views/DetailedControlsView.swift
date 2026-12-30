import SwiftUI
import AppKit
import WiZKontrolCore

struct DetailedControlsView: View {
    @ObservedObject var store: LightStore
    let checkForUpdates: () -> Void
    private let columns = [GridItem(.adaptive(minimum: 320), spacing: 14)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 12) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L("Ampul kontrolleri", store.language))
                            .font(.system(size: 20, weight: .bold))
                        Text(store.lights.isEmpty ? L("Akıllı ışıklar", store.language) : LF("ampul bağlı sayısı %d", store.language, store.lights.count))
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 10)
                    Button { store.scan() } label: { Label(L("Yeniden tara", store.language), systemImage: "arrow.clockwise") }
                        .disabled(store.isScanning)
                    Button(action: checkForUpdates) {
                        Label(L("Güncellemeleri denetle", store.language), systemImage: "arrow.down.circle")
                    }
                    .buttonStyle(.bordered)
                }
                .padding(12)
                .homeGlass(cornerRadius: 18)

                if store.isScanning && store.lights.isEmpty {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text(L("ampul aranıyor", store.language))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 220)
                } else if store.lights.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "lightbulb.2").accessibilityHidden(true).font(.system(size: 30)).foregroundStyle(.secondary)
                        Text(L("Ampul bulunamadı", store.language)).font(.system(size: 15, weight: .semibold))
                        Text(L("Mac'in ve WiZ ampullerinin aynı Wi-Fi ağına bağlı olduğundan emin ol.", store.language))
                            .font(.system(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        Button(L("Yeniden tara", store.language)) { store.scan() }
                            .readableProminentButton().disabled(store.isScanning)
                    }
                    .frame(maxWidth: .infinity, minHeight: 220)
                } else {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
                        ForEach(store.lights) { light in LightCard(light: light, store: store) }
                    }
                    ScenePresetsView(store: store, compact: false)
                    HStack {
                        Button {
                            store.setAllPower(!store.lights.contains(where: \.isOn))
                        } label: {
                            Label(store.lights.contains(where: \.isOn) ? L("Tümünü kapat", store.language) : L("Tümünü aç", store.language),
                                  systemImage: store.lights.contains(where: \.isOn) ? "power" : "lightbulb.fill")
                        }
                        .buttonStyle(.bordered)
                        Spacer()
                        Text(L("Renk, parlaklık ve beyaz tonu her ampul kartından ayarlanır.", store.language))
                            .font(.system(size: 11)).foregroundStyle(.tertiary)
                    }
                }

                if let message = store.statusMessage {
                    Label(message, systemImage: store.statusIsError ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(store.statusIsError ? Color.orange : Color.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                GroupBox(L("Ayarlar", store.language)) {
                    ConnectionSettingsContent(store: store)
                        .frame(maxWidth: 580, alignment: .leading)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minWidth: 760, minHeight: 650)
        .sheet(item: $store.presetDraft) { PresetEditorView(store: store, preset: $0) }
    }
}

struct LightCard: View {
    let light: SmartLight
    @ObservedObject var store: LightStore
    @State private var isEditingName = false
    @State private var nameDraft = ""

    private var lightColor: Color {
        Color(red: Double(light.red) / 255, green: Double(light.green) / 255, blue: Double(light.blue) / 255)
    }

    private var brightnessRange: ClosedRange<Double> {
        let range = light.provider.brightnessRange
        return Double(range.lowerBound)...Double(range.upperBound)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10).fill(light.isOn ? lightColor.opacity(0.18) : Color.gray.opacity(0.1))
                    Image(systemName: "lightbulb.max.fill")
                        .accessibilityHidden(true)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(light.isOn ? lightColor : Color.gray.opacity(0.7))
                }
                .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        if isEditingName {
                            TextField(L("Ampul adı", store.language), text: $nameDraft)
                                .font(.system(size: 12, weight: .semibold)).textFieldStyle(.roundedBorder).onSubmit(saveName)
                            Button(action: saveName) { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                                .buttonStyle(.plain).help(L("Ampul adını kaydet", store.language))
                                .accessibilityLabel(L("Ampul adını kaydet", store.language))
                            Button { nameDraft = light.name; isEditingName = false } label: {
                                Image(systemName: "xmark.circle").foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain).help(L("Vazgeç", store.language))
                            .accessibilityLabel(L("Vazgeç", store.language))
                        } else {
                            Text(light.name).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                            Button { nameDraft = light.name; isEditingName = true } label: {
                                Image(systemName: "pencil").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain).help(L("Ampul adını düzenle — bu Mac'te WiZ Kontrol için kaydedilir", store.language))
                            .accessibilityLabel(L("Ampul adını düzenle", store.language))
                        }
                    }
                    if let unknown = light.unknownPowerText(store.language) {
                        Text(unknown).font(.system(size: 9, weight: .medium)).foregroundStyle(.secondary)
                    }
                    Text(light.ipAddress.map { "\($0)  ·  \(light.model)" } ?? light.model)
                        .font(.system(size: 9, weight: .medium)).foregroundStyle(.tertiary).lineLimit(1)
                }
                Spacer(minLength: 4)
                PowerControl(light: light, store: store)
            }

            if light.supportsBrightness {
                HStack(spacing: 8) {
                    Image(systemName: "sun.min").accessibilityHidden(true).font(.system(size: 10)).foregroundStyle(.secondary)
                    Slider(value: Binding(get: { light.brightness }, set: { store.setBrightness(light, value: $0, commit: false) }), in: brightnessRange,
                           onEditingChanged: { editing in if !editing { store.setBrightness(light, value: light.brightness, commit: true) } })
                        .accessibilityLabel(L("Parlaklık", store.language))
                        .accessibilityValue(light.spokenBrightness(store.language))
                        .opacity(light.knownState.contains(.brightness) ? 1 : 0.4)
                    Text(light.brightnessText)
                        .accessibilityHidden(true)
                        .font(.system(size: 10, weight: .semibold).monospacedDigit()).foregroundStyle(.secondary).frame(width: 32, alignment: .trailing)
                }
            }

            if light.supportsColorTemperature {
                HStack(spacing: 8) {
                    Image(systemName: "thermometer.medium").accessibilityHidden(true).font(.system(size: 10)).foregroundStyle(.secondary)
                    Slider(value: Binding(get: { light.temperature }, set: { store.setTemperature(light, value: $0, commit: false) }), in: 2200...6500,
                           onEditingChanged: { editing in if !editing { store.setTemperature(light, value: light.temperature, commit: true) } })
                        .accessibilityLabel(L("Beyaz tonu", store.language))
                        .accessibilityValue(light.spokenTemperature(store.language))
                        .opacity(light.knownState.contains(.temperature) ? 1 : 0.4)
                    Text(light.temperatureText)
                        .accessibilityHidden(true)
                        .font(.system(size: 10, weight: .semibold).monospacedDigit()).foregroundStyle(.secondary).frame(width: 42, alignment: .trailing)
                }
            }

            if light.supportsColor {
                HStack {
                    Label(L("Renk", store.language), systemImage: "circle.lefthalf.filled")
                        .font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
                    Spacer()
                    if !light.knownState.contains(.color) {
                        Text("—").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                            .accessibilityLabel("\(L("Renk", store.language)): \(L("bilinmiyor", store.language))")
                    }
                    ColorPicker(L("Renk seç", store.language), selection: Binding(get: { lightColor }, set: { color in
                        let converted = NSColor(color).usingColorSpace(.deviceRGB) ?? .white
                        store.setColor(light, red: Int(converted.redComponent * 255), green: Int(converted.greenComponent * 255), blue: Int(converted.blueComponent * 255))
                    }), supportsOpacity: false)
                    .labelsHidden().frame(width: 28, height: 20).help(L("Ampul rengini seç", store.language))
                }
            }
        }
        .padding(11)
        .homeGlass(cornerRadius: 13)
        .overlay(RoundedRectangle(cornerRadius: 13).stroke(Color.primary.opacity(0.045), lineWidth: 1))
        .opacity(light.isOn ? 1 : 0.72)
    }

    private func saveName() {
        store.rename(light.id, to: nameDraft)
        // The store reports an empty name; keep the field open so it can be fixed.
        if !nameDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            isEditingName = false
        }
    }
}
