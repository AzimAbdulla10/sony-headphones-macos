import Foundation

// The device-specific half of Sony's protocol: what to send to a given model and how to read
// its replies. Everything here is plain data in, data out, so it can be tested without Bluetooth.
//
// Sources: the protocol as documented by the open-source clients Gadgetbridge (AGPL) and
// mos9527/SonyHeadphonesClient (MIT, generated from Sony's own app). No code from them is used;
// byte values and layouts are restated from their documentation and tests.

/// Sony's two payload dialects. Framing, sequence numbers and acks are the same in both; the
/// payloads differ. The reply to the very first request tells them apart: 4 bytes for v1
/// (WH-1000XM4 and older), 8 bytes for v2 (WH-1000XM5 era, including the WH-CH720N).
enum Dialect: String, Equatable { case v1, v2 }

// MARK: - Discovery

/// What the headphones tell us about themselves while connecting.
enum Discovery {
    static let getProtocolInfo: [UInt8] = [0x00, 0x00]
    static let getModelName: [UInt8] = [0x04, 0x01]
    static let getFirmware: [UInt8] = [0x04, 0x02]
    static let getSeriesAndColor: [UInt8] = [0x04, 0x03]
    /// The list of functions the device supports; for v2, sent again on table 2 (frame type 0x0E).
    static let getSupportedFunctions: [UInt8] = [0x06, 0x00]

    struct ProtocolInfo: Equatable {
        let dialect: Dialect
        let version: UInt32
        /// Whether the device has command table 2 (multipoint and voice guidance on v2).
        let table2: Bool
    }

    /// `01 type version…`: v1 has a 2-byte version, v2 a 4-byte version and two table flags
    /// (0x00 = supported).
    static func protocolInfo(_ p: [UInt8]) -> ProtocolInfo? {
        guard p.first == 0x01 else { return nil }
        if p.count == 4 {
            return ProtocolInfo(dialect: .v1, version: UInt32(p[2]) << 8 | UInt32(p[3]), table2: false)
        }
        guard p.count >= 8 else { return nil }
        let version = p[2...5].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        return ProtocolInfo(dialect: .v2, version: version, table2: p[7] == 0x00)
    }

    enum Info: Equatable {
        case modelName(String)
        case firmware(String)
        case seriesAndColor(series: UInt8, color: UInt8)
    }

    /// `05 01 <str8>` model name, `05 02 <str8>` firmware, `05 03 series colour`.
    static func deviceInfo(_ p: [UInt8]) -> Info? {
        guard p.count >= 3, p[0] == 0x05 else { return nil }
        switch p[1] {
        case 0x01: return string8(p, at: 2).map(Info.modelName)
        case 0x02: return string8(p, at: 2).map(Info.firmware)
        case 0x03: return p.count >= 4 ? .seriesAndColor(series: p[2], color: p[3]) : nil
        default: return nil
        }
    }

    /// `07 type count entries…`: one byte per function in v1, (function, priority) in v2.
    static func supportedFunctions(_ p: [UInt8], dialect: Dialect) -> Set<UInt8>? {
        guard p.count >= 3, p[0] == 0x07 else { return nil }
        let stride = dialect == .v1 ? 1 : 2
        let count = Int(p[2])
        var functions = Set<UInt8>()
        for i in 0..<count {
            let at = 3 + i * stride
            guard at < p.count else { break }
            functions.insert(p[at])
        }
        return functions
    }
}

/// A length-prefixed UTF-8 string, or nil if it runs past the end.
func string8(_ p: [UInt8], at i: Int) -> String? {
    guard i < p.count, i + 1 + Int(p[i]) <= p.count else { return nil }
    return String(decoding: p[(i + 1)..<(i + 1 + Int(p[i]))], as: UTF8.self)
}

// MARK: - Features

/// The noise modes the panel offers. Wind noise reduction, where a device has it, shows as
/// Noise Cancelling.
enum NoiseMode: String, CaseIterable, Identifiable {
    case cancel = "Noise Cancelling", ambient = "Ambient Sound", off = "Off"
    var id: String { rawValue }

    /// The mode after this one, going round the ones a device has.
    func next(in modes: [NoiseMode]) -> NoiseMode {
        guard !modes.isEmpty else { return self }
        return modes[((modes.firstIndex(of: self) ?? -1) + 1) % modes.count]
    }
}

/// What a connected device can do, worked out from the functions it reports. Only features
/// listed here appear in the panel.
struct DeviceFeatures: Equatable {
    struct Battery: Equatable {
        /// Inquired type for a single battery (headphones, neckbands).
        var single: UInt8?
        /// Inquired type for the left and right earbuds.
        var leftRight: UInt8?
        /// Inquired type for the charging case.
        var cradle: UInt8?
    }

    struct Noise: Equatable {
        let inquiredType: UInt8
        let hasCancelling: Bool
        let hasAmbient: Bool
        /// The ambient level can be set (a slider), rather than only on or off.
        let hasLevel: Bool
    }

    struct Equalizer: Equatable {
        let inquiredType: UInt8
    }

