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
