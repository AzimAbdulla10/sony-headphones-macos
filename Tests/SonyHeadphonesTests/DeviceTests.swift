import Testing
@testable import SonyHeadphones

/// Discovery: telling the dialects apart and reading what a device says about itself.
/// Replies are the ones documented from real devices (Gadgetbridge, mos9527's device notes).
struct DiscoveryTests {
    @Test func tellsV1FromV2ByTheReplyLength() {
        #expect(Discovery.protocolInfo([0x01, 0x00, 0x40, 0x10]) == .init(dialect: .v1, version: 0x4010, table2: false))
        // WF-C700N: version 0x03000015, both tables.
        #expect(Discovery.protocolInfo([0x01, 0x00, 0x03, 0x00, 0x00, 0x15, 0x00, 0x00])
            == .init(dialect: .v2, version: 0x0300_0015, table2: true))
        // Table 2 flag 0x01 = not supported.
        #expect(Discovery.protocolInfo([0x01, 0x00, 0x03, 0x00, 0x00, 0x00, 0x00, 0x01])?.table2 == false)
        #expect(Discovery.protocolInfo([0x01, 0x00, 0x03]) == nil)
        #expect(Discovery.protocolInfo([0x23, 0x00, 0x40, 0x10]) == nil)
    }

    @Test func readsModelNameColourAndFirmware() {
        #expect(Discovery.deviceInfo([0x05, 0x01, 13] + Array("LinkBuds Clip".utf8)) == .modelName("LinkBuds Clip"))
        #expect(Discovery.deviceInfo([0x05, 0x03, 0x60, 0x05]) == .seriesAndColor(series: 0x60, color: 0x05))
        #expect(Discovery.deviceInfo([0x05, 0x02, 5] + Array("2.0.7".utf8)) == .firmware("2.0.7"))
        #expect(Discovery.deviceInfo([0x05, 0x01, 20, 0x41]) == nil) // name runs past the end
    }

    @Test func readsFunctionListsInBothLayouts() {
        // v1: one byte per function.
        #expect(Discovery.supportedFunctions([0x07, 0x00, 3, 0x11, 0x62, 0x51], dialect: .v1) == [0x11, 0x62, 0x51])
        // v2: (function, priority) pairs.
        #expect(Discovery.supportedFunctions([0x07, 0x00, 2, 0x20, 0x00, 0x6B, 0x01], dialect: .v2) == [0x20, 0x6B])
    }
}

/// Features worked out from the function lists of real devices (mos9527 docs/device-support).
struct FeatureTests {
    /// Captured from a WH-CH720N (firmware with protocol version 0x03001002).
    @Test func wHCH720NAsCaptured() {
        let t1 = Discovery.supportedFunctions([0x07, 0x00, 0x17, 0x10, 0xFF, 0x12, 0xFF, 0x13, 0xFF, 0x14, 0xFF, 0x20, 0xFF,
                                               0x23, 0xFF, 0x24, 0x21, 0x27, 0xFF, 0x32, 0x26, 0x50, 0x09, 0x69, 0x1D, 0x6B, 0x04,
                                               0x70, 0x01, 0x93, 0xFF, 0xF4, 0x18, 0x90, 0xFF, 0xA1, 0x0D, 0xC1, 0xFF, 0xC2, 0xFF,
                                               0xD1, 0x16, 0xE1, 0x11, 0xE2, 0x14, 0xF9, 0x27], dialect: .v2) ?? []
        let t2 = Discovery.supportedFunctions([0x07, 0x00, 0x03, 0x30, 0x02, 0x31, 0xFF, 0x41, 0x25], dialect: .v2) ?? []
        #expect(Discovery.protocolInfo([0x01, 0x00, 0x03, 0x00, 0x10, 0x02, 0x00, 0x00])?.table2 == true)
        let f = DeviceFeatures(dialect: .v2, table1: t1, table2: t2)
        #expect(f.battery == .init(single: 0x00, leftRight: nil, cradle: nil))
        #expect(f.noise == .init(inquiredType: 0x17, hasCancelling: true, hasAmbient: true, hasLevel: true))
        #expect(f.equalizer == .init(inquiredType: 0x00))
        #expect(f.multipoint == .init(inquiredType: 0x00, classOfDevice: false, canSwitch: true, canConnect: true))
        // Auto power off, DSEE and connection quality, but not pause when taken off.
        #expect(f.autoPowerOff == 0x04)
        #expect(f.dsee == 0x01)
        #expect(f.connectionMode == 0x00)
        #expect(f.pauseWhenTakenOff == nil)
        let presets = EQMessages.parseCapability([0x51, 0x00, 0x06, 0x15, 0x0C, 0x00, 0x00, 0x10, 0x00, 0x11, 0x00, 0x12, 0x00,
                                                  0x13, 0x00, 0x14, 0x00, 0x15, 0x00, 0x16, 0x00, 0x17, 0x00, 0xA0, 0x00,
                                                  0xA1, 0x00, 0xA2, 0x00], type: 0x00, dialect: .v2)?.presets
        #expect(presets?.count == 12)
        #expect(presets?.last?.name == "Custom 2")
        #expect(Discovery.deviceInfo([0x05, 0x03, 0x50, 0x01]) == .seriesAndColor(series: 0x50, color: 0x01))
    }