    struct Multipoint: Equatable {
        /// Inquired type of the paired-device commands on table 2.
        let inquiredType: UInt8
        /// List entries carry a 3-byte class of device before the name.
        let classOfDevice: Bool
        /// Can choose which connected device plays.
        let canSwitch: Bool
        /// Can connect and disconnect devices (v1's layout for this is unconfirmed, so off there).
        let canConnect: Bool
    }

    var battery = Battery()
    var noise: Noise?
    var equalizer: Equalizer?
    var multipoint: Multipoint?
    /// Inquired types of the settings below, where the device has them.
    var autoPowerOff: UInt8?
    var pauseWhenTakenOff: UInt8?
    var dsee: UInt8?
    var connectionMode: UInt8?

    /// Any of the settings on the Settings screen.
    var hasSettings: Bool { autoPowerOff != nil || pauseWhenTakenOff != nil || dsee != nil || connectionMode != nil }

    init(battery: Battery = Battery(), noise: Noise? = nil, equalizer: Equalizer? = nil, multipoint: Multipoint? = nil) {
        self.battery = battery
        self.noise = noise
        self.equalizer = equalizer
        self.multipoint = multipoint
    }

    /// From the function lists the device reported (table 2 is empty when it has none).
    init(dialect: Dialect, table1 t1: Set<UInt8>, table2 t2: Set<UInt8>) {
        switch dialect {
        case .v2:
            battery.single = t1.contains(0x20) ? 0x00 : t1.contains(0x28) ? 0x08 : nil
            battery.leftRight = t1.contains(0x21) ? 0x01 : t1.contains(0x29) ? 0x09 : nil
            battery.cradle = t1.contains(0x22) ? 0x02 : t1.contains(0x2A) ? 0x0A : nil
            // Most capable variant first. Function id → inquired type, then (NC, ambient, level).
            let variants: [(UInt8, UInt8, Bool, Bool, Bool)] = [
                (0x6D, 0x19, true, true, true), (0x6C, 0x18, true, true, true),
                (0x6B, 0x17, true, true, true), (0x6A, 0x16, true, true, true),
                (0x68, 0x15, true, true, true), (0x65, 0x14, true, true, true),
                (0x64, 0x13, true, true, true), (0x63, 0x12, true, true, false),
                (0x62, 0x11, true, true, false), (0x61, 0x01, true, false, false),
                (0x67, 0x22, false, true, true), (0x66, 0x21, false, true, false),
            ]
            if let v = variants.first(where: { t1.contains($0.0) }) {
                noise = Noise(inquiredType: v.1, hasCancelling: v.2, hasAmbient: v.3, hasLevel: v.4)
            }
            let eqType: UInt8? = t1.contains(0x50) ? 0x00 : t1.contains(0x52) ? 0x02
                : t1.contains(0x53) ? 0x03 : t1.contains(0x57) ? 0x04 : nil
            equalizer = eqType.map(Equalizer.init)
            autoPowerOff = t1.contains(0x25) ? 0x05 : t1.contains(0x24) ? 0x04 : nil
            pauseWhenTakenOff = t1.contains(0xF1) ? 0x01 : nil
            dsee = t1.contains(0xED) ? 0x0B : t1.contains(0xE2) ? 0x01 : nil
            connectionMode = t1.contains(0xE7) ? 0x05 : t1.contains(0xE3) ? 0x02 : t1.contains(0xE1) ? 0x00 : nil
            if t2.contains(0x32) || t2.contains(0x33) {
                multipoint = Multipoint(inquiredType: 0x02, classOfDevice: true, canSwitch: t2.contains(0x31), canConnect: true)
            } else if t2.contains(0x30) {
                multipoint = Multipoint(inquiredType: 0x00, classOfDevice: false, canSwitch: t2.contains(0x31), canConnect: true)
            }
        case .v1:
            battery.single = t1.contains(0x11) ? 0x00 : nil
            battery.leftRight = t1.contains(0x15) ? 0x01 : nil
            battery.cradle = t1.contains(0x18) ? 0x02 : nil
            if t1.contains(0x62) {
                noise = Noise(inquiredType: 0x02, hasCancelling: true, hasAmbient: true, hasLevel: true)
            } else if t1.contains(0x61) {
                noise = Noise(inquiredType: 0x01, hasCancelling: true, hasAmbient: false, hasLevel: false)
            } else if t1.contains(0x63) {
                noise = Noise(inquiredType: 0x03, hasCancelling: false, hasAmbient: true, hasLevel: true)
            }
            let eqType: UInt8? = t1.contains(0x51) ? 0x01 : t1.contains(0x53) ? 0x03 : nil
            equalizer = eqType.map(Equalizer.init)
            if t1.contains(0x38) {
                multipoint = Multipoint(inquiredType: 0x01, classOfDevice: false, canSwitch: false, canConnect: false)
            }
            autoPowerOff = t1.contains(0xF4) ? 0x04 : nil
            pauseWhenTakenOff = t1.contains(0xF3) ? 0x03 : nil
            dsee = t1.contains(0xE2) ? 0x02 : nil
            connectionMode = t1.contains(0xE1) ? 0x01 : nil
        }
    }

