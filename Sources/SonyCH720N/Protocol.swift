import Foundation

/// Sony "MDR" framing used over RFCOMM by Sony Headphones Connect.
/// Frame: 0x3E | escaped(type, seq, len[4, BE], payload, checksum) | 0x3C
enum MDR {
    static let start: UInt8 = 0x3E
    static let end: UInt8 = 0x3C
    static let escape: UInt8 = 0x3D

    static let typeData: UInt8 = 0x0C
    static let typeAck: UInt8 = 0x01

    struct Frame {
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

    /// Pulls complete frames out of `buffer`, leaving any partial frame in place.
    static func decode(_ buffer: inout [UInt8]) -> [Frame] {
        var frames: [Frame] = []
        while let s = buffer.firstIndex(of: start), let e = buffer[s...].firstIndex(of: end) {
            var raw: [UInt8] = []
            var i = s + 1
            while i < e {
                if buffer[i] == escape, i + 1 < e { raw.append(buffer[i + 1] | 0x10); i += 2 }
                else { raw.append(buffer[i]); i += 1 }
            }
            buffer.removeSubrange(..<(e + 1))
            guard raw.count >= 7 else { continue }
            let len = raw[2...5].reduce(0) { $0 << 8 | Int($1) }
            guard raw.count == 7 + len else { continue }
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

enum NoiseMode: String, CaseIterable, Identifiable {
    case cancel = "Noise Cancelling", ambient = "Ambient Sound", off = "Off"
    var id: String { rawValue }
}

enum EQPreset: UInt8, CaseIterable, Identifiable {
    case off = 0x00, bright = 0x10, excited = 0x11, mellow = 0x12, relaxed = 0x13
    case vocal = 0x14, trebleBoost = 0x15, bassBoost = 0x16, speech = 0x17
    var id: UInt8 { rawValue }
    var name: String {
        switch self {
        case .off: "Off"; case .bright: "Bright"; case .excited: "Excited"
        case .mellow: "Mellow"; case .relaxed: "Relaxed"; case .vocal: "Vocal"
        case .trebleBoost: "Treble Boost"; case .bassBoost: "Bass Boost"; case .speech: "Speech"
        }
    }
}