    @Test func wfC700N() {
        let t1: Set<UInt8> = [0x10, 0x11, 0x12, 0x13, 0x14, 0x17, 0x21, 0x23, 0x24, 0x27, 0x2A, 0x32, 0x50, 0x6B,
                              0x70, 0x90, 0xA1, 0xC1, 0xC2, 0xE1, 0xE2, 0xD1, 0xF3]
        let f = DeviceFeatures(dialect: .v2, table1: t1, table2: [0x41, 0x30, 0x31, 0xF1])
        #expect(f.battery == .init(single: nil, leftRight: 0x01, cradle: 0x0A))
        #expect(f.noise == .init(inquiredType: 0x17, hasCancelling: true, hasAmbient: true, hasLevel: true))
        #expect(f.equalizer == .init(inquiredType: 0x00))
        #expect(f.multipoint == .init(inquiredType: 0x00, classOfDevice: false, canSwitch: true, canConnect: true))
    }

    @Test func linkBudsClipHasNoNoiseControl() {
        let t1: Set<UInt8> = [0x10, 0x11, 0x12, 0x13, 0x14, 0x15, 0x17, 0x19, 0x23, 0x27, 0x29, 0x2A, 0x32, 0x50,
                              0x90, 0xA1, 0xB2, 0xB8, 0xC1, 0xD2, 0xD3, 0xE1, 0xE2, 0xEB, 0xE6, 0xE8, 0xE9, 0xF3, 0xFA, 0xFD]
        let f = DeviceFeatures(dialect: .v2, table1: t1, table2: [0x31, 0x32, 0x42, 0x51, 0xF1, 0xF2, 0xF8])
        #expect(f.noise == nil)
        #expect(f.battery == .init(single: nil, leftRight: 0x09, cradle: 0x0A))
        #expect(f.multipoint == .init(inquiredType: 0x02, classOfDevice: true, canSwitch: true, canConnect: true))
    }

    @Test func wh1000XM3OnV1() {
        let t1: Set<UInt8> = [0x11, 0xC1, 0x12, 0x13, 0x14, 0x30, 0x71, 0x62, 0x81, 0x42, 0x41, 0x51, 0xA1, 0xE1, 0xE2,
                              0xD1, 0xD2, 0xF4, 0x39]
        let f = DeviceFeatures(dialect: .v1, table1: t1, table2: [])
        #expect(f.battery == .init(single: 0x00, leftRight: nil, cradle: nil))
        #expect(f.noise == .init(inquiredType: 0x02, hasCancelling: true, hasAmbient: true, hasLevel: true))
        #expect(f.equalizer == .init(inquiredType: 0x01))
        #expect(f.multipoint == nil)
    }

    @Test func ambientOnlyEarbuds() {
        let f = DeviceFeatures(dialect: .v2, table1: [0x21, 0x22, 0x67], table2: [])
        #expect(f.noise == .init(inquiredType: 0x22, hasCancelling: false, hasAmbient: true, hasLevel: true))
    }

    @Test func fallbackFollowsTheDeviceType() {
        #expect(DeviceFeatures.fallback(dialect: .v2, earbuds: true, table2: false).battery == .init(single: nil, leftRight: 0x01, cradle: 0x02))
        #expect(DeviceFeatures.fallback(dialect: .v1, earbuds: false, table2: false).noise?.inquiredType == 0x02)
    }
}

