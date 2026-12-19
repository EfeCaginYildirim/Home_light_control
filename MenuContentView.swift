import SwiftUI
import AppKit
import Sparkle

struct MenuContentView: View {
    @ObservedObject var store: LightStore
    let updaterController: SPUStandardUpdaterController
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            Divider()
            if store.isScanning && store.lights.isEmpty {
                VStack(spacing: 10) {
                    ProgressView()
                    Text(L("ampul aranıyor", store.language))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 125)
            } else if store.lights.isEmpty {
                emptyState
            } else {
                VStack(spacing: 9) {
                    ForEach(store.lights) { light in
                        QuickLightRow(light: light, store: store)
                    }
                }
                .padding(.vertical, 1)
                ScenePresetsView(store: store, compact: true)
                HStack {
                    Button {
                        store.setAllPower(!store.lights.contains(where: \.isOn))
                    } label: {
                        Label(store.lights.contains(where: \.isOn) ? L("Tümünü kapat", store.language) : L("Tümünü aç", store.language),
                              systemImage: store.lights.contains(where: \.isOn) ? "power" : "lightbulb.fill")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Text(LF("%d ampul", store.language, store.lights.count))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.tertiary)
                }
            }

            Button(action: openDetails) {
                Label(L("Renk ve ayrıntılı kontroller", store.language), systemImage: "slider.horizontal.3")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)

            if let message = store.statusMessage {
                Label(message, systemImage: store.statusIsError ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(store.statusIsError ? Color.orange : Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()
            HStack {
                Label(L("Home Light Control", store.language), systemImage: "house.lodge")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Button { updaterController.checkForUpdates(nil) } label: {
                    Label(L("Güncellemeleri denetle", store.language), systemImage: "arrow.down.circle")
                        .font(.system(size: 10, weight: .semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            DisclosureGroup(isExpanded: $store.isShowingSettings) {
                ConnectionSettingsContent(store: store)
            } label: {
                Label(L("Bağlantı ve ayarlar", store.language), systemImage: "slider.horizontal.3")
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
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 38, height: 38)
                .clipShape(RoundedRectangle(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 2) {
                Text(L("Home Light Control", store.language)).font(.system(size: 14, weight: .bold))
                Text(store.lights.isEmpty ? L("Yerel ağ bağlantısı", store.language) : LF("ampul bağlı sayısı %d", store.language, store.lights.count))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button { store.scan() } label: {
                if store.isScanning { ProgressView().controlSize(.small) }
                else { Image(systemName: "arrow.clockwise") }
            }
            .buttonStyle(.borderless)
            .help(L("Ampulleri yeniden tara", store.language))
            .disabled(store.isScanning)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "lightbulb.2")
                .font(.system(size: 25, weight: .regular))
                .foregroundStyle(Color.secondary.opacity(0.65))
            Text(L("Ampul bulunamadı", store.language))
                .font(.system(size: 13, weight: .semibold))
            Text(L("Mac'in ve WiZ ampullerinin aynı Wi-Fi ağına bağlı olduğundan emin ol.", store.language))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 250)
            Button(L("Yeniden tara", store.language)) { store.scan() }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(store.isScanning)
        }
        .frame(maxWidth: .infinity, minHeight: 160)
    }

    private func openDetails() {
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            openWindow(id: "details")
        }
    }
}

struct DetailedControlsView: View {
    @ObservedObject var store: LightStore
    let updaterController: SPUStandardUpdaterController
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
                    Button { updaterController.checkForUpdates(nil) } label: {
                        Label(L("Güncellemeleri denetle", store.language), systemImage: "arrow.down.circle")
                    }
                    .buttonStyle(.bordered)
                }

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
                        Image(systemName: "lightbulb.2").font(.system(size: 30)).foregroundStyle(.secondary)
                        Text(L("Ampul bulunamadı", store.language)).font(.system(size: 15, weight: .semibold))
                        Text(L("Mac'in ve WiZ ampullerinin aynı Wi-Fi ağına bağlı olduğundan emin ol.", store.language))
                            .font(.system(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        Button(L("Yeniden tara", store.language)) { store.scan() }
                            .buttonStyle(.borderedProminent).disabled(store.isScanning)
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
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

private struct ConnectionSettingsContent: View {
    @ObservedObject var store: LightStore

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            GroupBox(L("Genel", store.language)) {
                Picker(L("Uygulama dili", store.language), selection: $store.language) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.displayName).tag(language)
                    }
                }
                .frame(maxWidth: 360, alignment: .leading)
                .padding(.vertical, 5)
            }

            GroupBox(L("Home Assistant bağlantısı", store.language)) {
                VStack(alignment: .leading, spacing: 9) {
                    Text(L("Home Assistant; WiZ, Hue, LIFX, IKEA, Tapo, Yeelight ve desteklediği diğer ışıkları bu uygulamaya bağlayabilir. Önce ampulleri Home Assistant'a ekle.", store.language))
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    TextField(L("Sunucu adresi", store.language), text: $store.homeAssistantURLDraft)
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                    SecureField(L("Erişim belirteci", store.language), text: $store.homeAssistantTokenDraft)
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                    Text(L("Home Assistant profilinde Güvenlik bölümünden uzun ömürlü erişim belirteci oluştur.", store.language))
                        .font(.system(size: 10)).foregroundStyle(.tertiary)
                    HStack {
                        Button { store.connectHomeAssistant() } label: {
                            Label(L("Bağlan ve ışıkları ekle", store.language), systemImage: "link")
                        }
                        .buttonStyle(.borderedProminent)
                        Button(L("Home Assistant bağlantısını kaldır", store.language)) { store.disconnectHomeAssistant() }
                            .buttonStyle(.bordered)
                    }
                }
                .padding(.vertical, 5)
            }

            GroupBox(L("WiZ yerel imza anahtarı", store.language)) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L("Bu uyarı, WiZ evinin doğrulanmış yerel komut istediğini gösterir. WiZ uygulamasında Settings → Current Home → Integrations → Local integrations bölümünden bağlantı oluştur; bağlantıyı tarayıcıda açıp JSON dosyasını indir.", store.language))
                        .font(.system(size: 10)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button { store.importSigningKeyFile() } label: {
                        Label(L("WiZ JSON dosyasını içe aktar", store.language), systemImage: "square.and.arrow.down")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    Text(L("Dışa aktarım bağlantısı 15 dakika geçerli. Anahtar bu Mac'in Anahtar Zinciri'nde saklanır. WiZ uygulamasındaki Settings → Current Home → Security alanında yerel iletişim açık olmalı.", store.language))
                        .font(.system(size: 9)).foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(L("Anahtarı elle eklemek istersen:", store.language))
                        .font(.system(size: 9, weight: .medium)).foregroundStyle(.secondary)
                    SecureField(L("32 karakterlik anahtar", store.language), text: $store.signingKeyDraft)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 11, design: .monospaced))
                        .autocorrectionDisabled()
                    Button(L("Anahtarı güvenle kaydet", store.language)) { store.saveSigningKey() }
                        .font(.system(size: 10, weight: .semibold))
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
                .padding(.vertical, 5)
            }
        }
        .padding(.top, 8)
    }
}

