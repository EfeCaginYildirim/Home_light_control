import Foundation

/// A user-made preset, saved on this Mac and applied to every light at once.
public struct CustomPreset: Identifiable, Codable, Equatable, Sendable {
    public enum Light: Codable, Equatable, Sendable {
        case white(kelvin: Int)
        case color(red: Int, green: Int, blue: Int)
    }

    public static let kelvinRange = 2200...6500
    /// A preset applies to every light, so it uses the narrowest provider range.
    public static let brightnessRange = LightProvider.wiz.brightnessRange

    public let id: UUID
    public var name: String
    public var light: Light
    /// Brightness in percent.
    public var brightness: Int

    public init(id: UUID = UUID(), name: String, light: Light, brightness: Int) {
        self.id = id
        self.name = name
        self.light = light
        self.brightness = brightness
    }

    public var hasValidName: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Trimmed name and values limited to what the bulbs accept.
    var normalized: CustomPreset {
        func clamp(_ value: Int, _ range: ClosedRange<Int>) -> Int {
            min(max(value, range.lowerBound), range.upperBound)
        }
        var copy = self
        copy.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.brightness = clamp(brightness, Self.brightnessRange)
        switch light {
        case .white(let kelvin):
            copy.light = .white(kelvin: clamp(kelvin, Self.kelvinRange))
        case .color(let red, let green, let blue):
            copy.light = .color(red: clamp(red, 0...255), green: clamp(green, 0...255), blue: clamp(blue, 0...255))
        }
        return copy
    }
}