struct BatteryTests {
    @Test func headphones() {
        let parts = BatteryMessages.parse([0x25, 0x00, 0x46, 0x01], dialect: .v2)
        #expect(parts?.count == 1)
        #expect(parts?.first?.0 == .single)
        #expect(parts?.first?.1 == BatteryReading(level: 70, charging: true))
    }

    @Test func earbudsAndCase() {
        let buds = BatteryMessages.parse([0x23, 0x09, 0x50, 0x00, 0x00, 0x00, 0x14, 0x14], dialect: .v2)
        #expect(buds?.map(\.0) == [.left, .right])
        #expect(buds?[0].1 == BatteryReading(level: 80, charging: false))
        #expect(buds?[1].1 == nil) // 0 = that bud isn't reporting
        let cradle = BatteryMessages.parse([0x23, 0x0A, 0x3C, 0x01, 0x1E], dialect: .v2)
        #expect(cradle?.first?.0 == .cradle)
        #expect(cradle?.first?.1 == BatteryReading(level: 60, charging: true))
    }

    @Test func v1UsesItsOwnCodes() {
        #expect(BatteryMessages.get(0x00, dialect: .v1) == [0x10, 0x00])
        #expect(BatteryMessages.get(0x00, dialect: .v2) == [0x22, 0x00])
        #expect(BatteryMessages.parse([0x11, 0x00, 0x32, 0x00], dialect: .v1)?.first?.1?.level == 50)
        #expect(BatteryMessages.parse([0x23, 0x00, 0x32, 0x00], dialect: .v1) == nil)
    }
}

struct NoiseTests {
    private func state(_ mode: NoiseMode, voice: Bool = false, level: Int = 20) -> NoiseState {
        NoiseState(mode: mode, focusVoice: voice, level: level)
    }