    /// For a device that doesn't answer the function query: the common set for its dialect.
    static func fallback(dialect: Dialect, earbuds: Bool, table2: Bool) -> DeviceFeatures {
        switch dialect {
        case .v2:
            var t1: Set<UInt8> = [0x6B, 0x50]
            t1.formUnion(earbuds ? [0x21, 0x22] : [0x20])
            return DeviceFeatures(dialect: .v2, table1: t1, table2: table2 ? [0x30, 0x31] : [])
        case .v1:
            var t1: Set<UInt8> = [0x62, 0x51]
            t1.formUnion(earbuds ? [0x15, 0x18] : [0x11])
            return DeviceFeatures(dialect: .v1, table1: t1, table2: [])
        }
    }
}

// MARK: - Battery

struct BatteryReading: Equatable {
    var level: Int
    var charging: Bool
}

enum BatteryPart: Equatable { case single, left, right, cradle }

enum BatteryMessages {
    static func get(_ type: UInt8, dialect: Dialect) -> [UInt8] { [dialect == .v1 ? 0x10 : 0x22, type] }

    /// v1 `11/13 type …`, v2 `23/25 type …`: single and case carry level and charging, earbuds
    /// carry left then right. A level of 0 for an earbud means it isn't reporting (out of reach).
    static func parse(_ p: [UInt8], dialect: Dialect) -> [(BatteryPart, BatteryReading?)]? {
        let codes: Set<UInt8> = dialect == .v1 ? [0x11, 0x13] : [0x23, 0x25]
        guard p.count >= 4, codes.contains(p[0]) else { return nil }
        func reading(_ i: Int) -> BatteryReading { BatteryReading(level: min(Int(p[i]), 100), charging: p[i + 1] == 0x01) }
        switch p[1] {
        case 0x00, 0x08: return [(.single, reading(2))]
        case 0x02, 0x0A: return [(.cradle, reading(2))]
        case 0x01, 0x09:
            guard p.count >= 6 else { return nil }
            return [(.left, p[2] == 0 ? nil : reading(2)), (.right, p[4] == 0 ? nil : reading(4))]
        default: return nil
        }
    }
}

// MARK: - Noise cancelling and ambient sound

struct NoiseState: Equatable {
    var mode: NoiseMode
    var focusVoice: Bool
    var level: Int
}

/// Noise control messages. Each variant ("inquired type") lays out its fields differently, so a
/// layout is a list of fields; fields the app doesn't use are sent back as the device last
/// reported them.
enum NoiseMessages {
    enum Field: Equatable {
        case valueChange, total, mode, ncOnOff, ncValue, ambientMode, asmOnOff, level, keep
        // v1 only
        case effect, ncSettingType, asmSettingType
    }

    static func get(_ type: UInt8) -> [UInt8] { [0x66, type] }
    static func getCapability(_ type: UInt8) -> [UInt8] { [0x60, type] }

    /// Fields after the command and type bytes, for a payload of `count` bytes. v2 layouts follow
    /// Sony's struct names (mos9527) and Gadgetbridge's tested messages; 0x15–0x18 come in a 7-byte
    /// form (Gadgetbridge, WH-1000XM5) and an 8-byte form with an NC value (mos9527).
    static func layout(type: UInt8, count: Int, dialect: Dialect) -> [Field]? {
        switch dialect {
        case .v1:
            switch type {
            case 0x01: return [.ncSettingType, .ncOnOff]
            case 0x02: return [.effect, .ncSettingType, .ncValue, .asmSettingType, .ambientMode, .level]
            case 0x03: return [.effect, .asmSettingType, .ambientMode, .level]
            default: return nil
            }
        case .v2:
            switch type {
            case 0x01: return [.valueChange, .total, .ncOnOff]
            case 0x11: return [.valueChange, .total, .ambientMode, .asmOnOff]
            case 0x12: return [.valueChange, .total, .ncValue, .ambientMode, .asmOnOff]
            case 0x13: return [.valueChange, .total, .ncOnOff, .ambientMode, .level]
            case 0x14: return [.valueChange, .total, .ncValue, .ambientMode, .level]
            case 0x15, 0x16, 0x17, 0x18:
                return count >= 8 ? [.valueChange, .total, .mode, .ncValue, .ambientMode, .level]
                                  : [.valueChange, .total, .mode, .ambientMode, .level]
            case 0x19: return [.valueChange, .total, .mode, .ambientMode, .level, .keep, .keep]
            case 0x21: return [.valueChange, .total, .ambientMode, .asmOnOff]
            case 0x22: return [.valueChange, .total, .ambientMode, .level]
            default: return nil
            }
        }
    }

    /// The length a set message has before the device has told us its own (7 bytes for the
    /// 0x15–0x18 family, as the WH-CH720N and WH-1000XM5 use).
    static func defaultCount(type: UInt8, dialect: Dialect) -> Int {
        switch (dialect, type) {
        case (.v2, 0x15...0x18): return 7
        default:
            let fields = layout(type: type, count: 0, dialect: dialect) ?? []
            return 2 + fields.count
        }
    }

