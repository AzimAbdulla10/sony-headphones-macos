import Foundation
import Testing
@testable import SonyHeadphones

/// The framing and parsing the app relies on to talk to the headphones.
struct FramingTests {
    private func frame(_ payload: [UInt8], seq: UInt8 = 0, type: UInt8 = MDR.typeData) -> MDR.Frame {
        MDR.Frame(type: type, seq: seq, payload: payload)
    }

    @Test func roundTrip() {
        var buffer = MDR.encode(type: MDR.typeData, seq: 1, payload: [0x23, 0x00, 0x48, 0x00])
        #expect(MDR.decode(&buffer) == [frame([0x23, 0x00, 0x48, 0x00], seq: 1)])
        #expect(buffer.isEmpty)
    }

    @Test func escapesFramingBytesInThePayload() {
        let payload: [UInt8] = [0x3C, 0x3D, 0x3E, 0x01]
        let encoded = MDR.encode(type: MDR.typeData, seq: 0, payload: payload)
        // Only the first and last bytes may be start and end.
        #expect(!encoded.dropFirst().dropLast().contains(MDR.start))
        #expect(!encoded.dropFirst().dropLast().contains(MDR.end))
        var buffer = encoded
        #expect(MDR.decode(&buffer) == [frame(payload)])
    }

    @Test func keepsAPartialFrameForLater() {
        let whole = MDR.encode(type: MDR.typeData, seq: 0, payload: [0x22, 0x00])
        var buffer = Array(whole.prefix(5))
        #expect(MDR.decode(&buffer).isEmpty)
        buffer += whole.dropFirst(5)
        #expect(MDR.decode(&buffer) == [frame([0x22, 0x00])])
    }

    @Test func decodesFramesThatArriveTogether() {
        var buffer = MDR.encode(type: MDR.typeData, seq: 0, payload: [0x01])
            + MDR.encode(type: MDR.typeAck, seq: 1, payload: [])
        #expect(MDR.decode(&buffer) == [frame([0x01]), frame([], seq: 1, type: MDR.typeAck)])
    }

    @Test func dropsAFrameWithAWrongChecksum() {
        var buffer = MDR.encode(type: MDR.typeData, seq: 0, payload: [0x23, 0x00, 0x48, 0x00])
        buffer[buffer.count - 2] &+= 1
        #expect(MDR.decode(&buffer).isEmpty)
        #expect(buffer.isEmpty)
    }

    @Test func dropsASequenceNumberOtherThanZeroOrOne() {
        var buffer = MDR.encode(type: MDR.typeData, seq: 2, payload: [0x01])
        #expect(MDR.decode(&buffer).isEmpty)
    }

    @Test func recoversWhenAFrameLosesItsEndByte() {
        let cut = MDR.encode(type: MDR.typeData, seq: 0, payload: [0x22, 0x00]).dropLast()
        var buffer = Array(cut) + MDR.encode(type: MDR.typeData, seq: 1, payload: [0x25, 0x00, 0x30, 0x00])
        #expect(MDR.decode(&buffer) == [frame([0x25, 0x00, 0x30, 0x00], seq: 1)])
    }

    @Test func discardsBytesOutsideFrames() {
        var noise: [UInt8] = [0x00, 0x11, 0x22]
        #expect(MDR.decode(&noise).isEmpty)
        #expect(noise.isEmpty)
        var buffer: [UInt8] = [0x00, 0x11] + MDR.encode(type: MDR.typeData, seq: 0, payload: [0x01])
        #expect(MDR.decode(&buffer) == [frame([0x01])])
    }
}

struct PairedDeviceTests {
    private func entry(_ address: String, slot: UInt8, _ name: String) -> [UInt8] {
        Array(address.utf8) + [slot, UInt8(name.utf8.count)] + Array(name.utf8)
    }

