import Foundation

/// Texts for a light's state, on screen and for VoiceOver.
public extension SmartLight {
    /// Explains that it isn't known whether the light is on; nil when it is known.
    func unknownPowerText(_ language: AppLanguage) -> String? {
        knownState.contains(.power) ? nil : L("Durum bilinmiyor", language)
    }

    var brightnessText: String {
        knownState.contains(.brightness) ? "\(Int(brightness.rounded()))%" : "—"
    }

    var temperatureText: String {
        knownState.contains(.temperature) ? "\(Int(temperature.rounded()))K" : "—"
    }

    func spokenBrightness(_ language: AppLanguage) -> String {
        knownState.contains(.brightness) ? brightnessText : L("bilinmiyor", language)
    }

    func spokenTemperature(_ language: AppLanguage) -> String {
        knownState.contains(.temperature) ? "\(Int(temperature.rounded())) K" : L("bilinmiyor", language)
    }
}
