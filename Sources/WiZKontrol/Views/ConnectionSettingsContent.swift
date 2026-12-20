import SwiftUI
import WiZKontrolCore

struct ConnectionSettingsContent: View {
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
                    if store.homeAssistantURLIsInsecure {
                        Label(L("http bağlantısında erişim belirteci şifrelenmeden gönderilir. Mümkünse https kullan.", store.language),
                              systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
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
                    Button {
                        if let url = SigningKeyFilePicker.chooseFile(language: store.language) {
                            store.importSigningKey(from: url)
                        }
                    } label: {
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
