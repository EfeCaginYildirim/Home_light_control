import Foundation

public enum LightProvider: String, Codable, Sendable {
    case wiz
    case homeAssistant

    /// Brightness in percent that lights accept. WiZ bulbs don't dim below 10%.
    public var brightnessRange: ClosedRange<Int> {
        switch self {
        case .wiz: 10...100
        case .homeAssistant: 1...100
        }
    }

    func limitBrightness(_ value: Double) -> Double {
        min(max(value, Double(brightnessRange.lowerBound)), Double(brightnessRange.upperBound))
    }
}

public struct SmartLight: Identifiable, Sendable {
    /// The parts of a light's state that were read from it or set by a command.
    public struct KnownState: OptionSet, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }

        public static let power = KnownState(rawValue: 1 << 0)
        public static let brightness = KnownState(rawValue: 1 << 1)
        public static let color = KnownState(rawValue: 1 << 2)
        public static let temperature = KnownState(rawValue: 1 << 3)
        public static let all: KnownState = [.power, .brightness, .color, .temperature]
    }

    public let id: String
    public let provider: LightProvider
    public let nativeID: String
    public let ipAddress: String?
    public let model: String
    public var name: String
    // Setting a value makes it known. Until then it is only a placeholder;
    // a light whose power is unknown has isOn == false.
    public var isOn: Bool { didSet { knownState.insert(.power) } }
    public var brightness: Double { didSet { knownState.insert(.brightness) } }
    public var red: Int { didSet { knownState.insert(.color) } }
    public var green: Int { didSet { knownState.insert(.color) } }
    public var blue: Int { didSet { knownState.insert(.color) } }
    public var temperature: Double { didSet { knownState.insert(.temperature) } }
    public private(set) var knownState: KnownState
    public var supportsBrightness: Bool
    public var supportsColor: Bool
    public var supportsColorTemperature: Bool

    public init(
        id: String,
        provider: LightProvider,
        nativeID: String,
        ipAddress: String?,
        model: String,
        name: String,
        isOn: Bool,
        brightness: Double,
        red: Int,
        green: Int,
        blue: Int,
        temperature: Double,
        supportsBrightness: Bool,
        supportsColor: Bool,
        supportsColorTemperature: Bool,
        knownState: KnownState = .all
    ) {
        self.id = id
        self.provider = provider
        self.nativeID = nativeID
        self.ipAddress = ipAddress
        self.model = model
        self.name = name
        self.isOn = isOn
        self.brightness = brightness
        self.red = red
        self.green = green
        self.blue = blue
        self.temperature = temperature
        self.supportsBrightness = supportsBrightness
        self.supportsColor = supportsColor
        self.supportsColorTemperature = supportsColorTemperature
        self.knownState = knownState
    }

    /// Takes the values this light doesn't know from an earlier state of it.
    mutating func fillUnknown(from earlier: SmartLight) {
        copy(earlier.knownState.subtracting(knownState), from: earlier)
    }

    /// Takes every value that is known in a newer state of this light.
    mutating func update(from newer: SmartLight) {
        copy(newer.knownState, from: newer)
    }

    private mutating func copy(_ values: KnownState, from other: SmartLight) {
        if values.contains(.power) { isOn = other.isOn }
        if values.contains(.brightness) { brightness = other.brightness }
        if values.contains(.color) { (red, green, blue) = (other.red, other.green, other.blue) }
        if values.contains(.temperature) { temperature = other.temperature }
    }
}
