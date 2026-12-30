import SwiftUI
import WiZKontrolCore

/// A switch, or separate on and off buttons while it isn't known whether the
/// light is on: a switch would have to show one of the two.
struct PowerControl: View {
    let light: SmartLight
    @ObservedObject var store: LightStore

    var body: some View {
        if light.knownState.contains(.power) {
            Toggle(light.name, isOn: Binding(get: { light.isOn }, set: { store.setPower(light, isOn: $0) }))
                .labelsHidden().toggleStyle(.switch).controlSize(.mini)
        } else {
            HStack(spacing: 4) {
                button(L("Aç", store.language), isOn: true)
                button(L("Kapat", store.language), isOn: false)
            }
        }
    }

    private func button(_ title: String, isOn: Bool) -> some View {
        Button(title) { store.setPower(light, isOn: isOn) }
            .buttonStyle(.bordered)
            .controlSize(.mini)
            .accessibilityLabel("\(light.name): \(title)")
    }
}