    /// The messages the app has always sent the WH-CH720N.
    @Test func wHCH720N() {
        #expect(NoiseMessages.set(state(.off), type: 0x17, dialect: .v2, previous: nil) == [0x68, 0x17, 0x01, 0x00, 0x00, 0x00, 20])
        #expect(NoiseMessages.set(state(.cancel), type: 0x17, dialect: .v2, previous: nil) == [0x68, 0x17, 0x01, 0x01, 0x00, 0x00, 20])
        #expect(NoiseMessages.set(state(.ambient, voice: true, level: 7), type: 0x17, dialect: .v2, previous: nil)
            == [0x68, 0x17, 0x01, 0x01, 0x01, 0x01, 7])
        #expect(NoiseMessages.parse([0x69, 0x17, 0x01, 0x01, 0x01, 0x00, 0x0E], dialect: .v2) == state(.ambient, level: 14))
        #expect(NoiseMessages.parse([0x67, 0x17, 0x01, 0x00, 0x00, 0x00, 0x14], dialect: .v2)?.mode == .off)
    }

    /// Gadgetbridge's 7-byte form of type 0x15 (WH-1000XM5), and the 8-byte form with an NC value,
    /// whose value is kept.
    @Test func type15InBothForms() {
        #expect(NoiseMessages.set(state(.ambient), type: 0x15, dialect: .v2, previous: nil) == [0x68, 0x15, 0x01, 0x01, 0x01, 0x00, 0x14])
        let eightByte: [UInt8] = [0x67, 0x15, 0x01, 0x01, 0x00, 0x02, 0x00, 0x14]
        #expect(NoiseMessages.parse(eightByte, dialect: .v2) == state(.cancel))
        #expect(NoiseMessages.set(state(.ambient), type: 0x15, dialect: .v2, previous: eightByte)
            == [0x68, 0x15, 0x01, 0x01, 0x01, 0x02, 0x00, 0x14])
    }

    @Test func ncValueSelectsAmbientWhereThereIsNoModeField() {
        let previous: [UInt8] = [0x67, 0x14, 0x01, 0x01, 0x01, 0x00, 0x05]
        #expect(NoiseMessages.parse(previous, dialect: .v2)?.mode == .cancel)
        #expect(NoiseMessages.set(state(.ambient, level: 5), type: 0x14, dialect: .v2, previous: previous)
            == [0x68, 0x14, 0x01, 0x01, 0x00, 0x00, 0x05])
        #expect(NoiseMessages.set(state(.cancel, level: 5), type: 0x14, dialect: .v2, previous: previous)
            == [0x68, 0x14, 0x01, 0x01, 0x01, 0x00, 0x05])
    }

    @Test func ambientOnly() {
        #expect(NoiseMessages.parse([0x67, 0x22, 0x01, 0x01, 0x00, 0x0A], dialect: .v2) == state(.ambient, level: 10))
        #expect(NoiseMessages.set(state(.off, level: 10), type: 0x22, dialect: .v2, previous: nil) == [0x68, 0x22, 0x01, 0x00, 0x00, 0x0A])
    }

    /// Gadgetbridge's v1 test vectors, without and with wind noise reduction.
    @Test func v1() {
        #expect(NoiseMessages.set(state(.ambient, level: 10), type: 0x02, dialect: .v1, previous: nil)
            == [0x68, 0x02, 0x11, 0x00, 0x00, 0x01, 0x00, 0x0A])
        #expect(NoiseMessages.set(state(.cancel, level: 10), type: 0x02, dialect: .v1, previous: nil)
            == [0x68, 0x02, 0x11, 0x00, 0x01, 0x01, 0x00, 0x00])
        #expect(NoiseMessages.set(state(.off, level: 5), type: 0x02, dialect: .v1, previous: nil)
            == [0x68, 0x02, 0x00, 0x00, 0x00, 0x01, 0x00, 0x05])
        let dualSingle: [UInt8] = [0x69, 0x02, 0x01, 0x02, 0x02, 0x01, 0x00, 0x00]
        #expect(NoiseMessages.parse(dualSingle, dialect: .v1)?.mode == .cancel)
        #expect(NoiseMessages.set(state(.cancel), type: 0x02, dialect: .v1, previous: dualSingle)
            == [0x68, 0x02, 0x11, 0x02, 0x02, 0x01, 0x00, 0x00])
        #expect(NoiseMessages.set(state(.ambient, voice: true, level: 15), type: 0x02, dialect: .v1, previous: dualSingle)
            == [0x68, 0x02, 0x11, 0x02, 0x00, 0x01, 0x01, 0x0F])
        #expect(NoiseMessages.parse([0x69, 0x02, 0x01, 0x02, 0x00, 0x01, 0x01, 0x0F], dialect: .v1) == state(.ambient, voice: true, level: 15))
        #expect(NoiseMessages.parse([0x69, 0x02, 0x00, 0x02, 0x00, 0x01, 0x00, 0x05], dialect: .v1)?.mode == .off)
    }

    @Test func nextModeGoesRoundTheOnesTheDeviceHas() {
        #expect(NoiseMode.cancel.next(in: [.cancel, .ambient, .off]) == .ambient)
        #expect(NoiseMode.off.next(in: [.cancel, .ambient, .off]) == .cancel)
        #expect(NoiseMode.off.next(in: [.ambient, .off]) == .ambient)
        #expect(NoiseMode.off.next(in: []) == .off)
    }

    @Test func levelRangeAndVoiceFromTheCapability() {
        #expect(NoiseMessages.parseCapability([0x61, 0x17, 0x02, 0x00, 0x01, 0x14, 0x01, 0x01, 0x01, 0x14, 0x01], dialect: .v2)
            == .init(levels: 1...20, focusVoice: true))
        #expect(NoiseMessages.parseCapability([0x61, 0x02, 0x02, 0x01, 0x01, 0x02, 0x00, 0x14, 0x01, 0x14], dialect: .v1)
            == .init(levels: 1...20, focusVoice: true))
    }
}

struct EqualizerTests {
    @Test func presetListWithNamesAndFallbacks() {
        let p: [UInt8] = [0x51, 0x00, 0x05, 0x15, 0x03, 0x00, 0x03] + Array("Off".utf8) + [0x10, 0x06] + Array("Bright".utf8) + [0xA1, 0x00]
        let cap = EQMessages.parseCapability(p, type: 0x00, dialect: .v2)
        #expect(cap?.bandCount == 5)
        #expect(cap?.steps == 21)
        #expect(cap?.presets.map(\.name) == ["Off", "Bright", "Custom 1"]) // empty name → Sony's
        #expect(EQMessages.parseCapability(p, type: 0x01, dialect: .v2) == nil)
    }

