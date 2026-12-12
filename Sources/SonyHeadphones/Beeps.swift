import AVFoundation

/// Short generated tones that confirm a noise mode change.
@MainActor
enum Beeps {
    private static var player: AVAudioPlayer?

    static func play(for mode: NoiseMode) {
        let tones: [Double] = switch mode {
        case .cancel:  [1320, 880]   // down
        case .ambient: [880, 1320]   // up
        case .off:     [520]
        }
        player = try? AVAudioPlayer(data: wav(tones))
        player?.play()
    }

    /// 16-bit mono WAV: each tone 90 ms with a short fade, 40 ms gap between.
    private static func wav(_ freqs: [Double]) -> Data {
        let rate = 44_100.0
        let toneLen = Int(rate * 0.09), gapLen = Int(rate * 0.04), fade = Int(rate * 0.008)
        var samples: [Int16] = []
        for (i, f) in freqs.enumerated() {
            if i > 0 { samples += Array(repeating: 0, count: gapLen) }
            for n in 0..<toneLen {
                let env = Double(min(n, toneLen - n, fade)) / Double(fade)
                samples.append(Int16(sin(2 * .pi * f * Double(n) / rate) * env * 0.3 * Double(Int16.max)))
            }
        }
        var d = Data()
        func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        let dataSize = UInt32(samples.count * 2)
        d.append(contentsOf: Array("RIFF".utf8)); u32(36 + dataSize)
        d.append(contentsOf: Array("WAVEfmt ".utf8)); u32(16); u16(1); u16(1)
        u32(UInt32(rate)); u32(UInt32(rate) * 2); u16(2); u16(16)
        d.append(contentsOf: Array("data".utf8)); u32(dataSize)
        samples.forEach { u16(UInt16(bitPattern: $0)) }
        return d
    }
}
