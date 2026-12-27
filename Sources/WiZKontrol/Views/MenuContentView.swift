import SwiftUI
import AppKit
import WiZKontrolCore

struct MenuContentView: View {
    @ObservedObject var store: LightStore
    let checkForUpdates: () -> Void
    let openDetails: () -> Void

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
                ScenePresetsView(store: store, compact: true, onEdit: openDetails)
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
            .readableProminentButton()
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
                Button(action: checkForUpdates) {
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
                    .foregroundStyle(.primary)
            }
        }
        .padding(16)
        .frame(width: 350)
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
            .accessibilityLabel(L("Ampulleri yeniden tara", store.language))
            .buttonStyle(.borderless)
            .help(L("Ampulleri yeniden tara", store.language))
            .disabled(store.isScanning)
        }
        .padding(10)
        .homeGlass(cornerRadius: 16)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "lightbulb.2")
                .accessibilityHidden(true)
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

}

struct QuickLightRow: View {
    let light: SmartLight
    @ObservedObject var store: LightStore

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "lightbulb.max.fill")
                .accessibilityHidden(true)
                .foregroundStyle(light.isOn ? .orange : .secondary)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(light.name).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                Text(light.ipAddress ?? light.model).font(.system(size: 9, weight: .medium)).foregroundStyle(.tertiary)
            }
            Spacer()
            Toggle(light.name, isOn: Binding(get: { light.isOn }, set: { store.setPower(light, isOn: $0) }))
                .labelsHidden().toggleStyle(.switch).controlSize(.mini)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .homeGlass(cornerRadius: 10)
    }
}