    /// Treble Boost as Gadgetbridge's test device reports it, with no band information: Clear
    /// Bass comes first.
    @Test func clearBassFirstWithoutBandInfo() {
        let state = EQMessages.parse([0x59, 0x00, 0x15, 0x06, 0x0A, 0x0A, 0x0A, 0x0C, 0x10, 0x14], type: 0x00, dialect: .v2)
        #expect(state?.preset == 0x15)
        let db = EQMessages.decibels(state?.steps ?? [], info: nil, stepCount: nil)
        #expect(db.clearBass == 0)
        #expect(db.bands == [0, 0, 2, 6, 10])
        // Bass Boost: +7 Clear Bass only.
        #expect(EQMessages.decibels([0x11, 0x0A, 0x0A, 0x0A, 0x0A, 0x0A], info: nil, stepCount: nil).clearBass == 7)
    }

    /// Captured from a WH-CH720N: its band information lists five frequencies then an entry
    /// without one, and Speech comes back with Clear Bass last.
    @Test func wHCH720NClearBassLast() {
        let info = EQMessages.parseBandInfo([0x5B, 0x00, 0x06, 0x01, 0x01, 0x90, 0x01, 0x03, 0xE8, 0x01, 0x09, 0xC4,
                                             0x01, 0x18, 0x9C, 0x02, 0x00, 0x10, 0x00, 0x00, 0x01])
        #expect(info?.labels == ["400", "1k", "2.5k", "6.3k", "16k"])
        let speech = EQMessages.parse([0x57, 0x00, 0x17, 0x06, 0x0E, 0x0D, 0x0B, 0x0C, 0x00, 0x00], type: 0x00, dialect: .v2)
        let db = EQMessages.decibels(speech?.steps ?? [], info: info, stepCount: 21)
        #expect(db.bands == [4, 3, 1, 2, -10])
        #expect(db.clearBass == -10)
    }

    @Test func tenBandsWithoutClearBass() {
        let info = EQMessages.BandInfo(entries: ["31", "63", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"])
        let db = EQMessages.decibels([6, 7, 8, 9, 10, 11, 12, 6, 0, 6], info: info, stepCount: 13)
        #expect(db.clearBass == nil)
        #expect(db.bands == [0, 1, 2, 3, 4, 5, 6, 0, -6, 0])
    }

    @Test func settingAPresetSendsNoBands() {
        #expect(EQMessages.setPreset(0x10, type: 0x00, dialect: .v2, ultMode: nil) == [0x58, 0x00, 0x10, 0x00])
        #expect(EQMessages.setPreset(0x10, type: 0x01, dialect: .v1, ultMode: nil) == [0x58, 0x01, 0x10, 0x00])
        #expect(EQMessages.setPreset(0x10, type: 0x03, dialect: .v2, ultMode: 0x01) == [0x58, 0x03, 0x10, 0x01, 0x00])
        // v1's 0x03 is plain presets, not the ULT variant.
        #expect(EQMessages.setPreset(0x10, type: 0x03, dialect: .v1, ultMode: 0x01) == [0x58, 0x03, 0x10, 0x00])
    }

    /// Gadgetbridge's custom-band test vectors: v2 `58 00 A0 06 CB…`, v1 `58 01 FF 06 CB…`, with
    /// Clear Bass first on those devices.
    @Test func writingCustomBands() {
        let layout = EQMessages.Layout(count: 6, info: nil, stepCount: nil)
        let v2 = layout.steps(bands: [0, 1, 2, 3, 5], clearBass: -6)
        #expect(EQMessages.setBands(v2, preset: 0xA0, type: 0x00, dialect: .v2, ultMode: nil)
            == [0x58, 0x00, 0xA0, 0x06, 0x04, 0x0A, 0x0B, 0x0C, 0x0D, 0x0F])
        let v1 = layout.steps(bands: [-3, -7, 0, 2, 9], clearBass: 7)
        #expect(EQMessages.setBands(v1, preset: 0xA1, type: 0x01, dialect: .v1, ultMode: nil)
            == [0x58, 0x01, 0xFF, 0x06, 0x11, 0x07, 0x03, 0x0A, 0x0C, 0x13])
    }

