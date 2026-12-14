import Foundation

/// Sony "MDR" framing used over RFCOMM by Sony Headphones Connect.
/// Frame: 0x3E | escaped(type, seq, len[4, BE], payload, checksum) | 0x3C
enum MDR {
    static let start: UInt8 = 0x3E
    static let end: UInt8 = 0x3C
    static let escape: UInt8 = 0x3D

    static let typeData: UInt8 = 0x0C   // command table 1
    static let typeData2: UInt8 = 0x0E  // command table 2 (multipoint etc.)
    static let typeAck: UInt8 = 0x01

    struct Frame: Equatable {
        let type: UInt8
        let seq: UInt8
        let payload: [UInt8]
    }

    static func encode(type: UInt8, seq: UInt8, payload: [UInt8]) -> [UInt8] {
        let len = UInt32(payload.count)
        var body: [UInt8] = [type, seq,
                             UInt8(len >> 24 & 0xFF), UInt8(len >> 16 & 0xFF),
                             UInt8(len >> 8 & 0xFF), UInt8(len & 0xFF)] + payload
        body.append(UInt8(body.reduce(0) { ($0 + Int($1)) } & 0xFF))

        var out: [UInt8] = [start]
        for b in body {
            if b == start || b == end || b == escape {
                out += [escape, b & 0xEF]
            } else {
                out.append(b)
            }
        }
        out.append(end)
        return out
    }

    /// Pulls complete frames out of `buffer`, leaving any partial frame in place. Drops
    /// anything that can't be a good frame: bytes before a start, a frame cut short by the
    /// next one starting, a wrong length or checksum, or a sequence number other than 0 or 1.
    static func decode(_ buffer: inout [UInt8]) -> [Frame] {
        var frames: [Frame] = []
        while true {
            guard let s = buffer.firstIndex(of: start) else { buffer.removeAll(); break }
            buffer.removeSubrange(..<s)
            guard let e = buffer.firstIndex(of: end) else { break }
            // Start and end bytes are always escaped inside a frame, so a second start
            // before the end means this frame lost its end byte: keep the newer one.
            if let next = buffer[1..<e].firstIndex(of: start) {
                buffer.removeSubrange(..<next)
                continue
            }
            var raw: [UInt8] = []
            var i = 1
            while i < e {
                if buffer[i] == escape, i + 1 < e { raw.append(buffer[i + 1] | 0x10); i += 2 }
                else { raw.append(buffer[i]); i += 1 }
            }
            buffer.removeSubrange(...e)
            guard raw.count >= 7 else { continue }
            let len = raw[2...5].reduce(0) { $0 << 8 | Int($1) }
            guard raw.count == 7 + len,
                  raw.dropLast().reduce(0, &+) == raw.last,
                  raw[1] <= 1 else { continue }
            frames.append(Frame(type: raw[0], seq: raw[1], payload: Array(raw[6..<(6 + len)])))
        }
        return frames
    }
}

/// Commands for Sony's v2 protocol (WH-1000XM5 era, which the WH-CH720N uses).
/// Byte values follow open-source implementations (e.g. Gadgetbridge); they are
/// not verified against a CH720N yet — check the log view if something does nothing.
enum Command {
    static let initialize: [UInt8] = [0x00, 0x00]
    static let getBattery: [UInt8] = [0x22, 0x00]
    static let getNoise: [UInt8] = [0x66, 0x17]
    static let getEQ: [UInt8] = [0x56, 0x00]

    static func setNoise(_ mode: NoiseMode, ambientLevel: UInt8, focusVoice: Bool) -> [UInt8] {
        switch mode {
        case .off:     return [0x68, 0x17, 0x01, 0x00, 0x00, 0x00, ambientLevel]
        case .cancel:  return [0x68, 0x17, 0x01, 0x01, 0x00, 0x00, ambientLevel]
        case .ambient: return [0x68, 0x17, 0x01, 0x01, 0x01, focusVoice ? 1 : 0, ambientLevel]
        }
    }

    static func setEQ(_ preset: EQPreset) -> [UInt8] { [0x58, 0x00, preset.rawValue, 0x00] }
}

/// Command table 2 (sent with message type 0x0E). Layouts from Sony Headphones Connect's
/// V2MultipointRepository / V2SourceSwitchControlRepository.
enum Command2 {
    /// Paired device list. Reply 0x37 / notify 0x39.
    static let getDevices: [UInt8] = [0x36, 0x00]
    /// Make a connected device the playback (audio source) device.
    static func switchPlayback(_ address: String) -> [UInt8] { [0x3C, 0x01] + Array(address.utf8) }
    /// action: 0 disconnect, 1 connect, 2 unpair. Result arrives as notify 0x3D.
    static func connectionControl(_ action: UInt8, _ address: String) -> [UInt8] {
        [0x3C, 0x00, action] + Array(address.utf8)
    }
}

enum NoiseMode: String, CaseIterable, Identifiable {
    case cancel = "Noise Cancelling", ambient = "Ambient Sound", off = "Off"
    var id: String { rawValue }
}

enum EQPreset: UInt8, CaseIterable, Identifiable {
    case off = 0x00, bright = 0x10, excited = 0x11, mellow = 0x12, relaxed = 0x13
    case vocal = 0x14, trebleBoost = 0x15, bassBoost = 0x16, speech = 0x17
    case custom1 = 0xA1, custom2 = 0xA2
    var id: UInt8 { rawValue }
    var name: String {
        switch self {
        case .off: "Off"; case .bright: "Bright"; case .excited: "Excited"
        case .mellow: "Mellow"; case .relaxed: "Relaxed"; case .vocal: "Vocal"
        case .trebleBoost: "Treble Boost"; case .bassBoost: "Bass Boost"; case .speech: "Speech"
        case .custom1: "Custom 1"; case .custom2: "Custom 2"
        }
    }
}

/// One entry of the headphones' paired-device list (multipoint).
struct PairedDevice: Identifiable, Equatable {
    let address: String
    let name: String
    let slot: UInt8   // 0 = not connected, else connection slot (1, 2)
    var connected: Bool { slot != 0 }
    var id: String { address }

    /// 37/39 00 <count> then per device: <17-byte "AA:BB:.." address> <connected> <name length> <name UTF-8>,
    /// then one byte: the slot of the playback device ("playbackrightDevice").
    static func parseList(_ p: [UInt8]) -> (devices: [PairedDevice], playback: UInt8?) {
        guard p.count >= 3 else { return ([], nil) }
        var out: [PairedDevice] = []
        var i = 3
        for _ in 0..<Int(p[2]) {
            guard i + 19 <= p.count else { break }
            let addr = String(decoding: p[i..<(i + 17)], as: UTF8.self)
            let flag = p[i + 17]
            let len = Int(p[i + 18])
            i += 19
            guard i + len <= p.count else { break }
            out.append(PairedDevice(address: addr,
                                    name: String(decoding: p[i..<(i + len)], as: UTF8.self),
                                    slot: flag))
            i += len
        }
        return (out, i < p.count ? p[i] : nil)
    }
}
