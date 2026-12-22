import Foundation

/// Commands on their way to the headphones: one at a time, each numbered 0 or 1 in turn and sent
/// again with the same number if its ACK doesn't come. Without Bluetooth, so it can be tested.
struct CommandQueue {
    struct Command: Equatable {
        let type: UInt8
        let payload: [UInt8]
        /// Changes something on the headphones, rather than asking.
        let isChange: Bool
        /// What a change asks for, after its code. An equalizer preset is asked for with a band
        /// count of 0; its report has the bands instead.
        var asked: ArraySlice<UInt8> {
            payload.first == 0x58 && payload.count <= 5 ? payload.dropFirst().dropLast() : payload.dropFirst()
        }
    }

    /// Sends in all before giving up on a command.
    static let maxTries = 3

    private(set) var seq: UInt8 = 0
    private(set) var inFlight: Command?
    private var waiting: [Command] = []
    private var tries = 0
    /// The last change to each setting, when it was sent, and whether that was right after another one.
    private var changed: [[UInt8]: (command: Command, at: Date, again: Bool)] = [:]

    mutating func add(_ command: Command) { waiting.append(command) }

    /// The next command to send, or nil while one is unanswered or none is waiting.
    mutating func next(at now: Date = Date()) -> Command? {
        guard inFlight == nil, !waiting.isEmpty else { return nil }
        let command = waiting.removeFirst()
        inFlight = command
        tries = 1
        if command.isChange {
            let setting = Array(command.payload.prefix(2))
            let again = changed[setting].map { now.timeIntervalSince($0.at) < 1 } ?? false
            changed[setting] = (command, now, again)
        }
        return command
    }

    /// An ACK carries the number the next command must have, the other one than was sent. False
    /// for a late ACK of an earlier send, which must not be taken for the current command's.
    mutating func acknowledged(_ ackSeq: UInt8) -> Bool {
        guard inFlight != nil, ackSeq != seq else { return false }
        seq = ackSeq
        inFlight = nil
        return true
    }

    /// Whether a report is about an earlier change than the latest one to the same setting. The
    /// headphones report a new noise mode some 0.55 s after getting it: if the user changed it
    /// again meanwhile, the report arrives just before or after the ACK of that newer change.
    /// Presets are reported after 0.1 s, so a report of what was asked for last always counts.
    /// Changes have a code ending in 8, reports in 7 or 9.
    func overtakes(_ report: [UInt8], at now: Date = Date()) -> Bool {
        guard report.count >= 2, [0x07, 0x09].contains(report[0] & 0x0F) else { return false }
        let setting = [report[0] & 0xF0 | 0x08, report[1]]
        let unanswered = [inFlight].compactMap { $0 } + waiting
        if unanswered.contains(where: { $0.isChange && $0.payload.starts(with: setting) }) { return true }
        guard let latest = changed[setting], latest.again, now.timeIntervalSince(latest.at) < 0.35 else { return false }
        return !report.dropFirst().starts(with: latest.command.asked)
    }

    enum Timeout: Equatable { case resend(Command), gaveUp(Command) }

    /// No ACK in time: send the same command again, or drop it after `maxTries`.
    mutating func timedOut() -> Timeout? {
        guard let command = inFlight else { return nil }
        guard tries >= Self.maxTries else { tries += 1; return .resend(command) }
        inFlight = nil
        return .gaveUp(command)
    }
}