    /// The WH-CH720N puts Clear Bass last; values out of range are clamped.
    @Test func clearBassGoesBackInItsPlace() {
        let info = EQMessages.BandInfo(entries: ["400", "1k", "2.5k", "6.3k", "16k", nil])
        let layout = EQMessages.Layout(count: 6, info: info, stepCount: 21)
        #expect(layout.clearBassAt == 5)
        #expect(layout.steps(bands: [4, 3, 1, 2, -12], clearBass: 10) == [0x0E, 0x0D, 0x0B, 0x0C, 0x00, 0x14])
        // Round trip with the decoder.
        let steps = layout.steps(bands: [1, -2, 3, -4, 5], clearBass: -1)
        let db = EQMessages.decibels(steps, info: info, stepCount: 21)
        #expect(db.bands == [1, -2, 3, -4, 5])
        #expect(db.clearBass == -1)
    }

    @Test func whichPresetKeepsACustomCurve() {
        #expect(EQMessages.customPreset(current: 0xA2, available: [0x00, 0xA0, 0xA1, 0xA2]) == 0xA2)
        #expect(EQMessages.customPreset(current: 0x15, available: [0x00, 0xA0, 0xA1, 0xA2]) == 0xA0)
        #expect(EQMessages.customPreset(current: 0x15, available: [0x00, 0x10, 0xA1, 0xA2]) == 0xA1)
        #expect(EQMessages.isCustomizable(0x00, dialect: .v2))
        #expect(!EQMessages.isCustomizable(0x02, dialect: .v2))
        #expect(!EQMessages.isCustomizable(0x03, dialect: .v1))
    }

    @Test func bandFrequencies() {
        let p: [UInt8] = [0x5B, 0x00, 3, 0x01, 0x01, 0x90, 0x01, 0x03, 0xE8, 0x01, 0x09, 0xC4]
        #expect(EQMessages.parseBandInfo(p)?.labels == ["400", "1k", "2.5k"])
    }
}

struct CatalogTests {
    @Test func findsModelsByTheirNames() {
        #expect(ModelCatalog.model(named: "WH-CH720N")?.name == "WH-CH720N")
        #expect(ModelCatalog.model(named: "LinkBuds S")?.name == "LinkBuds S")
        #expect(ModelCatalog.model(named: "LinkBuds")?.name == "LinkBuds")
        #expect(ModelCatalog.model(named: "WH-H910N (h.ear)")?.name == "WH-H910N")
        #expect(ModelCatalog.model(named: "WH-1000XM4C")?.name == "WH-1000XM4C")
        #expect(ModelCatalog.model(named: "Jo's WH-1000XM4")?.name == "WH-1000XM4")
        #expect(ModelCatalog.model(named: "WF-LS900N")?.name == "LinkBuds S")
        #expect(ModelCatalog.model(named: "AirPods Pro") == nil)
        #expect(ModelCatalog.isLEName("LE_WH-1000XM4"))
        #expect(ModelCatalog.model(named: "Jo's LinkBuds")?.name == "LinkBuds")
        #expect(ModelCatalog.model(named: "WH-1000XM4 (work)")?.name == "WH-1000XM4")
        #expect(ModelCatalog.model(named: "Jo's WH-H910N (h.ear)")?.name == "WH-H910N")
    }

