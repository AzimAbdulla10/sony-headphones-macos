import Foundation

/// Commands on their way to the headphones: one at a time, each numbered 0 or 1 in turn and sent
/// again with the same number if its ACK doesn't come. Without Bluetooth, so it can be tested.
struct CommandQueue {
    struct Command: Equatable {
        let type: UInt8
        let payload: [UInt8]
        /// Changes something on the headphones, rather than asking.
        let isChange: Bool
    }

    /// Sends in all before giving up on a command.
    static let maxTries = 3

    private(set) var seq: UInt8 = 0
    private(set) var inFlight: Command?
    private var waiting: [Command] = []
    private var tries = 0

    mutating func add(_ command: Command) { waiting.append(command) }

    /// The next command to send, or nil while one is unanswered or none is waiting.
    mutating func next() -> Command? {
        guard inFlight == nil, !waiting.isEmpty else { return nil }
        inFlight = waiting.removeFirst()
        tries = 1
        return inFlight
    }

    /// An ACK carries the number the next command must have, the other one than was sent. False
    /// for a late ACK of an earlier send, which must not be taken for the current command's.
    mutating func acknowledged(_ ackSeq: UInt8) -> Bool {
        guard inFlight != nil, ackSeq != seq else { return false }
        seq = ackSeq
        inFlight = nil
        return true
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