    /// Reply 0x67 / notify 0x69 → the state, or nil if it isn't one.
    static func parse(_ p: [UInt8], dialect: Dialect) -> NoiseState? {
        guard p.count >= 3, p[0] == 0x67 || p[0] == 0x69,
              let fields = layout(type: p[1], count: p.count, dialect: dialect),
              p.count >= 2 + fields.count else { return nil }
        var value: [Field: UInt8] = [:]
        for (i, field) in fields.enumerated() where field != .keep { value[field] = p[2 + i] }
        let type = p[1]
        let mode: NoiseMode
        switch dialect {
        case .v1:
            switch type {
            case 0x01: mode = (value[.ncOnOff] ?? 0) != 0 ? .cancel : .off
            case 0x03: mode = (value[.effect] ?? 0) == 0 ? .off : .ambient
            default:
                // NC value 0 with the effect on is ambient sound; 1 (wind reduction) and 2 are NC.
                mode = (value[.effect] ?? 0) == 0 ? .off : ((value[.ncValue] ?? 0) == 0 ? .ambient : .cancel)
            }
        case .v2:
            if (value[.total] ?? 0) == 0 {
                mode = .off
            } else if let m = value[.mode] {
                mode = m == 0 ? .cancel : .ambient
            } else if let asm = value[.asmOnOff] {
                mode = asm == 1 ? .ambient : (type == 0x21 ? .off : .cancel)
            } else if let nc = value[.ncOnOff] {
                mode = nc == 1 ? .cancel : (type == 0x01 ? .off : .ambient)
            } else if let nc = value[.ncValue] {
                mode = nc == 0 ? .ambient : .cancel
            } else {
                mode = .ambient // ambient-only devices
            }
        }
        return NoiseState(mode: mode, focusVoice: value[.ambientMode] == 1, level: Int(value[.level] ?? 0))
    }

    /// The set message (0x68) for `state`, in the layout of `previous` (the device's last report)
    /// when there is one, so fields the app doesn't change keep their values.
    static func set(_ state: NoiseState, type: UInt8, dialect: Dialect, previous: [UInt8]?) -> [UInt8] {
        let prior = previous.flatMap { $0.count >= 2 && $0[1] == type ? $0 : nil }
        let count = prior?.count ?? defaultCount(type: type, dialect: dialect)
        guard let fields = layout(type: type, count: count, dialect: dialect) else { return [] }
        let level = UInt8(clamping: max(state.level, 0))
        let on = state.mode != .off
        let ambient = state.mode == .ambient
        let cancel = state.mode == .cancel
        // Where a mode field says NC or ambient, the NC value is only a strength setting to keep;
        // without one, an NC value of 0 is what selects ambient sound.
        let modeField = fields.contains(.mode)
        var out: [UInt8] = [0x68, type]
        for (i, field) in fields.enumerated() {
            let old = prior.flatMap { 2 + i < $0.count ? $0[2 + i] : nil }
            switch field {
            case .valueChange: out.append(0x01) // final value, not a slider still moving
            case .total: out.append(on ? 0x01 : 0x00)
            case .mode: out.append(ambient ? 0x01 : 0x00)
            case .ncOnOff: out.append(cancel ? 0x01 : 0x00)
            case .ncValue:
                // Keep the device's NC strength (dual, single, auto) when switching NC on.
                if dialect == .v1 {
                    let dualSingle = (prior.map { $0[3] } ?? 0x00) == 0x02
                    out.append(cancel ? (dualSingle ? 0x02 : 0x01) : 0x00)
                } else if cancel {
                    out.append(old.flatMap { $0 != 0 ? $0 : nil } ?? 0x02)
                } else {
                    out.append(modeField ? (old ?? 0x00) : 0x00)
                }
            case .ambientMode: out.append(ambient && state.focusVoice ? 0x01 : 0x00)
            case .asmOnOff: out.append(ambient ? 0x01 : 0x00)
            case .level: out.append(dialect == .v1 && cancel ? 0x00 : level)
            case .effect: out.append(on ? 0x11 : 0x00) // 0x11 = adjustment finished
            case .ncSettingType: out.append(old ?? 0x00)
            case .asmSettingType: out.append(old ?? 0x01) // level adjustment
            case .keep: out.append(old ?? 0x00)
            }
        }
        return out
    }

    struct Capability: Equatable {
        var levels: ClosedRange<Int>?
        var focusVoice: Bool
    }

    /// v2 `61 type count {ambientMode, min, max, step}…` (level variants) or `61 type count
    /// {ambientMode}…`; v1 `61 02 ncType ncStep asmType count {asmId, steps}…`, `61 03 asmType count …`.
    static func parseCapability(_ p: [UInt8], dialect: Dialect) -> Capability? {
        guard p.count >= 3, p[0] == 0x61 else { return nil }
        switch dialect {
        case .v2:
            let withLevels: Set<UInt8> = [0x13, 0x14, 0x15, 0x16, 0x17, 0x18, 0x19, 0x22]
            let count = Int(p[2])
            let stride = withLevels.contains(p[1]) ? 4 : 1
            var cap = Capability(levels: nil, focusVoice: false)
            for i in 0..<count {
                let at = 3 + i * stride
                guard at + stride <= p.count else { break }
                if p[at] == 0x01 { cap.focusVoice = true }
                if stride == 4, p[at] == 0x00, p[at + 1] <= p[at + 2] { cap.levels = Int(p[at + 1])...Int(p[at + 2]) }
            }
            if stride == 4, cap.levels == nil, count > 0, 3 + 4 <= p.count, p[4] <= p[5] {
                cap.levels = Int(p[4])...Int(p[5])
            }
            return cap
        case .v1:
            let start: Int
            switch p[1] {
            case 0x02: start = 5 // after ncType, ncStep, asmType
            case 0x03: start = 3 // after asmType
            default: return Capability(levels: nil, focusVoice: false)
            }
            guard start < p.count else { return nil }
            var cap = Capability(levels: nil, focusVoice: false)
            for i in 0..<Int(p[start]) {
                let at = start + 1 + i * 2
                guard at + 1 < p.count else { break }
                if p[at] == 0x01 { cap.focusVoice = true }
                if p[at] == 0x00, p[at + 1] > 0 { cap.levels = 1...Int(p[at + 1]) }
            }
            return cap
        }
    }
}

