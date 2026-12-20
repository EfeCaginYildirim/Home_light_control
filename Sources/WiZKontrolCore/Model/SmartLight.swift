import Foundation

public enum LightProvider: String, Codable, Sendable {
    case wiz
    case homeAssistant
}

public struct SmartLight: Identifiable, Sendable {
    public let id: String
    public let provider: LightProvider
    public let nativeID: String
    public let ipAddress: String?
    public let model: String
    public var name: String
    public var isOn: Bool
    public var brightness: Double
    public var red: Int
    public var green: Int
    public var blue: Int
    public var temperature: Double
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
        supportsColorTemperature: Bool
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
    }
}
