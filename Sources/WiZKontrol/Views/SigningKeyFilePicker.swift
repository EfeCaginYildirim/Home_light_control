import AppKit
import UniformTypeIdentifiers
import WiZKontrolCore

/// Presents the open panel for the WiZ local-integration export JSON.
@MainActor
enum SigningKeyFilePicker {
    static func chooseFile(language: AppLanguage) -> URL? {
        let panel = NSOpenPanel()
        panel.title = L("WiZ yerel entegrasyon dosyasını seç", language)
        panel.message = L("WiZ uygulamasından indirilen ev dışa aktarım JSON dosyasını seç.", language)
        panel.allowedContentTypes = [.json]
        panel.allowsOtherFileTypes = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK else { return nil }
        return panel.url
    }
}
