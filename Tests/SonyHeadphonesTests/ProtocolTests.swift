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
}