    @Test func parsesTheListAndThePlaybackSlot() {
        let p: [UInt8] = [0x37, 0x00, 2]
            + entry("AA:BB:CC:DD:EE:01", slot: 1, "Mac")
            + entry("AA:BB:CC:DD:EE:02", slot: 0, "Phone")
            + [1]
        let (devices, playback) = PairedDevice.parseList(p)
        #expect(devices == [PairedDevice(address: "AA:BB:CC:DD:EE:01", name: "Mac", slot: 1),
                            PairedDevice(address: "AA:BB:CC:DD:EE:02", name: "Phone", slot: 0)])
        #expect(playback == 1)
    }

    @Test func readsTheClassOfDeviceLayout() {
        // Type 0x02 lists carry a 3-byte class of device between the slot and the name.
        let p: [UInt8] = [0x37, 0x02, 1] + Array("AA:BB:CC:DD:EE:01".utf8) + [2, 0x5A, 0x02, 0x0C, 5] + Array("Phone".utf8) + [2]
        let (devices, playback) = PairedDevice.parseList(p, classOfDevice: true)
        #expect(devices == [PairedDevice(address: "AA:BB:CC:DD:EE:01", name: "Phone", slot: 2)])
        #expect(playback == 2)
    }

    @Test func stopsAtATruncatedEntry() {
        let p: [UInt8] = [0x37, 0x00, 2] + entry("AA:BB:CC:DD:EE:01", slot: 1, "Mac") + Array("AA:BB".utf8)
        let (devices, playback) = PairedDevice.parseList(p)
        #expect(devices.map(\.name) == ["Mac"])
        #expect(playback != nil) // the leftover bytes; harmless, nothing matches slot 0x41
    }

    @Test func leavesNamesAndAddressesOutOfTheLog() {
        let list: [UInt8] = [0x37, 0x00, 1] + entry("AA:BB:CC:DD:EE:01", slot: 1, "My Mac") + [1]
        #expect(PairedDevice.logText(list) == "37 00 01 [17 hidden] 01 06 [6 hidden] 01")
        #expect(PairedDevice.logText(PairedDevice.switchPlayback("AA:BB:CC:DD:EE:01")) == "3C 01 [17 hidden]")
        #expect(PairedDevice.logText([0x07, 0x00, 0x02, 0x30, 0x31]) == "07 00 02 30 31") // nothing personal
    }
}

struct CommandQueueTests {
    private func command(_ byte: UInt8, change: Bool = false) -> CommandQueue.Command {
        .init(type: MDR.typeData, payload: [byte], isChange: change)
    }

    /// The headphones answer a command numbered 0 with an ACK numbered 1, and the next is then 1.
    @Test func numbersAlternate() {
        var q = CommandQueue()
        for i in 0..<4 { q.add(command(UInt8(i))) }
        var numbers: [UInt8] = []
        while q.next() != nil {
            numbers.append(q.seq)
            let r1 = q.acknowledged(q.seq ^ 1)
            #expect(r1)
        }
        #expect(numbers == [0, 1, 0, 1])
    }

    @Test func oneAtATime() {
        var q = CommandQueue()
        q.add(command(1)); q.add(command(2))
        let r2 = q.next()
        #expect(r2 == command(1))
        let r3 = q.next()
        #expect(r3 == nil)
        let r4 = q.acknowledged(1)
        #expect(r4)
        let r5 = q.next()
        #expect(r5 == command(2))
    }

    /// A command sent twice is ACKed twice; the second ACK must not count for the next command.
    @Test func ignoresALateAck() {
        var q = CommandQueue()
        q.add(command(1)); q.add(command(2))
        _ = q.next()
        let r6 = q.timedOut()
        #expect(r6 == .resend(command(1)))
        let r7 = q.acknowledged(1)
        #expect(r7)
        let r8 = q.next()
        #expect(r8 == command(2))
        let r9 = q.acknowledged(1)
        #expect(!r9)
        #expect(q.inFlight == command(2))
        let r10 = q.acknowledged(0)
        #expect(r10)
    }

    @Test func resendsWithTheSameNumberThenGivesUp() {
        var q = CommandQueue()
        q.add(command(1, change: true)); q.add(command(2))
        _ = q.next()
        let r11 = q.timedOut()
        #expect(r11 == .resend(command(1, change: true)))
        let r12 = q.timedOut()
        #expect(r12 == .resend(command(1, change: true)))
        #expect(q.seq == 0)
        let r13 = q.timedOut()
        #expect(r13 == .gaveUp(command(1, change: true)))
        let r14 = q.next()
        #expect(r14 == command(2))
    }

