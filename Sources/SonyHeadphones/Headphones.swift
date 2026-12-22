import AppKit
import IOBluetooth
import os

/// Talks to a paired Sony headphone or earbuds over RFCOMM (Bluetooth Classic). On connecting
/// it asks the device what it is and which functions it has, and shows only those.
@MainActor
final class Headphones: NSObject, ObservableObject, IOBluetoothRFCOMMChannelDelegate {
    /// Leaving .connected also leaves any detail screen, whose controls need a connection.
    @Published var link: Link = .notConnected {
        didSet { if link != .connected { page = .main } }
    }
    /// The user chose Disconnect: no automatic reconnecting until they choose Connect.
    @Published private(set) var manualDisconnect = false

    // What the device is: the connected one, or the last one when not connected.
    @Published var deviceName: String
    @Published var model: ModelCatalog.Model?
    /// Colour code the device reports (Sony's ModelColor), for its picture.
    @Published var color: UInt8?
    @Published var features = DeviceFeatures()

    /// Headphones' battery, or for earbuds the lower of the two.
    @Published var battery: Int?
    @Published var charging = false
    /// Left, right and case, for earbuds.
    @Published var earbuds: Earbuds?
    struct Earbuds: Equatable {
        var left: BatteryReading?
        var right: BatteryReading?
        var cradle: BatteryReading?
    }

    @Published var noiseMode: NoiseMode = .cancel
    @Published var ambientLevel: Double = 20
    @Published var focusVoice = false
    /// The range the ambient level slider covers, from the device.
    @Published var ambientLevels: ClosedRange<Int> = 1...20
    @Published var hasFocusVoice = true

    @Published var eqPreset: UInt8?
    @Published var eqPresets: [EQPresetInfo] = EQMessages.defaultPresets
    /// Band levels in dB, low to high, and Clear Bass where the device has it.
    @Published var eqBands: [Int] = []
    @Published var eqClearBass: Int?
    /// What each EQ value is (band frequencies, where Clear Bass sits), when the device says.
    private var bandInfo: EQMessages.BandInfo?
    private var eqRaw: [UInt8] = []
    var eqBandLabels: [String] {
        let labels = bandInfo?.labels ?? []
        return labels.count == eqBands.count ? labels : EQMessages.defaultLabels(count: eqBands.count)
    }
    /// The bands can be changed by hand (the device has a customisable EQ and has reported it).
    var eqEditable: Bool {
        guard let dialect, let eq = features.equalizer, !eqRaw.isEmpty else { return false }
        return EQMessages.isCustomizable(eq.inquiredType, dialect: dialect)
    }
    /// How far a band goes either way, in dB.
    var eqRange: Int { EQMessages.Layout(count: eqRaw.count, info: bandInfo, stepCount: eqSteps).offset }

    /// A hand-made curve: kept under the current custom preset, or Manual / Custom 1 when a
    /// fixed preset was on, as Sony's app does.
    func setEQBands(_ bands: [Int], clearBass: Int?) {
        guard eqEditable, let dialect, let eq = features.equalizer else { return }
        let layout = EQMessages.Layout(count: eqRaw.count, info: bandInfo, stepCount: eqSteps)
        let steps = layout.steps(bands: bands, clearBass: clearBass)
        let preset = EQMessages.customPreset(current: eqPreset, available: eqPresets.map(\.id))
        eqPreset = preset
        eqRaw = steps
        updateBands()
        change(EQMessages.setBands(steps, preset: preset, type: eq.inquiredType, dialect: dialect, ultMode: ultMode))
    }

    /// For the snapshot tool: an equalizer as a device would report it, without a connection.
    func previewEqualizer(dialect: Dialect, steps: [UInt8], bandInfo info: EQMessages.BandInfo?, stepCount: Int) {
        self.dialect = dialect
        bandInfo = info
        eqSteps = stepCount
        eqRaw = steps
        updateBands()
    }

    var eqPresetName: String? { eqPreset.map { id in eqPresets.first { $0.id == id }?.name ?? EQMessages.name(id) } }

    // Settings screen, each nil until the device reports it.
    /// Auto power off: the current option, and the ones the device offers.
    @Published var autoPowerOff: UInt8?
    @Published var autoPowerOffOptions: [UInt8] = []
    @Published var pauseWhenTakenOff: Bool?
    @Published var dsee: Bool?
    @Published var dseeName = "DSEE"
    @Published var connectionMode: UInt8?
    @Published var connectionModes: [UInt8] = [ConnectionModeMessages.soundQuality, ConnectionModeMessages.stableConnection]

    /// The noise modes this device offers, in switch order.
    var noiseModes: [NoiseMode] {
        guard let n = features.noise else { return [] }
        return (n.hasCancelling ? [.cancel] : []) + (n.hasAmbient ? [.ambient] : []) + [.off]
    }

    @Published var log: [String] = []
    @Published var devices: [PairedDevice] = []
    @Published var playbackAddress: String?
    @Published var showLog = false
    /// Which screen the panel shows.
    @Published var page: Page = .main
    enum Page { case main, ambient, equalizer, devices, settings }