// MARK: - Equalizer

struct EQPresetInfo: Equatable, Identifiable {
    let id: UInt8
    let name: String
}

enum EQMessages {
    /// Sony's names for the preset ids, used when the device sends no name (some send empty ones).
    static let names: [UInt8: String] = [
        0x00: "Off", 0x01: "Rock", 0x02: "Pop", 0x03: "Jazz", 0x04: "Dance", 0x05: "EDM",
        0x06: "R&B/Hip-Hop", 0x07: "Acoustic", 0x10: "Bright", 0x11: "Excited", 0x12: "Mellow",
        0x13: "Relaxed", 0x14: "Vocal", 0x15: "Treble Boost", 0x16: "Bass Boost", 0x17: "Speech",
        0x20: "Gaming", 0x21: "FPS 1", 0x22: "FPS 2", 0x23: "FPS 3",
        0x30: "Heavy", 0x31: "Clear", 0x32: "Hard", 0x33: "Soft",
        0xA0: "Manual", 0xA1: "Custom 1", 0xA2: "Custom 2", 0xA3: "Custom 3", 0xA4: "Custom 4", 0xA5: "Custom 5",
    ]

    static func name(_ id: UInt8) -> String {
        if let name = names[id] { return name }
        if (0xB0...0xBB).contains(id) { return "Artist \(id - 0xAF)" }
        return "Preset \(id)"
    }

    /// The preset list when a device doesn't send one: the WH-CH720N's.
    static let defaultPresets: [EQPresetInfo] = [0x00, 0x10, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17, 0xA1, 0xA2]
        .map { EQPresetInfo(id: $0, name: name($0)) }

    /// 0x01 asks for the preset names in English.
    static func getCapability(_ type: UInt8) -> [UInt8] { [0x50, type, 0x01] }
    static func get(_ type: UInt8) -> [UInt8] { [0x56, type] }
    static func getBandInfo(dialect: Dialect) -> [UInt8] { [0x5A, dialect == .v1 ? 0x01 : 0x00] }

    /// v2's type 0x03 is the ULT variant, with an extra ULT mode byte (v1's 0x03 is plain presets).
    static func isULT(_ type: UInt8, dialect: Dialect) -> Bool { dialect == .v2 && type == 0x03 }

    /// Changing only the preset: no band values (with them, some devices switch to a custom curve).
    static func setPreset(_ id: UInt8, type: UInt8, dialect: Dialect, ultMode: UInt8?) -> [UInt8] {
        isULT(type, dialect: dialect) ? [0x58, type, id, ultMode ?? 0x00, 0x00] : [0x58, type, id, 0x00]
    }

    struct Capability: Equatable {
        var bandCount: Int
        var steps: Int
        var presets: [EQPresetInfo]
    }

    /// `51 type bands steps [ULT step] count {id, str8 name}…`
    static func parseCapability(_ p: [UInt8], type: UInt8, dialect: Dialect) -> Capability? {
        guard p.count >= 5, p[0] == 0x51, p[1] == type else { return nil }
        var i = isULT(type, dialect: dialect) ? 5 : 4
        guard i < p.count else { return nil }
        let count = Int(p[i]); i += 1
        var presets: [EQPresetInfo] = []
        for _ in 0..<count {
            guard i < p.count else { break }
            let id = p[i]
            guard let label = string8(p, at: i + 1) else { break }
            i += 2 + Int(p[i + 1])
            let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
            presets.append(EQPresetInfo(id: id, name: trimmed.isEmpty ? name(id) : trimmed))
        }
        return Capability(bandCount: Int(p[2]), steps: Int(p[3]), presets: presets)
    }

    struct State: Equatable {
        var preset: UInt8
        var ultMode: UInt8?
        /// Raw step values as sent, Clear Bass (if any) first.
        var steps: [UInt8]
    }

    /// `57/59 type preset [ULT mode] count steps…`, for the device's preset-EQ inquired type
    /// (other types on the same codes, such as Clear Bass alone, have other layouts).
    static func parse(_ p: [UInt8], type: UInt8, dialect: Dialect) -> State? {
        guard p.count >= 3, p[0] == 0x57 || p[0] == 0x59, p[1] == type else { return nil }
        let ult = isULT(type, dialect: dialect)
        let countAt = ult ? 4 : 3
        var state = State(preset: p[2], ultMode: ult && p.count > 3 ? p[3] : nil, steps: [])
        if countAt < p.count, countAt + 1 + Int(p[countAt]) <= p.count {
            state.steps = Array(p[(countAt + 1)..<(countAt + 1 + Int(p[countAt]))])
        }
        return state
    }

