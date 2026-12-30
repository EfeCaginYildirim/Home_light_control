import Foundation

typealias LightChange = (inout SmartLight) -> Void

/// What the store knows about one light: its confirmed state, plus the commands
/// and slider movement that are newer than that state.
struct LightRecord {
    private struct SentCommand {
        let generation: Int
        let change: LightChange
        var succeeded = false
        /// Succeeded before the running scan started, so the scan's reading is newer.
        var predatesScan = false
    }

    /// Last state the light is known to be in, from a scan or successful commands.
    private(set) var confirmed: SmartLight
    /// Commands in the order they were sent. A successful one stays here while a
    /// scan runs or an older command is unanswered, then moves into `confirmed`.
    private var commands: [SentCommand] = []
    /// Slider positions that have not been sent yet.
    private var draggedBrightness: Double?
    private var draggedTemperature: Double?

    init(confirmed: SmartLight) { self.confirmed = confirmed }

    /// The state to show: confirmed, then commands in order, then the slider.
    var displayed: SmartLight {
        var light = confirmed
        for command in commands { command.change(&light) }
        if let draggedBrightness { light.brightness = draggedBrightness }
        if let draggedTemperature { light.temperature = draggedTemperature }
        return light
    }

    mutating func rename(_ name: String) { confirmed.name = name }

    mutating func dragBrightness(_ value: Double?) { draggedBrightness = value }
    mutating func dragTemperature(_ value: Double?) { draggedTemperature = value }

    mutating func cancelDrag() {
        draggedBrightness = nil
        draggedTemperature = nil
    }

    mutating func commandSent(generation: Int, change: @escaping LightChange) {
        commands.append(SentCommand(generation: generation, change: change))
    }

    mutating func commandSucceeded(generation: Int, isScanning: Bool) {
        guard let index = commands.firstIndex(where: { $0.generation == generation }) else { return }
        commands[index].succeeded = true
        if !isScanning { confirmLeadingCommands() }
    }

    mutating func commandFailed(generation: Int, isScanning: Bool) {
        commands.removeAll { $0.generation == generation }
        if !isScanning { confirmLeadingCommands() }
    }

    mutating func scanStarted() {
        for index in commands.indices where commands[index].succeeded { commands[index].predatesScan = true }
    }

    /// Takes over the scan's reading (nil if the light wasn't found), keeping
    /// every command that is unanswered or succeeded after the scan started.
    /// What the light didn't report keeps its last known value.
    mutating func scanFinished(reading: SmartLight?) {
        if var reading {
            var earlier = confirmed
            for command in commands where command.predatesScan { command.change(&earlier) }
            reading.fillUnknown(from: earlier)
            confirmed = reading
            // One queued behind an unanswered older command has to stay, or the
            // older command would show again.
            while commands.first?.predatesScan == true { commands.removeFirst() }
        } else {
            // The light's slider disappears with it, so the drag can't end normally.
            cancelDrag()
        }
        confirmLeadingCommands()
    }

    private mutating func confirmLeadingCommands() {
        while let first = commands.first, first.succeeded {
            first.change(&confirmed)
            commands.removeFirst()
        }
    }
}