private struct QuickLightRow: View {
    let light: SmartLight
    @ObservedObject var store: LightStore

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "lightbulb.max.fill")
                .foregroundStyle(light.isOn ? .orange : .secondary)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(light.name).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                Text(light.ipAddress ?? light.model).font(.system(size: 9, weight: .medium)).foregroundStyle(.tertiary)
            }
            Spacer()
            Toggle("", isOn: Binding(get: { light.isOn }, set: { store.setPower(light, isOn: $0) }))
                .labelsHidden().toggleStyle(.switch).controlSize(.mini)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
    }
}

private struct ScenePresetsView: View {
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
                        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 9))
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

private struct LightCard: View {
    let light: SmartLight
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
                            TextField(L("Ampul adı", store.language), text: $nameDraft)
                                .font(.system(size: 12, weight: .semibold)).textFieldStyle(.roundedBorder).onSubmit(saveName)
                            Button(action: saveName) { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                                .buttonStyle(.plain).help(L("Ampul adını kaydet", store.language))
                            Button { nameDraft = light.name; isEditingName = false } label: {
                                Image(systemName: "xmark.circle").foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain).help(L("Vazgeç", store.language))
                        } else {
                            Text(light.name).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                            Button { nameDraft = light.name; isEditingName = true } label: {
                                Image(systemName: "pencil").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain).help(L("Ampul adını düzenle — bu Mac'te WiZ Kontrol için kaydedilir", store.language))
                        }
                    }
                    Text(light.ipAddress.map { "\($0)  ·  \(light.model)" } ?? light.model)
                        .font(.system(size: 9, weight: .medium)).foregroundStyle(.tertiary).lineLimit(1)
                }
                Spacer(minLength: 4)
                Toggle("", isOn: Binding(get: { light.isOn }, set: { store.setPower(light, isOn: $0) }))
                    .labelsHidden().toggleStyle(.switch).controlSize(.mini)
            }

            if light.supportsBrightness {
                HStack(spacing: 8) {
                    Image(systemName: "sun.min").font(.system(size: 10)).foregroundStyle(.secondary)
                    Slider(value: Binding(get: { light.brightness }, set: { store.setBrightness(light, value: $0, commit: false) }), in: 1...100,
                           onEditingChanged: { editing in if !editing { store.setBrightness(light, value: light.brightness, commit: true) } })
                    Text("\(Int(light.brightness.rounded()))%")
                        .font(.system(size: 10, weight: .semibold).monospacedDigit()).foregroundStyle(.secondary).frame(width: 32, alignment: .trailing)
                }
            }

            if light.supportsColorTemperature {
                HStack(spacing: 8) {
                    Image(systemName: "thermometer.medium").font(.system(size: 10)).foregroundStyle(.secondary)
                    Slider(value: Binding(get: { light.temperature }, set: { store.setTemperature(light, value: $0, commit: false) }), in: 2200...6500,
                           onEditingChanged: { editing in if !editing { store.setTemperature(light, value: light.temperature, commit: true) } })
                    Text("\(Int(light.temperature.rounded()))K")
                        .font(.system(size: 10, weight: .semibold).monospacedDigit()).foregroundStyle(.secondary).frame(width: 42, alignment: .trailing)
                }
            }

            if light.supportsColor {
                HStack {
                    Label(L("Renk", store.language), systemImage: "circle.lefthalf.filled")
                        .font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
                    Spacer()
                    ColorPicker(L("Renk seç", store.language), selection: Binding(get: { lightColor }, set: { color in
                        let converted = NSColor(color).usingColorSpace(.deviceRGB) ?? .white
                        store.setColor(light, red: Int(converted.redComponent * 255), green: Int(converted.greenComponent * 255), blue: Int(converted.blueComponent * 255))
                    }), supportsOpacity: false)
                    .labelsHidden().frame(width: 28, height: 20).help(L("Ampul rengini seç", store.language))
                }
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
            store.statusMessage = L("Ampul adı boş olamaz.", store.language)
            store.statusIsError = true
            return
        }
        store.rename(light.id, to: trimmedName)
        isEditingName = false
    }
}