    /// What each EQ value is: a band's frequency, or (an entry without one) Clear Bass.
    struct BandInfo: Equatable {
        /// Entries in value order: a frequency label, or nil for Clear Bass.
        var entries: [String?]
        var labels: [String] { entries.compactMap { $0 } }
    }

    /// `5B type count {kind, value (16-bit)}…`, one entry per EQ value in order. Kind 1 = Hz,
    /// 2 = kHz; other kinds have no frequency, which is Clear Bass (the WH-CH720N lists five
    /// bands, then one such entry, and sends Clear Bass as its last value).
    static func parseBandInfo(_ p: [UInt8]) -> BandInfo? {
        guard p.count >= 3, p[0] == 0x5B else { return nil }
        var entries: [String?] = []
        for i in 0..<Int(p[2]) {
            let at = 3 + i * 3
            guard at + 2 < p.count else { break }
            let value = Int(Int16(bitPattern: UInt16(p[at + 1]) << 8 | UInt16(p[at + 2])))
            switch p[at] {
            case 0x01: entries.append(value >= 1000 ? kilo(Double(value) / 1000) : "\(value)")
            case 0x02: entries.append(kilo(Double(value)))
            default: entries.append(nil)
            }
        }
        return BandInfo(entries: entries)
    }

    private static func kilo(_ k: Double) -> String {
        k == k.rounded() ? "\(Int(k))k" : String(format: "%gk", k)
    }

    /// Band values in dB, and Clear Bass if the layout has it. Six values are five bands and
    /// Clear Bass, -10…+10 dB (10 = 0 dB); other layouts are centred on their step count. Where
    /// Clear Bass sits comes from the band information; without it, six values put it first
    /// (as the devices behind Gadgetbridge's and mos9527's tests do).
    static func decibels(_ steps: [UInt8], info: BandInfo?, stepCount: Int?) -> (bands: [Int], clearBass: Int?) {
        let layout = Layout(count: steps.count, info: info, stepCount: stepCount)
        let db = steps.map { Int($0) - layout.offset }
        guard let at = layout.clearBassAt else { return (db, nil) }
        var bands = db
        let clearBass = bands.remove(at: at)
        return (bands, clearBass)
    }

    /// How a device's EQ values are laid out: the raw value for 0 dB, and where Clear Bass sits.
    struct Layout: Equatable {
        let count: Int
        /// Raw value for 0 dB; a band goes from -offset to +offset dB.
        let offset: Int
        let clearBassAt: Int?

        init(count: Int, info: BandInfo?, stepCount: Int?) {
            self.count = count
            if count == 6 { offset = 10 }
            else if let s = stepCount, s >= 3, s % 2 == 1 { offset = (s - 1) / 2 }
            else if count == 10 { offset = 6 }
            else { offset = 10 }
            if let info, info.entries.count == count {
                clearBassAt = info.entries.firstIndex { $0 == nil }
            } else if let info, info.labels.count == count {
                clearBassAt = nil
            } else {
                clearBassAt = count == 6 ? 0 : nil
            }
        }

        /// Raw values for these levels, Clear Bass put back in its place, each kept in range.
        func steps(bands: [Int], clearBass: Int?) -> [UInt8] {
            var db = bands
            if let at = clearBassAt { db.insert(clearBass ?? 0, at: min(at, db.count)) }
            return db.map { UInt8(clamping: min(max($0, -offset), offset) + offset) }
        }
    }

    /// Whether the bands can be changed: the customisable preset-EQ variants, not the presets-only one.
    static func isCustomizable(_ type: UInt8, dialect: Dialect) -> Bool {
        dialect == .v1 ? type == 0x01 : [0x00, 0x03, 0x04].contains(type)
    }

    /// Sets the band values. v2 keeps them under a custom preset (Manual, Custom 1…), as Sony's app
    /// does; v1 sends them with no preset (0xFF), as Gadgetbridge and a working WH-1000XM4 app do.
    static func setBands(_ steps: [UInt8], preset: UInt8, type: UInt8, dialect: Dialect, ultMode: UInt8?) -> [UInt8] {
        let count = UInt8(clamping: steps.count)
        if dialect == .v1 { return [0x58, type, 0xFF, count] + steps }
        if isULT(type, dialect: dialect) { return [0x58, type, preset, ultMode ?? 0x00, count] + steps }
        return [0x58, type, preset, count] + steps
    }

    /// The preset to keep a hand-made curve under: the current one if it's custom, else the
    /// device's Manual preset, else its first custom one.
    static func customPreset(current: UInt8?, available: [UInt8]) -> UInt8 {
        if let current, (0xA0...0xA5).contains(current) { return current }
        return available.first { $0 == 0xA0 } ?? available.first { (0xA1...0xA5).contains($0) } ?? 0xA0
    }

