import SwiftUI
import AppKit
import Sparkle

struct MenuContentView: View {
    @ObservedObject var store: LightStore
    let updaterController: SPUStandardUpdaterController
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            header
            Divider()
            if store.isScanning && store.lights.isEmpty {
                VStack(spacing: 10) {
                    ProgressView()
                    Text("WiZ ampulleri aranıyor…")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 140)
            } else if store.lights.isEmpty {
                emptyState
            } else {
                VStack(spacing: 9) {
                    ForEach(store.lights) { light in
                        QuickLightRow(light: light, store: store)
                    }
                }
                .padding(.vertical, 1)
                HStack(spacing: 8) {
                    ScenePresetsView(store: store, compact: true)
                }
                HStack {
                    Button {
                        store.setAllPower(store.lights.contains(where: \.isOn) == false)
                    } label: {
                        Label(store.lights.contains(where: \.isOn) ? "Tümünü kapat" : "Tümünü aç",
                              systemImage: store.lights.contains(where: \.isOn) ? "power" : "lightbulb.fill")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Text("\(store.lights.count) ampul")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.tertiary)
                }
                Button {
                    openWindow(id: "details")
                } label: {
                    Label("Renk ve ayrıntılı kontroller", systemImage: "slider.horizontal.3")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }

            if let message = store.statusMessage {
                Label(message, systemImage: store.statusIsError ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(store.statusIsError ? Color.orange : Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()
            HStack {
                Label("WiZ Kontrol", systemImage: "info.circle")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    updaterController.checkForUpdates(nil)
                } label: {
                    Label("Güncellemeleri denetle", systemImage: "arrow.down.circle")
                        .font(.system(size: 10, weight: .semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            DisclosureGroup(isExpanded: $store.isShowingSettings) {
                ConnectionSettingsContent(store: store)
            } label: {
                Label("Bağlantı ayarları", systemImage: "lock.shield")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(width: 350)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var header: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 11).fill(Color.orange.opacity(0.13))
                Image(systemName: "lightbulb.max.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.orange)
            }
            .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text("WiZ Kontrol").font(.system(size: 14, weight: .bold))
                Text(store.lights.isEmpty ? "Yerel ağ bağlantısı" : "\(store.lights.count) ampul bağlı")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button { store.scan() } label: {
                if store.isScanning { ProgressView().controlSize(.small) }
                else { Image(systemName: "arrow.clockwise") }
            }
            .buttonStyle(.borderless)
            .help("Ampulleri yeniden tara")
            .disabled(store.isScanning)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 11) {
            Image(systemName: "wifi.slash")
                .font(.system(size: 25, weight: .regular))
                .foregroundStyle(Color.secondary.opacity(0.65))
            Text("Ampul bulunamadı")
                .font(.system(size: 13, weight: .semibold))
            Text("Mac'in ve WiZ ampullerinin aynı Wi-Fi ağına bağlı olduğundan emin ol.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 250)
            Button("Yeniden tara") { store.scan() }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(store.isScanning)
        }
        .frame(maxWidth: .infinity, minHeight: 210)
    }

}

struct DetailedControlsView: View {
    @ObservedObject var store: LightStore
    let updaterController: SPUStandardUpdaterController

    private let columns = [GridItem(.adaptive(minimum: 320), spacing: 14)]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12).fill(Color.orange.opacity(0.13))
                    Image(systemName: "lightbulb.max.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(.orange)
                }
                .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Ampul kontrolleri")
                        .font(.system(size: 20, weight: .bold))
                    Text(store.lights.isEmpty ? "WiZ ampulleri yerel ağda ara" : "\(store.lights.count) ampul bağlı")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button { store.scan() } label: {
                    Label("Yeniden tara", systemImage: "arrow.clockwise")
                }
                .disabled(store.isScanning)
                Button {
                    updaterController.checkForUpdates(nil)
                } label: {
                    Label("Güncellemeleri denetle", systemImage: "arrow.down.circle")
                }
                .buttonStyle(.bordered)
            }

            if store.isScanning && store.lights.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("WiZ ampulleri aranıyor…")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 300)
            } else if store.lights.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "wifi.slash")
                        .font(.system(size: 30))
                        .foregroundStyle(.secondary)
                    Text("Ampul bulunamadı")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Mac'in ve WiZ ampullerinin aynı Wi-Fi ağına bağlı olduğundan emin ol.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Yeniden tara") { store.scan() }
                        .buttonStyle(.borderedProminent)
                        .disabled(store.isScanning)
                }
                .frame(maxWidth: .infinity, minHeight: 300)
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
                        ForEach(store.lights) { light in
                            LightCard(light: light, store: store)
                        }
                    }
                    .padding(.vertical, 2)
                }

                HStack(spacing: 9) {
                    ScenePresetsView(store: store, compact: false)
                }

                HStack {
                    Button {
                        store.setAllPower(store.lights.contains(where: \.isOn) == false)
                    } label: {
                        Label(store.lights.contains(where: \.isOn) ? "Tümünü kapat" : "Tümünü aç",
                              systemImage: store.lights.contains(where: \.isOn) ? "power" : "lightbulb.fill")
                    }
                    .buttonStyle(.bordered)
                    Spacer()
                    Text("Renk, parlaklık ve beyaz tonu her ampul kartından ayarlanır.")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                }
            }

            if let message = store.statusMessage {
                Label(message, systemImage: store.statusIsError ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(store.statusIsError ? Color.orange : Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()
            GroupBox("Bağlantı ayarları") {
                ConnectionSettingsContent(store: store)
                    .frame(maxWidth: 520, alignment: .leading)
            }
        }
        .padding(24)
        .frame(minWidth: 720, minHeight: 600)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

private struct ConnectionSettingsContent: View {
    @ObservedObject var store: LightStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Bu uyarı, WiZ evinin doğrulanmış yerel komut istediğini gösterir. WiZ uygulamasında Settings → Current Home → Integrations → Local integrations bölümünden bağlantı oluştur; bağlantıyı tarayıcıda açıp JSON dosyasını indir.")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button { store.importSigningKeyFile() } label: {
                Label("WiZ JSON dosyasını içe aktar", systemImage: "square.and.arrow.down")
                    .font(.system(size: 10, weight: .semibold))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            Text("Dışa aktarım bağlantısı 15 dakika geçerli. Anahtar bu Mac'in Anahtar Zinciri'nde saklanır. WiZ uygulamasındaki Settings → Current Home → Security alanında yerel iletişim açık olmalı.")
                .font(.system(size: 9))
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Anahtarı elle eklemek istersen:")
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.secondary)
            SecureField("32 karakterlik anahtar", text: $store.signingKeyDraft)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 11, design: .monospaced))
                .autocorrectionDisabled()
            Button("Anahtarı güvenle kaydet") { store.saveSigningKey() }
                .font(.system(size: 10, weight: .semibold))
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
        .padding(.top, 8)
    }
}

