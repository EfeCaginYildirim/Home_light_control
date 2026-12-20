import Foundation

enum LightProvider: String, Codable {
    case wiz
    case homeAssistant
}

struct SmartLight: Identifiable {
    let id: String
    let provider: LightProvider
    let nativeID: String
    let ipAddress: String?
    let model: String
    var name: String
    var isOn: Bool
    var brightness: Double
    var red: Int
    var green: Int
    var blue: Int
    var temperature: Double
    var supportsBrightness: Bool
    var supportsColor: Bool
    var supportsColorTemperature: Bool
}