    /// Fallback band names when the device doesn't send frequencies.
    static func defaultLabels(count: Int) -> [String] {
        switch count {
        case 5: ["400", "1k", "2.5k", "6.3k", "16k"]
        case 10: ["31", "63", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"]
        default: (0..<count).map { "\($0 + 1)" }
        }
    }
}

// MARK: - Multipoint (command table 2)

/// One entry of the headphones' paired-device list.
struct PairedDevice: Identifiable, Equatable {
    let address: String
    let name: String
    let slot: UInt8   // 0 = not connected, else connection slot (1, 2)
    var connected: Bool { slot != 0 }
    var id: String { address }

    static func getList(_ type: UInt8) -> [UInt8] { [0x36, type] }
    /// Make a connected device the playback (audio source) device.
    static func switchPlayback(_ address: String) -> [UInt8] { [0x3C, 0x01] + Array(address.utf8) }
    /// action: 0 disconnect, 1 connect, 2 unpair. Result arrives as notify 0x3D.
    static func connectionControl(_ action: UInt8, _ address: String, type: UInt8) -> [UInt8] {
        [0x3C, type, action] + Array(address.utf8)
    }

    /// `37/39 type count` then per device: `<17-byte "AA:BB:…" address> <connected slot>
    /// [<3-byte class of device>] <name length> <name>`, then the slot of the playback device.
    static func parseList(_ p: [UInt8], classOfDevice: Bool = false) -> (devices: [PairedDevice], playback: UInt8?) {
        guard p.count >= 3 else { return ([], nil) }
        var out: [PairedDevice] = []
        var i = 3
        let extra = classOfDevice ? 3 : 0
        for _ in 0..<Int(p[2]) {
            guard i + 19 + extra <= p.count else { break }
            let addr = String(decoding: p[i..<(i + 17)], as: UTF8.self)
            let flag = p[i + 17]
            let len = Int(p[i + 18 + extra])
            i += 19 + extra
            guard i + len <= p.count else { break }
            out.append(PairedDevice(address: addr,
                                    name: String(decoding: p[i..<(i + len)], as: UTF8.self),
                                    slot: flag))
            i += len
        }
        return (out, i < p.count ? p[i] : nil)
    }

    /// Hex for the log, which people share when they report a problem. The device-list messages
    /// (0x37 to 0x3D) hold the names and addresses of the user's other devices: only how long.
    static func logText(_ p: [UInt8]) -> String {
        let hides = p.first.map { (0x37...0x3D).contains($0) } ?? false
        var out: [String] = []
        var hidden = 0
        for (i, byte) in p.enumerated() {
            let isText = hides && i > 0 && byte >= 0x20
            if isText { hidden += 1 }
            if hidden > 0, !isText || i == p.count - 1 { out.append("[\(hidden) hidden]"); hidden = 0 }
            if !isText { out.append(String(format: "%02X", byte)) }
        }
        return out.joined(separator: " ")
    }
}

// MARK: - Settings: auto power off, pause when taken off, DSEE, connection quality

/// Automatic power off. v2 keeps it with the power commands (0x20…0x29), v1 with the system
/// commands (0xF0…0xFD). Values: a time, "when taken off" or off; the device lists the ones it has.
enum AutoPowerOffMessages {
    static let whenTakenOff: UInt8 = 0x10
    /// Display order: off, when taken off, then shortest to longest.
    static let order: [UInt8] = [0x11, 0x10, 0x00, 0x04, 0x01, 0x02, 0x03]

    static func label(_ code: UInt8) -> String {
        switch code {
        case 0x00: "5 minutes"
        case 0x04: "15 minutes"
        case 0x01: "30 minutes"
        case 0x02: "1 hour"
        case 0x03: "3 hours"
        case 0x10: "When taken off"
        case 0x11: "Off"
        default: "Option \(code)"
        }
    }

    static func getCapability(_ type: UInt8, dialect: Dialect) -> [UInt8] { [dialect == .v1 ? 0xF0 : 0x20, type] }
    static func get(_ type: UInt8, dialect: Dialect) -> [UInt8] { [dialect == .v1 ? 0xF6 : 0x26, type] }

    /// v2 `21 type count options…`, v1 `F1 type count options…`.
    static func parseCapability(_ p: [UInt8], type: UInt8, dialect: Dialect) -> [UInt8]? {
        guard p.count >= 3, p[0] == (dialect == .v1 ? 0xF1 : 0x21), p[1] == type,
              3 + Int(p[2]) <= p.count else { return nil }
        let options = Array(p[3..<(3 + Int(p[2]))])
        return order.filter(options.contains) + options.filter { !order.contains($0) }
    }

    /// v2 `27/29 type current lastTime`, v1 `F7/F9 type 01 current lastTime`.
    static func parse(_ p: [UInt8], type: UInt8, dialect: Dialect) -> (current: UInt8, last: UInt8)? {
        switch dialect {
        case .v2:
            guard p.count >= 4, p[0] == 0x27 || p[0] == 0x29, p[1] == type else { return nil }
            return (p[2], p[3])
        case .v1:
            guard p.count >= 5, p[0] == 0xF7 || p[0] == 0xF9, p[1] == type, p[2] == 0x01 else { return nil }
            return (p[3], p[4])
        }
    }

