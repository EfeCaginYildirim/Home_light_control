import Foundation

/// Built-in lighting scenes applied to every light at once.
public enum ScenePreset: String, CaseIterable, Identifiable, Sendable {
    // Raw values are the translation keys.
    case relax = "Rahatla"
    case focus = "Odak"
    case night = "Gece"

    public var id: String { rawValue }

    /// White color temperature in Kelvin.
    public var kelvin: Int {
        switch self {
        case .relax: 2700
        case .focus: 5000
        case .night: 2400
        }
    }

    /// Brightness in percent.
    public var brightness: Int {
        switch self {
        case .relax: 55
        case .focus: 100
        case .night: 12
        }
    }

    public func title(_ language: AppLanguage) -> String { L(rawValue, language) }
}