    enum Link: Equatable { case connected, connecting, notConnected, notPaired, bluetoothOff, failed }
    var connected: Bool { link == .connected }

    /// Sony's control services: v2 (WH-1000XM5 era and newer) and v1 (older). A device may have
    /// either; the dialect it speaks is decided by its first reply, not by the service.
    private nonisolated static func serviceUUID(_ version: Dialect) -> IOBluetoothSDPUUID {
        let bytes: [UInt8] = version == .v2
            ? [0x95, 0x6C, 0x7B, 0x26, 0xD4, 0x9A, 0x4B, 0xA8, 0xB0, 0x3F, 0xB1, 0x7D, 0x39, 0x3C, 0xB6, 0xE2]
            : [0x96, 0xCC, 0x20, 0x3E, 0x50, 0x68, 0x46, 0xAD, 0xB3, 0x2D, 0xE3, 0x16, 0xF5, 0xE0, 0x69, 0xBA]
        return IOBluetoothSDPUUID(bytes: bytes, length: 16)
    }

    private nonisolated static func serviceRecord(_ dev: IOBluetoothDevice) -> IOBluetoothSDPServiceRecord? {
        dev.getServiceRecord(for: serviceUUID(.v2)) ?? dev.getServiceRecord(for: serviceUUID(.v1))
    }

    /// A Sony headphone or earbuds: it has Sony's control service, or a name the catalog knows.
    /// Bluetooth LE names ("LE_…") are skipped: the same device appears under its Classic name.
    nonisolated static func isSony(_ dev: IOBluetoothDevice) -> Bool {
        let name = dev.name ?? ""
        guard !ModelCatalog.isLEName(name), !ModelCatalog.isSpeaker(name) else { return false }
        return serviceRecord(dev) != nil || ModelCatalog.model(named: name) != nil
    }

    // This connection's protocol: learnt while connecting, cleared on every new channel.
    private var dialect: Dialect?
    private var hasTable2 = false
    private var functionsT1: Set<UInt8>?
    private var functionsT2: Set<UInt8>?
    private var discovered = false
    /// Bumped to cancel a pending discovery step's timeout.
    private var discoveryGeneration = 0
    /// The device's last noise-control report, whose layout a change is sent in.
    private var lastNoise: [UInt8]?
    private var eqSteps: Int?
    private var ultMode: UInt8?

    private var device: IOBluetoothDevice?
    private var channel: IOBluetoothRFCOMMChannel?
    private var rx: [UInt8] = []
    private var commands = CommandQueue()
    /// Bumped with every send, so an earlier send's timeout is ignored.
    private var sentCount = 0
    /// When the user last changed something here, for answering the headphones' questions about it.
    private var lastChange: Date?

    // Connection bookkeeping
    private var attempt = 0
    /// Bumped whenever a pending timeout should be ignored.
    private var stepGeneration = 0
    private var sleeping = false
    /// Show the popup when this connection attempt's first battery reading arrives.
    private var popupPending = false
    private var lowBattery = LowBatteryWatch()
    private var reconnectAfterWake = false
    private var observers: [Any] = []

    /// false for previews, which must not touch Bluetooth.
    private let autoConnect: Bool

    /// The last device, remembered so the panel can name and picture it while it's away.
    private enum Saved {
        static let address = "deviceAddress", name = "deviceName", color = "deviceColor"
    }

    init(autoConnect: Bool = true) {
        self.autoConnect = autoConnect
        let defaults = UserDefaults.standard
        let name = autoConnect ? defaults.string(forKey: Saved.name) : nil
        deviceName = name ?? "Headphones"
        model = name.flatMap(ModelCatalog.model(named:))
        color = autoConnect ? (defaults.object(forKey: Saved.color) as? Int).map { UInt8(clamping: $0) } : nil
        super.init()
        if autoConnect { DispatchQueue.main.async { self.start() } }
    }

    /// Switching to another Sony device than last time: take its Bluetooth name until it
    /// reports its own.
    private func adopt(_ dev: IOBluetoothDevice) {
        let address = dev.addressString ?? ""
        let defaults = UserDefaults.standard
        guard address != defaults.string(forKey: Saved.address) else { return }
        defaults.set(address, forKey: Saved.address)
        defaults.removeObject(forKey: Saved.color)
        let name = dev.name ?? "Headphones"
        lowBattery = LowBatteryWatch()
        model = ModelCatalog.model(named: name)
        deviceName = model?.name.replacingOccurrences(of: " series", with: "") ?? name
        color = nil
        defaults.set(deviceName, forKey: Saved.name)
    }

    // MARK: Connecting