    /// A time is sent twice; "off" and "when taken off" with 0x00 after them (as Gadgetbridge and a
    /// working WH-1000XM4 client do). Note: that client found the WH-1000XM4 (firmware 2.7.1)
    /// ignores the timed options.
    static func set(_ code: UInt8, type: UInt8, dialect: Dialect) -> [UInt8] {
        let second: UInt8 = code <= 0x04 ? code : 0x00
        return dialect == .v1 ? [0xF8, type, 0x01, code, second] : [0x28, type, code, second]
    }
}

/// Pause playback when the headphones are taken off.
enum PauseMessages {
    static func get(_ type: UInt8) -> [UInt8] { [0xF6, type] }

    /// v2 `F7/F9 type value` (0 = on), v1 `F7/F9 type 00 value` (1 = on).
    static func parse(_ p: [UInt8], type: UInt8, dialect: Dialect) -> Bool? {
        guard p.count >= 3, p[0] == 0xF7 || p[0] == 0xF9, p[1] == type else { return nil }
        if dialect == .v2 { return p[2] == 0x00 }
        return p.count >= 4 ? p[3] == 0x01 : nil
    }

    static func set(_ on: Bool, type: UInt8, dialect: Dialect) -> [UInt8] {
        dialect == .v2 ? [0xF8, type, on ? 0x00 : 0x01] : [0xF8, type, 0x00, on ? 0x01 : 0x00]
    }
}

/// DSEE, Sony's upscaling of compressed music: automatic or off.
enum DSEEMessages {
    static func getCapability(_ type: UInt8) -> [UInt8] { [0xE0, type] }
    static func get(_ type: UInt8) -> [UInt8] { [0xE6, type] }

    /// `E1 type kind…`: which DSEE the device has, for its name.
    static func parseName(_ p: [UInt8], type: UInt8) -> String? {
        guard p.count >= 3, p[0] == 0xE1, p[1] == type else { return nil }
        switch p[2] {
        case 0x00: return "DSEE HX"
        case 0x02: return "DSEE Extreme"
        case 0x03: return "DSEE Ultimate"
        default: return "DSEE"
        }
    }

    /// v2 `E7/E9 type value`, v1 `E7/E9 type 00 value`; 1 = automatic.
    static func parse(_ p: [UInt8], type: UInt8, dialect: Dialect) -> Bool? {
        guard p.count >= 3, p[0] == 0xE7 || p[0] == 0xE9, p[1] == type else { return nil }
        if dialect == .v2 { return p[2] == 0x01 }
        return p.count >= 4 ? p[3] == 0x01 : nil
    }

    static func set(_ on: Bool, type: UInt8, dialect: Dialect) -> [UInt8] {
        dialect == .v2 ? [0xE8, type, on ? 0x01 : 0x00] : [0xE8, type, 0x00, on ? 0x01 : 0x00]
    }
}

/// Sound quality or a stable connection (and on some devices, low latency).
enum ConnectionModeMessages {
    static let soundQuality: UInt8 = 0x00
    static let stableConnection: UInt8 = 0x01

    static func label(_ mode: UInt8) -> String {
        switch mode {
        case 0x00: "Sound quality"
        case 0x01: "Stable connection"
        case 0x02: "Low latency"
        default: "Mode \(mode)"
        }
    }

    static func get(_ type: UInt8) -> [UInt8] { [0xE6, type] }
    static func getCapability(_ type: UInt8) -> [UInt8] { [0xE0, type] }

    /// v2 type 0x05 lists its modes: `E1 05 count modes…`.
    static func parseModes(_ p: [UInt8], type: UInt8) -> [UInt8]? {
        guard type == 0x05, p.count >= 3, p[0] == 0xE1, p[1] == type, 3 + Int(p[2]) <= p.count else { return nil }
        return Array(p[3..<(3 + Int(p[2]))])
    }

    /// v2 `E7/E9 type mode`, v1 `E7/E9 type 00 mode`.
    static func parse(_ p: [UInt8], type: UInt8, dialect: Dialect) -> UInt8? {
        guard p.count >= 3, p[0] == 0xE7 || p[0] == 0xE9, p[1] == type else { return nil }
        if dialect == .v2 { return p[2] }
        return p.count >= 4 ? p[3] : nil
    }

    static func set(_ mode: UInt8, type: UInt8, dialect: Dialect) -> [UInt8] {
        switch dialect {
        case .v1: return [0xE8, type, 0x00, mode]
        // Type 0x05 takes a second value; Sony's app sends 0x01 (mos9527).
        case .v2: return type == 0x05 ? [0xE8, type, mode, 0x01] : [0xE8, type, mode]
        }
    }
}

/// Questions the headphones ask before some changes take effect ("this will disconnect…").
enum AlertMessages {
    /// The "yes" to a `99 type message action` alert, or nil if it isn't one that asks (action 0
    /// only informs). The alert type is 0x00 on v2 and 0x01 on v1.
    static func answer(to p: [UInt8], dialect: Dialect) -> [UInt8]? {
        let type: UInt8 = dialect == .v1 ? 0x01 : 0x00
        guard p.count >= 4, p[0] == 0x99, p[1] == type, p[3] != 0x00 else { return nil }
        return [0x98, type, p[2], 0x01]
    }
}