    /// Captured from a WH-CH720N: the mode was changed twice half a second apart, and its report of
    /// the first change (Noise Canceling) came after the second (Ambient Sound) was sent.
    @Test func aReportOfAnEarlierChangeIsOvertaken() {
        let report: [UInt8] = [0x69, 0x17, 0x01, 0x01, 0x00, 0x00, 0x0C]
        var q = CommandQueue()
        #expect(!q.overtakes(report))
        q.add(.init(type: MDR.typeData, payload: [0x66, 0x17], isChange: false)) // only asking
        q.add(.init(type: MDR.typeData, payload: [0x68, 0x17, 0x01, 0x01, 0x01, 0x00, 0x0C], isChange: true))
        #expect(q.overtakes(report))
        // Reports about anything else still count.
        #expect(!q.overtakes([0x59, 0x00, 0x17]))
        #expect(!q.overtakes([0x25, 0x00, 0x60, 0x00]))
        _ = q.next()
        _ = q.acknowledged(1)
        _ = q.next()
        #expect(q.overtakes(report))
        _ = q.acknowledged(0)
        #expect(!q.overtakes(report))
    }

    /// Timed on a WH-CH720N: with 0.47 s between two changes, its report of the first one came
    /// 0.09 s after the second one, and after that one's ACK.
    @Test func aLateReportIsOvertakenAfterTheAckToo() {
        let report: [UInt8] = [0x69, 0x17, 0x01, 0x01, 0x01, 0x00, 0x0C]
        let start = Date()
        var q = CommandQueue()
        q.add(.init(type: MDR.typeData, payload: [0x68, 0x17, 0x01, 0x01, 0x01, 0x00, 0x0C], isChange: true))
        _ = q.next(at: start)
        _ = q.acknowledged(1)
        #expect(!q.overtakes(report, at: start + 0.1)) // a change on its own: every report counts
        q.add(.init(type: MDR.typeData, payload: [0x68, 0x17, 0x01, 0x00, 0x00, 0x00, 0x0C], isChange: true))
        _ = q.next(at: start + 0.47)
        _ = q.acknowledged(0)
        #expect(q.overtakes(report, at: start + 0.56))
        #expect(!q.overtakes(report, at: start + 1.03)) // about the second change
    }

    /// Timed on a WH-CH720N: a preset's report, with its bands, comes 0.1 s after it was picked, so
    /// the curve follows when several presets are picked in a row.
    @Test func theReportOfTheLastPresetCountsAtOnce() {
        let start = Date()
        var q = CommandQueue()
        for (id, at, ack) in [(UInt8(0x11), 0.0, UInt8(1)), (0x12, 0.46, 0)] {
            q.add(.init(type: MDR.typeData, payload: EQMessages.setPreset(id, type: 0x00, dialect: .v2, ultMode: nil), isChange: true))
            _ = q.next(at: start + at)
            _ = q.acknowledged(ack)
        }
        #expect(!q.overtakes([0x59, 0x00, 0x12, 0x06, 0x09, 0x08, 0x07, 0x06, 0x04, 0x07], at: start + 0.58))
        #expect(q.overtakes([0x59, 0x00, 0x11, 0x06, 0x09, 0x0B, 0x0A, 0x0D, 0x0F, 0x12], at: start + 0.58))
    }
}

struct AlertTests {
    @Test func confirmsQuestionsOnly() {
        #expect(AlertMessages.answer(to: [0x99, 0x00, 0x07, 0x01], dialect: .v2) == [0x98, 0x00, 0x07, 0x01])
        #expect(AlertMessages.answer(to: [0x99, 0x01, 0x01, 0x01], dialect: .v1) == [0x98, 0x01, 0x01, 0x01])
        #expect(AlertMessages.answer(to: [0x99, 0x00, 0x07, 0x00], dialect: .v2) == nil)
        #expect(AlertMessages.answer(to: [0x23, 0x00, 0x50, 0x01], dialect: .v2) == nil)
    }
}