    private func start() {
        autoAttach(reason: "launch")
        // Fires whenever a Bluetooth device connects to the Mac (and once now for those already connected).
        observers.append(IOBluetoothDevice.register(forConnectNotifications: self,
                                                    selector: #selector(deviceConnected(_:device:))) as Any)
        let center = NSWorkspace.shared.notificationCenter
        observers.append(center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            // At once rather than in a Task, which may not run before the Mac is asleep.
            MainActor.assumeIsolated { self?.willSleep() }
        })
        observers.append(center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.didWake() }
        })
        // Bluetooth switched on or off: show it now, not at the next periodic check.
        for name in [NSNotification.Name.IOBluetoothHostControllerPoweredOn, .IOBluetoothHostControllerPoweredOff] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.bluetoothPowerChanged() }
            })
        }
        // Self-heal: keep trying while the headphones are connected to the Mac but the app isn't.
        observers.append(Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.autoAttach(reason: "periodic check") }
        })
    }

    private func bluetoothPowerChanged() {
        if case .bluetoothOff = lookup() {
            if link == .connected || link == .connecting { drop() }
            link = .bluetoothOff
        } else {
            autoAttach(reason: "Bluetooth turned on")
        }
    }

    /// The Connect button: also brings up the headphones' Bluetooth connection if needed.
    func connect() {
        manualDisconnect = false
        guard link != .connected, link != .connecting else { return }
        switch lookup() {
        case .bluetoothOff: link = .bluetoothOff
        case .notPaired: link = .notPaired
        case .found(let dev): attach(dev, popup: true)
        }
    }

    func disconnect() {
        manualDisconnect = true
        drop()
        link = .notConnected
    }

    func panelOpened() { autoAttach(reason: "panel opened") }

    private enum Lookup { case found(IOBluetoothDevice), notPaired, bluetoothOff }

    /// The Sony device to use: one connected to the Mac (the last one used if several are),
    /// else the last one used, else any paired one.
    private func lookup() -> Lookup {
        guard IOBluetoothHostController.default()?.powerState == kBluetoothHCIPowerStateON else { return .bluetoothOff }
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        let sony = paired.filter(Self.isSony)
        let last = UserDefaults.standard.string(forKey: Saved.address)
        guard let dev = sony.first(where: { $0.isConnected() && $0.addressString == last })
                ?? sony.first(where: { $0.isConnected() })
                ?? sony.first(where: { $0.addressString == last })
                ?? sony.first else { return .notPaired }
        return .found(dev)
    }

    /// Connect without being asked, but only to headphones macOS already has connected,
    /// and never after the user chose Disconnect.
    private func autoAttach(reason: String, popup: Bool = false) {
        guard autoConnect, !manualDisconnect, !sleeping, link != .connected, link != .connecting else { return }
        switch lookup() {
        case .bluetoothOff: link = .bluetoothOff
        case .notPaired: link = .notPaired
        case .found(let dev):
            if dev.isConnected() {
                appendLog("Connecting automatically (\(reason))")
                attach(dev, popup: popup)
            } else {
                link = .notConnected
            }
        }
    }

    @objc private nonisolated func deviceConnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        guard Self.isSony(device) else { return }
        Task { @MainActor in
            // The control service comes up a moment after the Bluetooth connection.
            try? await Task.sleep(for: .seconds(2.5))
            self.autoAttach(reason: "headphones connected to the Mac", popup: true)
        }
    }

    private func attach(_ dev: IOBluetoothDevice, popup: Bool) {
        adopt(dev)
        device = dev
        link = .connecting
        attempt = 0
        popupPending = popup
        // Not its Bluetooth name, which often has the owner's name in it: the log goes into bug reports.
        appendLog("Found \(model?.name ?? "an unknown model"), connected=\(dev.isConnected())")
        if dev.isConnected() {
            openService(dev)
        } else {
            let r = dev.openConnection(self) // finishes in connectionComplete
            appendLog("openConnection → \(r)")
            if r != kIOReturnSuccess { link = .failed } else { startTimeout(15) }
        }
    }

    /// Called by IOBluetooth when `openConnection(self)` finishes.
    @objc nonisolated func connectionComplete(_ device: IOBluetoothDevice, status: IOReturn) {
        onMain {
            guard self.link == .connecting else { return }
            self.appendLog("Bluetooth connection: \(status == kIOReturnSuccess ? "up" : "failed (\(status))")")
            guard status == kIOReturnSuccess, let dev = self.device else { self.fail(); return }
            self.stepGeneration += 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                if self.link == .connecting { self.openService(dev) }
            }
        }
    }

    private func openService(_ dev: IOBluetoothDevice) {
        if attempt == 0 { logServices(dev, label: "Cached") }
        if Self.serviceRecord(dev) != nil {
            openChannel(on: dev)
        } else {
            appendLog("performSDPQuery → \(dev.performSDPQuery(self, uuids: [Self.serviceUUID(.v2), Self.serviceUUID(.v1)]))")
            startTimeout(10)
        }
    }

    private func logServices(_ dev: IOBluetoothDevice, label: String) {
        let services = (dev.services as? [IOBluetoothSDPServiceRecord]) ?? []
        appendLog("\(label) services: \(services.count)")
        for svc in services {
            var ch: BluetoothRFCOMMChannelID = 0
            let rf = svc.getRFCOMMChannelID(&ch) == kIOReturnSuccess ? " rfcomm=\(ch)" : ""
            appendLog("  \(svc.getServiceName() ?? "(unnamed)")\(rf)")
        }
    }

    /// Called by IOBluetooth when the SDP query finishes.
    @objc nonisolated func sdpQueryComplete(_ device: IOBluetoothDevice, status: IOReturn) {
        onMain {
            guard self.link == .connecting else { return }
            self.appendLog("SDP complete, status \(status)")
            self.logServices(device, label: "SDP")
            self.openChannel(on: device)
        }
    }

    private func openChannel(on dev: IOBluetoothDevice) {
        var channelID: BluetoothRFCOMMChannelID = 0
        guard let record = Self.serviceRecord(dev),
              record.getRFCOMMChannelID(&channelID) == kIOReturnSuccess else {
            appendLog("Sony control service not found")
            retryOrFail()
            return
        }
        var ch: IOBluetoothRFCOMMChannel?
        appendLog("Opening RFCOMM channel \(channelID)")
        let r = dev.openRFCOMMChannelAsync(&ch, withChannelID: channelID, delegate: self)
        appendLog("openRFCOMMChannelAsync → \(r)")
        channel = ch
        if r == kIOReturnSuccess {
            // The open can hang when it races a fresh Bluetooth connection.
            startTimeout(8)
        } else {
            channel = nil
            retryOrFail()
        }
    }

    /// Give up on the current step if it never completes, and retry.
    private func startTimeout(_ seconds: Double) {
        stepGeneration += 1
        let generation = stepGeneration
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self, self.stepGeneration == generation, self.link == .connecting else { return }
            self.appendLog("Timed out after \(Int(seconds)) s")
            self.closeChannel()
            self.retryOrFail()
        }
    }

    /// A device that just connected may not have its services up yet: retry a few times.
    private func retryOrFail() {
        stepGeneration += 1
        guard attempt < 3, let dev = device, dev.isConnected() else { fail(); return }
        attempt += 1
        appendLog("Retrying (\(attempt) of 3)")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self, self.link == .connecting else { return }
            self.openService(dev)
        }
    }

    private func fail() {
        stepGeneration += 1
        closeChannel()
        link = .failed
        appendLog("Could not connect")
    }

    /// Close without reacting to the close as a dropped connection.
    private func closeChannel() {
        let ch = channel
        channel = nil
        ch?.close()
    }

    private func drop() {
        stepGeneration += 1
        closeChannel()
        commands = CommandQueue()
    }

    private func willSleep() {
        sleeping = true
        guard link == .connected || link == .connecting else { return }
        appendLog("Mac going to sleep, closing the connection")
        reconnectAfterWake = true
        drop()
        link = .notConnected
    }

    private func didWake() {
        sleeping = false
        guard reconnectAfterWake else { return }
        reconnectAfterWake = false
        pollAfterWake(attemptsLeft: 10)
    }

    /// Bluetooth and the headphones need a few seconds after wake: check every 3 s for a while.
    private func pollAfterWake(attemptsLeft: Int) {
        guard attemptsLeft > 0 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self else { return }
            self.autoAttach(reason: "after wake")
            if self.link != .connecting && self.link != .connected { self.pollAfterWake(attemptsLeft: attemptsLeft - 1) }
        }
    }

    // MARK: Commands

    /// Re-reads everything the panel shows.
    func refresh() {
        guard discovered, let dialect else { return }
        let b = features.battery
        for type in [b.single, b.leftRight, b.cradle].compactMap({ $0 }) {
            send(BatteryMessages.get(type, dialect: dialect))
        }
        if let n = features.noise { send(NoiseMessages.get(n.inquiredType)) }
        if let eq = features.equalizer { send(EQMessages.get(eq.inquiredType)) }
        if let mp = features.multipoint { send(PairedDevice.getList(mp.inquiredType), type: MDR.typeData2) }
        if let t = features.autoPowerOff { send(AutoPowerOffMessages.get(t, dialect: dialect)) }
        if let t = features.pauseWhenTakenOff { send(PauseMessages.get(t)) }
        if let t = features.dsee { send(DSEEMessages.get(t)) }
        if let t = features.connectionMode { send(ConnectionModeMessages.get(t)) }
    }

    func setAutoPowerOff(_ code: UInt8) {
        guard let dialect, let t = features.autoPowerOff else { return }
        autoPowerOff = code
        change(AutoPowerOffMessages.set(code, type: t, dialect: dialect))
    }

    func setPauseWhenTakenOff(_ on: Bool) {
        guard let dialect, let t = features.pauseWhenTakenOff else { return }
        pauseWhenTakenOff = on
        change(PauseMessages.set(on, type: t, dialect: dialect))
    }

    func setDSEE(_ on: Bool) {
        guard let dialect, let t = features.dsee else { return }
        dsee = on
        change(DSEEMessages.set(on, type: t, dialect: dialect))
    }

    func setConnectionMode(_ mode: UInt8) {
        guard let dialect, let t = features.connectionMode else { return }
        connectionMode = mode
        change(ConnectionModeMessages.set(mode, type: t, dialect: dialect))
    }

    func setNoiseMode(_ mode: NoiseMode) {
        guard noiseModes.contains(mode) else { return }
        noiseMode = mode
        applyNoise()
    }

    /// A keyboard shortcut. The panel is closed, so a card shows what happened.
    func perform(_ shortcut: HotKeys.Action) {
        guard connected else { showPopup("Not connected", seconds: 1.5); return }
        let mode: NoiseMode = switch shortcut {
        case .cancel: .cancel
        case .ambient: .ambient
        case .off: .off
        case .next: noiseMode.next(in: noiseModes)
        }
        guard noiseModes.contains(mode) else {
            showPopup(noiseModes.isEmpty ? "No noise control on this model" : "No \(mode.sonyName) on this model", seconds: 1.5)
            return
        }
        setNoiseMode(mode)
        showPopup(mode.sonyName, seconds: 1.5)
    }

    func applyNoise() {
        pendingNoise?.cancel()
        pendingNoise = nil
        guard let dialect, let n = features.noise else { return }
        let level = min(max(Int(ambientLevel), ambientLevels.lowerBound), ambientLevels.upperBound)
        let state = NoiseState(mode: noiseMode, focusVoice: focusVoice && hasFocusVoice, level: level)
        change(NoiseMessages.set(state, type: n.inquiredType, dialect: dialect, previous: lastNoise))
    }

    /// For the level slider: sends once the value stops changing, whether it moved by
    /// dragging or with the arrow keys, rather than once per step.
    func applyNoiseSoon() {
        pendingNoise?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.applyNoise() }
        pendingNoise = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }
    private var pendingNoise: DispatchWorkItem?

    func setEQPreset(_ id: UInt8) {
        guard let dialect, let eq = features.equalizer else { return }
        eqPreset = id
        change(EQMessages.setPreset(id, type: eq.inquiredType, dialect: dialect, ultMode: ultMode))
    }

    func switchPlayback(to device: PairedDevice) {
        guard features.multipoint?.canSwitch == true else { return }
        change(PairedDevice.switchPlayback(device.address), type: MDR.typeData2)
    }

    func setConnected(_ device: PairedDevice, _ connect: Bool) {
        guard let mp = features.multipoint, mp.canConnect else { return }
        change(PairedDevice.connectionControl(connect ? 1 : 0, device.address, type: mp.inquiredType), type: MDR.typeData2)
    }

    /// The headphones drop a command sent before they've ACKed the previous one,
    /// so commands go out one at a time. Without a connection, commands are dropped rather
    /// than kept: replayed on the next connection, they would undo newer settings.
    private func send(_ payload: [UInt8], type: UInt8 = MDR.typeData, isChange: Bool = false) {
        guard channel != nil, !payload.isEmpty else { return }
        if isChange { lastChange = Date() }
        commands.add(.init(type: type, payload: payload, isChange: isChange))
        pump()
    }

    /// Sends a change the user made.
    private func change(_ payload: [UInt8], type: UInt8 = MDR.typeData) { send(payload, type: type, isChange: true) }

    private func pump() {
        guard channel != nil, let command = commands.next() else { return }
        transmit(command)
    }

    private func transmit(_ command: CommandQueue.Command) {
        guard let channel else { return }
        var bytes = MDR.encode(type: command.type, seq: commands.seq, payload: command.payload)
        logMessage("→", type: command.type, command.payload)
        sentCount &+= 1
        let sent = sentCount
        guard write(&bytes, on: channel) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self, self.sentCount == sent, self.channel != nil else { return }
            switch self.commands.timedOut() {
            case .resend(let command)?:
                self.appendLog("(no ACK, sending again)")
                self.transmit(command)
            case .gaveUp(let command)?:
                self.appendLog("(no ACK, giving up)")
                // The panel already shows the change: read back what the headphones really have.
                if command.isChange { self.refresh() }
                self.pump()
            case nil: break
            }
        }
    }

    private func ack(_ frameSeq: UInt8) {
        guard let channel else { return }
        var bytes = MDR.encode(type: MDR.typeAck, seq: frameSeq ^ 1, payload: [])
        write(&bytes, on: channel)
    }

    /// Writes to the headphones; a failed write means the connection is gone.
    @discardableResult
    private func write(_ bytes: inout [UInt8], on channel: IOBluetoothRFCOMMChannel) -> Bool {
        let result = channel.writeSync(&bytes, length: UInt16(bytes.count))
        guard result != kIOReturnSuccess else { return true }
        appendLog("Write failed (\(result))")
        connectionLost()
        return false
    }

    /// The connection dropped without us closing it: tidy up, and reattach after a moment
    /// if macOS still has the headphones (a short dropout rather than the headphones going away).
    private func connectionLost() {
        channel = nil
        drop()
        link = .notConnected
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.autoAttach(reason: "after a dropout")
        }
    }

    // MARK: Discovery

    /// A fresh channel: ask the device which protocol it speaks. Some ignore the first ask, so
    /// ask up to three times.
    private func beginDiscovery() {
        dialect = nil
        hasTable2 = false
        functionsT1 = nil
        functionsT2 = nil
        discovered = false
        lastNoise = nil
        eqSteps = nil
        ultMode = nil
        bandInfo = nil
        eqRaw = []
        // Nothing carried over from another device: these fill in as this one reports.
        battery = nil
        charging = false
        earbuds = nil
        ambientLevels = 1...20
        hasFocusVoice = true
        eqPreset = nil
        eqPresets = EQMessages.defaultPresets
        eqBands = []
        eqClearBass = nil
        devices = []
        playbackAddress = nil
        autoPowerOff = nil
        autoPowerOffOptions = []
        pauseWhenTakenOff = nil
        dsee = nil
        dseeName = "DSEE"
        connectionMode = nil
        connectionModes = [ConnectionModeMessages.soundQuality, ConnectionModeMessages.stableConnection]
        rx = []
        commands = CommandQueue()
        askProtocol(attempt: 1)
    }

    private func askProtocol(attempt: Int) {
        send(Discovery.getProtocolInfo)
        discoveryStep(after: 1.25) { [weak self] in
            guard let self else { return }
            if attempt < 3 { self.askProtocol(attempt: attempt + 1); return }
            self.appendLog("No answer from the headphones")
            self.closeChannel()
            self.retryOrFail()
        }
    }

    /// Runs `timeout` unless the next discovery step starts first.
    private func discoveryStep(after seconds: Double, timeout: @escaping () -> Void) {
        discoveryGeneration += 1
        let generation = discoveryGeneration
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self, self.discoveryGeneration == generation, self.link == .connecting, !self.discovered else { return }
            timeout()
        }
    }

    private func learned(_ info: Discovery.ProtocolInfo) {
        dialect = info.dialect
        hasTable2 = info.table2
        appendLog("Protocol \(info.dialect.rawValue), version \(String(format: "%X", info.version))\(info.table2 ? ", table 2" : "")")
        send(Discovery.getModelName)
        send(Discovery.getSeriesAndColor)
        send(Discovery.getSupportedFunctions)
        discoveryStep(after: 4) { [weak self] in self?.finishDiscovery() }
    }

    /// Builds the feature list and shows the panel. Without a function list (an old or quiet
    /// device), falls back to what that dialect commonly has.
    private func finishDiscovery() {
        guard !discovered, let dialect else { return }
        discovered = true
        discoveryGeneration += 1
        if let t1 = functionsT1 {
            features = DeviceFeatures(dialect: dialect, table1: t1, table2: functionsT2 ?? [])
        } else {
            appendLog("No function list, using the usual ones")
            features = .fallback(dialect: dialect, earbuds: model?.form == .earbuds, table2: hasTable2)
        }
        appendLog("Features: " + describe(features))
        earbuds = features.battery.leftRight != nil ? Earbuds() : nil
        stepGeneration += 1
        link = .connected
        if let n = features.noise { send(NoiseMessages.getCapability(n.inquiredType)) }
        if let eq = features.equalizer {
            send(EQMessages.getCapability(eq.inquiredType))
            send(EQMessages.getBandInfo(dialect: dialect))
        }
        if let t = features.autoPowerOff { send(AutoPowerOffMessages.getCapability(t, dialect: dialect)) }
        if let t = features.dsee { send(DSEEMessages.getCapability(t)) }
        if features.connectionMode == 0x05 { send(ConnectionModeMessages.getCapability(0x05)) }
        refresh()
    }

    private func describe(_ f: DeviceFeatures) -> String {
        var parts: [String] = []
        if f.battery.single != nil { parts.append("battery") }
        if f.battery.leftRight != nil { parts.append("L/R battery") }
        if f.battery.cradle != nil { parts.append("case battery") }
        if let n = f.noise {
            parts.append(String(format: "noise 0x%02X (%@%@%@)", n.inquiredType, n.hasCancelling ? "NC" : "",
                                n.hasAmbient ? " ambient" : "", n.hasLevel ? " level" : ""))
        }
        if let eq = f.equalizer { parts.append(String(format: "EQ 0x%02X", eq.inquiredType)) }
        if let t = f.autoPowerOff { parts.append(String(format: "auto off 0x%02X", t)) }
        if let t = f.pauseWhenTakenOff { parts.append(String(format: "pause 0x%02X", t)) }
        if let t = f.dsee { parts.append(String(format: "DSEE 0x%02X", t)) }
        if let t = f.connectionMode { parts.append(String(format: "connection 0x%02X", t)) }
        if let mp = f.multipoint { parts.append(String(format: "multipoint 0x%02X%@", mp.inquiredType, mp.canSwitch ? " switch" : "")) }
        return parts.isEmpty ? "none" : parts.joined(separator: ", ")
    }

    // MARK: Incoming

    private func handle(_ frame: MDR.Frame) {
        if frame.type == MDR.typeAck {
            if commands.acknowledged(frame.seq) { pump() }
            return
        }
        ack(frame.seq)
        let p = frame.payload
        logMessage("←", type: frame.type, p)
        guard p.count >= 2 else { return }
        // Until the protocol is known, only its reply means anything (some devices send other
        // notifications first).
        guard let dialect else {
            if frame.type == MDR.typeData, link == .connecting, let info = Discovery.protocolInfo(p) { learned(info) }
            return
        }
        if frame.type == MDR.typeData2 { handleTable2(p); return }
        handleTable1(p, dialect: dialect)
    }

    private func handleTable1(_ p: [UInt8], dialect: Dialect) {
        switch p[0] {
        case 0x05:
            switch Discovery.deviceInfo(p) {
            case .modelName(let name)?:
                guard !name.isEmpty else { break }
                deviceName = name
                model = ModelCatalog.model(named: name) ?? model
                UserDefaults.standard.set(name, forKey: Saved.name)
            case .seriesAndColor(_, let c)?:
                color = c
                UserDefaults.standard.set(Int(c), forKey: Saved.color)
            default: break
            }
            return
        case 0x07 where !discovered:
            guard functionsT1 == nil, let functions = Discovery.supportedFunctions(p, dialect: dialect) else { return }
            functionsT1 = functions
            appendLog("Functions: " + functions.sorted().map { String(format: "%02X", $0) }.joined(separator: " "))
            if dialect == .v2 && hasTable2 {
                send(Discovery.getSupportedFunctions, type: MDR.typeData2)
                discoveryStep(after: 2) { [weak self] in self?.finishDiscovery() }
            } else {
                finishDiscovery()
            }
            return
        default: break
        }
        guard discovered else { return }
        // Old news when the user has already changed the same thing again: the panel keeps showing
        // the newer choice.
        guard !commands.overtakes(p) else { readAgain(p); return }
        if let answer = AlertMessages.answer(to: p, dialect: dialect) {
            // "This will disconnect briefly. Continue?" and the like: yes, when it's about
            // something just changed here. Otherwise it's another app's question.
            if let lastChange, Date().timeIntervalSince(lastChange) < 10 { send(answer) }
        } else if let parts = BatteryMessages.parse(p, dialect: dialect) {
            apply(parts)
        } else if let n = features.noise, p[0] == 0x67 || p[0] == 0x69, p[1] == n.inquiredType,
                  let state = NoiseMessages.parse(p, dialect: dialect) {
            let isFirst = lastNoise == nil
            lastNoise = p
            guard pendingNoise == nil else { return } // the level slider is still being moved
            noiseMode = noiseModes.contains(state.mode) ? state.mode : (noiseModes.first ?? .off)
            // Outside ambient mode the level may read 0, or be the one from before a change made
            // just before leaving that mode: once known, keep what the user chose.
            guard state.mode == .ambient || isFirst else { return }
            focusVoice = state.focusVoice
            if ambientLevels.contains(state.level) { ambientLevel = Double(state.level) }
        } else if let n = features.noise, p[0] == 0x61, p[1] == n.inquiredType,
                  let cap = NoiseMessages.parseCapability(p, dialect: dialect) {
            if let levels = cap.levels, levels.upperBound > levels.lowerBound { ambientLevels = levels }
            hasFocusVoice = cap.focusVoice
        } else if let eq = features.equalizer, let state = EQMessages.parse(p, type: eq.inquiredType, dialect: dialect) {
            eqPreset = state.preset
            ultMode = state.ultMode
            if !state.steps.isEmpty {
                eqRaw = state.steps
                updateBands()
            }
        } else if let eq = features.equalizer, let cap = EQMessages.parseCapability(p, type: eq.inquiredType, dialect: dialect) {
            eqSteps = cap.steps
            if !cap.presets.isEmpty { eqPresets = cap.presets }
        } else if let info = EQMessages.parseBandInfo(p), !info.entries.isEmpty {
            bandInfo = info
            updateBands()
        } else if let t = features.autoPowerOff, let value = AutoPowerOffMessages.parse(p, type: t, dialect: dialect) {
            autoPowerOff = value.current
        } else if let t = features.autoPowerOff, let options = AutoPowerOffMessages.parseCapability(p, type: t, dialect: dialect) {
            autoPowerOffOptions = options
        } else if let t = features.pauseWhenTakenOff, let on = PauseMessages.parse(p, type: t, dialect: dialect) {
            pauseWhenTakenOff = on
        } else if let t = features.dsee, let on = DSEEMessages.parse(p, type: t, dialect: dialect) {
            dsee = on
        } else if let t = features.dsee, let name = DSEEMessages.parseName(p, type: t) {
            dseeName = name
        } else if let t = features.connectionMode, let mode = ConnectionModeMessages.parse(p, type: t, dialect: dialect) {
            connectionMode = mode
        } else if let t = features.connectionMode, let modes = ConnectionModeMessages.parseModes(p, type: t), !modes.isEmpty {
            connectionModes = modes
        }
    }

    /// Asks for the setting a skipped report was about, once the user has stopped changing it.
    private func readAgain(_ report: [UInt8]) {
        pendingRead?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.send([report[0] & 0xF0 | 0x06, report[1]]) }
        pendingRead = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }
    private var pendingRead: DispatchWorkItem?

    private func updateBands() {
        guard !eqRaw.isEmpty else { return }
        let db = EQMessages.decibels(eqRaw, info: bandInfo, stepCount: eqSteps)
        eqBands = db.bands
        eqClearBass = db.clearBass
    }

    private func apply(_ parts: [(BatteryPart, BatteryReading?)]) {
        for (part, reading) in parts {
            switch part {
            case .single:
                battery = reading?.level
                charging = reading?.charging ?? false
            case .left: earbuds?.left = reading
            case .right: earbuds?.right = reading
            case .cradle: earbuds?.cradle = reading
            }
        }
        if features.battery.single == nil, let buds = earbuds {
            let levels = [buds.left, buds.right].compactMap { $0 }
            battery = levels.map(\.level).min()
            charging = !levels.isEmpty && levels.allSatisfy(\.charging)
        }
        guard let battery else { return }
        let low = lowBattery.warns(level: battery, charging: charging)
        if popupPending, Prefs.shared.connectPopup {
            showPopup(low ? "Connected, battery low" : "Connected")
        } else if low, Prefs.shared.lowBatteryAlert {
            showPopup("Battery low", seconds: 8)
        }
        popupPending = false
    }

    private func showPopup(_ status: String, seconds: Double = 4.5) {
        // The last battery level is kept after disconnecting, but it's no longer the real one.
        ConnectPopup.shared.show(name: deviceName, picture: pictureID, form: model?.form ?? .headphones,
                                 battery: connected ? battery : nil, charging: charging, status: status, seconds: seconds)
    }

    /// The picture of this model in its colour, on Sony's image server.
    var pictureID: String? { model?.picture(color: color) }

    private func handleTable2(_ p: [UInt8]) {
        if p[0] == 0x07, !discovered {
            guard functionsT2 == nil, let dialect, let functions = Discovery.supportedFunctions(p, dialect: dialect) else { return }
            functionsT2 = functions
            appendLog("Table 2 functions: " + functions.sorted().map { String(format: "%02X", $0) }.joined(separator: " "))
            finishDiscovery()
            return
        }
        guard discovered, let mp = features.multipoint else { return }
        switch p[0] {
        case 0x37 where p[1] == mp.inquiredType, 0x39 where p[1] == mp.inquiredType: // paired device list reply / notify
            let (list, playback) = PairedDevice.parseList(p, classOfDevice: mp.classOfDevice)
            devices = list
            // The playback byte matches the playing device's connection slot (its status byte),
            // not its position in the list: Mac (status 1) playing → 1, phone (status 2) playing → 2.
            playbackAddress = list.first { playback != nil && playback != 0 && $0.slot == playback }?.address
        case 0x3D: // connection-control / source-switch result: re-read the list
            send(PairedDevice.getList(mp.inquiredType), type: MDR.typeData2)
        default:
            break
        }
    }


    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "SonyHeadphones", category: "bluetooth")

    private func appendLog(_ line: String) {
        // A name the user gave the headphones is personal: private in the system log.
        Self.logger.info("\(line, privacy: .private)")
        log.append(line)
        if log.count > 200 { log.removeFirst(log.count - 200) }
    }

    private func logMessage(_ arrow: String, type: UInt8, _ payload: [UInt8]) {
        // Only table 2 has other devices' names in it.
        if type == MDR.typeData2 { appendLog(arrow + "2 " + PairedDevice.logText(payload)); return }
        appendLog(arrow + " " + payload.map { String(format: "%02X", $0) }.joined(separator: " "))
    }

    // MARK: IOBluetoothRFCOMMChannelDelegate

    /// Runs IOBluetooth's callbacks on the main actor in the order they arrive. Separate
    /// Tasks have no ordering guarantee, and data chunks must be joined in order.
    /// IOBluetooth calls them on the main thread; the queue is only a fallback.
    private nonisolated func onMain(_ work: @escaping @MainActor () -> Void) {
        if Thread.isMainThread { MainActor.assumeIsolated(work) }
        else { DispatchQueue.main.async { MainActor.assumeIsolated(work) } }
    }

    /// Lets the delegate callbacks compare channels on the main actor.
    private struct ChannelRef: @unchecked Sendable { let channel: IOBluetoothRFCOMMChannel? }

    nonisolated func rfcommChannelOpenComplete(_ ch: IOBluetoothRFCOMMChannel!, status error: IOReturn) {
        let ref = ChannelRef(channel: ch)
        onMain {
            guard let current = self.channel, current === ref.channel, self.link == .connecting else {
                // A timed-out or abandoned attempt finishing late.
                if error == kIOReturnSuccess { ref.channel?.close() }
                return
            }
            guard error == kIOReturnSuccess else {
                self.appendLog("Channel open failed (\(error))")
                self.channel = nil
                self.retryOrFail()
                return
            }
            // Still "connecting" until the headphones have said what they are.
            self.stepGeneration += 1
            self.beginDiscovery()
        }
    }

    nonisolated func rfcommChannelData(_ ch: IOBluetoothRFCOMMChannel!, data ptr: UnsafeMutableRawPointer!, length: Int) {
        let bytes = Array(UnsafeRawBufferPointer(start: ptr, count: length))
        onMain {
            self.rx += bytes
            for frame in MDR.decode(&self.rx) { self.handle(frame) }
        }
    }

    nonisolated func rfcommChannelClosed(_ ch: IOBluetoothRFCOMMChannel!) {
        let ref = ChannelRef(channel: ch)
        onMain {
            // Ignore closes we caused (Disconnect, sleep, timeouts) and failed opens.
            guard let current = self.channel, current === ref.channel else { return }
            if self.link == .connected {
                self.appendLog("Connection closed")
                self.connectionLost()
            } else if self.link == .connecting {
                self.appendLog("Closed while connecting")
                self.channel = nil
                self.retryOrFail()
            }
        }
    }
}