private struct QuickLightRow: View {
    let light: WizDiscoveredLight
    @ObservedObject var store: LightStore

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "lightbulb.max.fill")
                .foregroundStyle(light.isOn ? .orange : .secondary)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(light.name)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                Text(light.ipAddress)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.tertiary)
            }
            Spacer()
            Toggle("", isOn: Binding(get: { light.isOn }, set: { store.setPower(light, isOn: $0) }))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
    }
}

private struct ScenePresetsView: View {
    @ObservedObject var store: LightStore
    let compact: Bool

    var body: some View {
        ForEach(["Rahatla", "Odak", "Gece"], id: \.self) { scene in
            Button { store.scene(scene) } label: {
                Text(title(for: scene))
                    .font(.system(size: compact ? 10 : 12, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, compact ? 7 : 10)
                    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 9))
            }
            .buttonStyle(.plain)
        }
    }

    private func title(for scene: String) -> String {
        switch scene {
        case "Rahatla": return "☀︎  Rahatla"
        case "Odak": return "◉  Odak"
        default: return "☾  Gece"
        }
    }
}

private struct LightCard: View {
    let light: WizDiscoveredLight
    @ObservedObject var store: LightStore
    @State private var isEditingName = false
    @State private var nameDraft = ""

    private var lightColor: Color {
        Color(red: Double(light.red) / 255, green: Double(light.green) / 255, blue: Double(light.blue) / 255)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10).fill(light.isOn ? lightColor.opacity(0.18) : Color.gray.opacity(0.1))
                    Image(systemName: "lightbulb.max.fill")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(light.isOn ? lightColor : Color.gray.opacity(0.7))
                }
                .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        if isEditingName {
                            TextField("Ampul adı", text: $nameDraft)
                                .font(.system(size: 12, weight: .semibold))
                                .textFieldStyle(.roundedBorder)
                                .onSubmit(saveName)
                            Button(action: saveName) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                            }
                            .buttonStyle(.plain)
                            .help("Ampul adını kaydet")
                            Button {
                                nameDraft = light.name
                                isEditingName = false
                            } label: {
                                Image(systemName: "xmark.circle")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("Vazgeç")
                        } else {
                            Text(light.name)
                                .font(.system(size: 12, weight: .semibold))
                                .lineLimit(1)
                            Button {
                                nameDraft = light.name
                                isEditingName = true
                            } label: {
                                Image(systemName: "pencil")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("Ampul adını düzenle — bu Mac'te WiZ Kontrol için kaydedilir")
                        }
                    }
                    Text("\(light.ipAddress)  ·  \(light.model)")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Toggle("", isOn: Binding(get: { light.isOn }, set: { store.setPower(light, isOn: $0) }))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
            }
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "sun.min").font(.system(size: 10)).foregroundStyle(.secondary)
                    Slider(value: Binding(
                        get: { light.brightness },
                        set: { store.setBrightness(light, value: $0, commit: false) }
                    ), in: 1...100, onEditingChanged: { editing in
                        if !editing { store.setBrightness(light, value: light.brightness, commit: true) }
                    })
                    Text("\(Int(light.brightness.rounded()))%")
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 32, alignment: .trailing)
                }
                HStack(spacing: 8) {
                    Image(systemName: "thermometer.medium").font(.system(size: 10)).foregroundStyle(.secondary)
                    Slider(value: Binding(
                        get: { light.temperature },
                        set: { store.setTemperature(light, value: $0, commit: false) }
                    ), in: 2200...6500, onEditingChanged: { editing in
                        if !editing { store.setTemperature(light, value: light.temperature, commit: true) }
                    })
                    Text("\(Int(light.temperature.rounded()))K")
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 42, alignment: .trailing)
                }
            }
            HStack {
                Label("Renk", systemImage: "circle.lefthalf.filled")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                ColorPicker("Renk seç", selection: Binding(get: { lightColor }, set: { color in
                    let converted = NSColor(color).usingColorSpace(.deviceRGB) ?? .white
                    store.setColor(light, red: Int(converted.redComponent * 255), green: Int(converted.greenComponent * 255), blue: Int(converted.blueComponent * 255))
                }), supportsOpacity: false)
                .labelsHidden()
                .frame(width: 28, height: 20)
                .help("Ampul rengini seç")
            }
        }
        .padding(11)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).stroke(Color.primary.opacity(0.045), lineWidth: 1))
        .opacity(light.isOn ? 1 : 0.72)
    }

    private func saveName() {
        let trimmedName = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            store.statusMessage = "Ampul adı boş olamaz."
            store.statusIsError = true
            return
        }
        store.rename(light.id, to: trimmedName)
        isEditingName = false
    }
}