    /// Models the catalog doesn't know must not get another model's picture.
    @Test func unknownModelsAndSpeakersAreNotMistaken() {
        for name in ["WF-1000XM7", "WI-1000XM3", "WH-1000XM7", "LinkBuds Pro", "LinkBuds Speaker", "ULT FIELD 1", "SRS-NS7"] {
            #expect(ModelCatalog.model(named: name) == nil, "\(name)")
        }
        #expect(ModelCatalog.isSpeaker("LinkBuds Speaker"))
        #expect(!ModelCatalog.isSpeaker("LinkBuds S"))
        // Every known model is still found by each of its names, and none is taken for a speaker.
        for model in ModelCatalog.all {
            for name in [model.name] + model.aliases { #expect(ModelCatalog.model(named: name) == model, "\(name)") }
        }
    }

    @Test func typesFollowTheModel() {
        #expect(ModelCatalog.model(named: "WF-C700N")?.form == .earbuds)
        #expect(ModelCatalog.model(named: "WI-C100")?.form == .neckband)
        #expect(ModelCatalog.model(named: "ULT WEAR")?.form == .headphones)
    }

    @Test func picksThePictureForTheColour() {
        let model = ModelCatalog.model(named: "WH-CH720N")
        #expect(model?.picture(color: 0x05) == "5bd19958-cede-43f8-a0ea-27a9527dfd6c") // blue
        #expect(model?.picture(color: 0x15) == "5bd19958-cede-43f8-a0ea-27a9527dfd6c") // second shade of blue
        #expect(model?.picture(color: 0x0E) == model?.picture(color: 0x00)) // unknown colour: the main picture
        #expect(model?.picture(color: nil) == "c26f383f-79e9-4b97-84a3-29bb4007598d")
    }

    @Test func everyModelHasAPicture() {
        for model in ModelCatalog.all { #expect(model.picture(color: nil) != nil, "\(model.name)") }
    }
}

struct SettingsTests {
    @Test func featuresPerDialect() {
        let v2 = DeviceFeatures(dialect: .v2, table1: [0x25, 0xF1, 0xED, 0xE7], table2: [])
        #expect(v2.autoPowerOff == 0x05)
        #expect(v2.pauseWhenTakenOff == 0x01)
        #expect(v2.dsee == 0x0B)
        #expect(v2.connectionMode == 0x05)
        let v1 = DeviceFeatures(dialect: .v1, table1: [0xF4, 0xF3, 0xE2, 0xE1], table2: [])
        #expect(v1.autoPowerOff == 0x04)
        #expect(v1.pauseWhenTakenOff == 0x03)
        #expect(v1.dsee == 0x02)
        #expect(v1.connectionMode == 0x01)
        #expect(!DeviceFeatures(dialect: .v2, table1: [0x20], table2: []).hasSettings)
    }

    @Test func autoPowerOff() {
        #expect(AutoPowerOffMessages.parseCapability([0x21, 0x04, 0x05, 0x00, 0x01, 0x02, 0x03, 0x11], type: 0x04, dialect: .v2)
            == [0x11, 0x00, 0x01, 0x02, 0x03])
        #expect(AutoPowerOffMessages.parse([0x29, 0x04, 0x02, 0x02], type: 0x04, dialect: .v2)! == (0x02, 0x02))
        // Gadgetbridge's values: 1 hour = 02 02, off = 11 00, when taken off = 10 00.
        #expect(AutoPowerOffMessages.set(0x02, type: 0x04, dialect: .v2) == [0x28, 0x04, 0x02, 0x02])
        #expect(AutoPowerOffMessages.set(0x11, type: 0x04, dialect: .v2) == [0x28, 0x04, 0x11, 0x00])
        #expect(AutoPowerOffMessages.set(0x10, type: 0x05, dialect: .v2) == [0x28, 0x05, 0x10, 0x00])
        // v1 as a working WH-1000XM4 client sends it.
        #expect(AutoPowerOffMessages.set(0x10, type: 0x04, dialect: .v1) == [0xF8, 0x04, 0x01, 0x10, 0x00])
        #expect(AutoPowerOffMessages.parse([0xF7, 0x04, 0x01, 0x01, 0x01], type: 0x04, dialect: .v1)! == (0x01, 0x01))
        // "When taken off", as a WH-1000XM4 reports it.
        #expect(AutoPowerOffMessages.parse([0xF9, 0x04, 0x01, 0x10, 0x00], type: 0x04, dialect: .v1)! == (0x10, 0x00))
        // Battery replies on the same device are not mistaken for it.
        #expect(AutoPowerOffMessages.parse([0x23, 0x00, 0x50, 0x00], type: 0x04, dialect: .v2) == nil)
    }

    /// Captured from a WH-CH720N: auto power off at 15 minutes, DSEE on, stable connection.
    @Test func wHCH720NAsCaptured() {
        #expect(AutoPowerOffMessages.parseCapability([0x21, 0x04, 0x05, 0x04, 0x01, 0x02, 0x03, 0x11], type: 0x04, dialect: .v2)
            == [0x11, 0x04, 0x01, 0x02, 0x03])
        #expect(AutoPowerOffMessages.parse([0x27, 0x04, 0x04, 0x04], type: 0x04, dialect: .v2)! == (0x04, 0x04))
        #expect(DSEEMessages.parseName([0xE1, 0x01, 0x01], type: 0x01) == "DSEE")
        #expect(DSEEMessages.parse([0xE7, 0x01, 0x01], type: 0x01, dialect: .v2) == true)
        #expect(ConnectionModeMessages.parse([0xE7, 0x00, 0x01], type: 0x00, dialect: .v2) == ConnectionModeMessages.stableConnection)
    }

    @Test func pauseWhenTakenOff() {
        #expect(PauseMessages.parse([0xF9, 0x01, 0x00], type: 0x01, dialect: .v2) == true)
        #expect(PauseMessages.set(false, type: 0x01, dialect: .v2) == [0xF8, 0x01, 0x01])
        #expect(PauseMessages.parse([0xF7, 0x03, 0x00, 0x01], type: 0x03, dialect: .v1) == true)
        #expect(PauseMessages.set(true, type: 0x03, dialect: .v1) == [0xF8, 0x03, 0x00, 0x01])
    }

    @Test func dsee() {
        // Gadgetbridge's v2 test vector: DSEE on = E8 01 01.
        #expect(DSEEMessages.set(true, type: 0x01, dialect: .v2) == [0xE8, 0x01, 0x01])
        #expect(DSEEMessages.parse([0xE9, 0x01, 0x00], type: 0x01, dialect: .v2) == false)
        #expect(DSEEMessages.parseName([0xE1, 0x01, 0x02], type: 0x01) == "DSEE Extreme")
        #expect(DSEEMessages.set(true, type: 0x02, dialect: .v1) == [0xE8, 0x02, 0x00, 0x01])
        #expect(DSEEMessages.parse([0xE7, 0x02, 0x00, 0x01], type: 0x02, dialect: .v1) == true)
    }

    @Test func connectionMode() {
        #expect(ConnectionModeMessages.parse([0xE7, 0x00, 0x01], type: 0x00, dialect: .v2) == 0x01)
        #expect(ConnectionModeMessages.set(0x00, type: 0x00, dialect: .v2) == [0xE8, 0x00, 0x00])
        #expect(ConnectionModeMessages.set(0x01, type: 0x05, dialect: .v2) == [0xE8, 0x05, 0x01, 0x01])
        #expect(ConnectionModeMessages.parseModes([0xE1, 0x05, 0x03, 0x00, 0x01, 0x02, 0x00], type: 0x05) == [0x00, 0x01, 0x02])
        #expect(ConnectionModeMessages.set(0x01, type: 0x01, dialect: .v1) == [0xE8, 0x01, 0x00, 0x01])
        // On v2, DSEE (type 0x01) and connection quality (type 0x00) share the same codes.
        #expect(ConnectionModeMessages.parse([0xE7, 0x01, 0x01], type: 0x00, dialect: .v2) == nil)
    }
}

struct LowBatteryTests {
    private func warnings(_ readings: [(Int, Bool)]) -> [Bool] {
        var watch = LowBatteryWatch()
        return readings.map { watch.warns(level: $0.0, charging: $0.1) }
    }

    @Test func warnsOnceAtEachThreshold() {
        #expect(warnings([(60, false), (20, false), (19, false), (21, false), (18, false), (10, false), (5, false)])
            == [false, true, false, false, false, true, false])
    }

    @Test func startsOverAfterCharging() {
        #expect(warnings([(15, false), (15, true), (15, false)]) == [true, false, true])
        #expect(warnings([(8, false), (9, false), (90, false), (20, false)]) == [true, false, false, true])
    }
}

struct UpdateTests {
    @Test func comparesVersionsByNumber() {
        #expect(Updates.isNewer("v1.5", than: "1.4"))
        #expect(Updates.isNewer("v1.10", than: "1.9"))
        #expect(Updates.isNewer("v1.4.1", than: "1.4"))
        #expect(!Updates.isNewer("v1.4.0", than: "1.4"))
        #expect(!Updates.isNewer("v1.4", than: "1.5"))
        #expect(!Updates.isNewer("nightly", than: "1.4"))
        #expect(!Updates.isNewer("v1.5", than: ""))
    }
}
