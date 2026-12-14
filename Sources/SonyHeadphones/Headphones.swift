import AppKit
import IOBluetooth
import os

/// Talks to a paired WH-CH720N over RFCOMM (Bluetooth Classic).
@MainActor
final class Headphones: NSObject, ObservableObject, IOBluetoothRFCOMMChannelDelegate {
    /// Leaving .connected also leaves any detail screen, whose controls need a connection.
    @Published var link: Link = .notConnected {
        didSet { if link != .connected { page = .main } }
    }
    /// The user chose Disconnect: no automatic reconnecting until they choose Connect.
    @Published private(set) var manualDisconnect = false
    @Published var battery: Int?
    @Published var charging = false
    @Published var noiseMode: NoiseMode = .cancel
    @Published var ambientLevel: Double = 20
    @Published var focusVoice = false
    @Published var eq: EQPreset = .off
    /// EQ band levels from the headphones, -10...+10, in the order 400, 1k, 2.5k, 6.3k, 16k, Clear Bass.
    @Published var eqBands: [Int] = []
    @Published var log: [String] = []
    @Published var devices: [PairedDevice] = []
    @Published var playbackAddress: String?
    @Published var showLog = false
    /// Which screen the panel shows.
    @Published var page: Page = .main
    enum Page { case main, ambient, equalizer, devices }

    enum Link: Equatable { case connected, connecting, notConnected, notPaired, bluetoothOff, failed }
    var connected: Bool { link == .connected }

    /// Sony's v2 control service.
    private let serviceUUID = IOBluetoothSDPUUID(bytes: [UInt8]([
        0x95, 0x6C, 0x7B, 0x26, 0xD4, 0x9A, 0x4B, 0xA8,
        0xB0, 0x3F, 0xB1, 0x7D, 0x39, 0x3C, 0xB6, 0xE2,
    ]), length: 16)

    private var device: IOBluetoothDevice?
    private var channel: IOBluetoothRFCOMMChannel?
    private var rx: [UInt8] = []
    private var seq: UInt8 = 0
    private var queue: [(type: UInt8, payload: [UInt8])] = []
    private var awaitingAck = false
    private var sentCount = 0

    // Connection bookkeeping
    private var attempt = 0
    /// Bumped whenever a pending timeout should be ignored.
    private var stepGeneration = 0
    private var sleeping = false
    /// Show the popup when this connection attempt's first battery reading arrives.
    private var popupPending = false
    private var reconnectAfterWake = false
    private var observers: [Any] = []

    /// false for previews, which must not touch Bluetooth.
    private let autoConnect: Bool

    init(autoConnect: Bool = true) {
        self.autoConnect = autoConnect
        super.init()
        if autoConnect { DispatchQueue.main.async { self.start() } }
    }

    // MARK: Connecting

    private func start() {
        autoAttach(reason: "launch")
        // Fires whenever a Bluetooth device connects to the Mac (and once now for those already connected).
        observers.append(IOBluetoothDevice.register(forConnectNotifications: self,
                                                    selector: #selector(deviceConnected(_:device:))) as Any)
        let center = NSWorkspace.shared.notificationCenter
        observers.append(center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.willSleep() }
        })
        observers.append(center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.didWake() }
        })
        // Self-heal: keep trying while the headphones are connected to the Mac but the app isn't.
        observers.append(Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.autoAttach(reason: "periodic check") }
        })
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

    private nonisolated static func isOurs(_ name: String?) -> Bool { (name ?? "").contains("CH720N") }

    private func lookup() -> Lookup {
        guard IOBluetoothHostController.default()?.powerState == kBluetoothHCIPowerStateON else { return .bluetoothOff }
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        guard let dev = paired.first(where: { Self.isOurs($0.name) }) else { return .notPaired }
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
        guard Self.isOurs(device.name) else { return }
        Task { @MainActor in
            // The control service comes up a moment after the Bluetooth connection.
            try? await Task.sleep(for: .seconds(2.5))
            self.autoAttach(reason: "headphones connected to the Mac", popup: true)
        }
    }

    private func attach(_ dev: IOBluetoothDevice, popup: Bool) {
        device = dev
        link = .connecting
        attempt = 0
        popupPending = popup
        appendLog("Found \(dev.name ?? "?") \(dev.addressString ?? ""), connected=\(dev.isConnected())")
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
        if dev.getServiceRecord(for: serviceUUID) != nil {
            openChannel(on: dev)
        } else {
            appendLog("performSDPQuery → \(dev.performSDPQuery(self, uuids: [serviceUUID]))")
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
        guard let record = dev.getServiceRecord(for: serviceUUID),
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
        queue.removeAll()
        awaitingAck = false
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

    func refresh() {
        send(Command.getBattery)
        send(Command.getNoise)
        send(Command.getEQ)
        send(Command2.getDevices, type: MDR.typeData2)
    }

    func applyNoise() {
        pendingNoise?.cancel()
        send(Command.setNoise(noiseMode, ambientLevel: UInt8(min(max(ambientLevel, 0), 20)), focusVoice: focusVoice))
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

    func applyEQ() { send(Command.setEQ(eq)) }

    func switchPlayback(to device: PairedDevice) {
        send(Command2.switchPlayback(device.address), type: MDR.typeData2)
    }

    func setConnected(_ device: PairedDevice, _ connect: Bool) {
        send(Command2.connectionControl(connect ? 1 : 0, device.address), type: MDR.typeData2)
    }


    /// The headphones drop a command sent before they've ACKed the previous one,
    /// so commands go out one at a time. Without a connection, commands are dropped rather
    /// than kept: replayed on the next connection, they would undo newer settings.
    private func send(_ payload: [UInt8], type: UInt8 = MDR.typeData) {
        guard channel != nil else { return }
        queue.append((type, payload))
        pump()
    }

    private func pump() {
        guard let channel, !awaitingAck, !queue.isEmpty else { return }
        let (type, payload) = queue.removeFirst()
        var bytes = MDR.encode(type: type, seq: seq, payload: payload)
        appendLog((type == MDR.typeData2 ? "→2 " : "→ ") + hex(payload))
        awaitingAck = true
        guard write(&bytes, on: channel) else { return }
        let sent = sentCount &+ 1
        sentCount = sent
        // Don't stall forever if an ACK goes missing.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self, self.awaitingAck, self.sentCount == sent else { return }
            self.appendLog("(no ACK, moving on)")
            self.awaitingAck = false
            self.pump()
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

    // MARK: Incoming

    private func handle(_ frame: MDR.Frame) {
        if frame.type == MDR.typeAck {
            seq = frame.seq ^ 1 // decode only passes 0 or 1
            awaitingAck = false
            pump()
            return
        }
        ack(frame.seq)
        let p = frame.payload
        appendLog((frame.type == MDR.typeData2 ? "←2 " : "← ") + hex(p))
        guard p.count >= 2 else { return }
        if frame.type == MDR.typeData2 { handleTable2(p); return }
        switch p[0] {
        case 0x01: // init reply
            refresh()
        case 0x23, 0x25: // battery reply / notify
            if p.count >= 4 {
                battery = Int(p[2])
                charging = p[3] == 1
                if popupPending {
                    popupPending = false
                    ConnectPopup.shared.show(battery: battery, charging: charging)
                }
            }
        case 0x67, 0x69: // ambient sound control reply / notify
            if p.count >= 7 {
                noiseMode = p[3] == 0 ? .off : (p[4] == 1 ? .ambient : .cancel)
                focusVoice = p[5] == 1
                // Only take levels the Ambient slider covers; outside Ambient mode it may read 0.
                if (1...20).contains(p[6]) { ambientLevel = Double(p[6]) }
            }
        case 0x57, 0x59: // EQ reply / notify
            if p.count >= 3, let preset = EQPreset(rawValue: p[2]) { eq = preset }
            // 57/59 00 <preset> <count> <levels...>, each level 0...20 with 10 = 0 dB.
            if p.count >= 4, p.count >= 4 + Int(p[3]) {
                eqBands = p[4..<(4 + Int(p[3]))].map { Int($0) - 10 }
            }
        default:
            break
        }
    }

    private func handleTable2(_ p: [UInt8]) {
        switch p[0] {
        case 0x37 where p[1] == 0x00, 0x39 where p[1] == 0x00: // paired device list reply / notify
            let (list, playback) = PairedDevice.parseList(p)
            devices = list
            // The playback byte matches the playing device's connection slot (its status byte),
            // not its position in the list: Mac (status 1) playing → 1, S23 (status 2) playing → 2.
            playbackAddress = list.first { playback != nil && playback != 0 && $0.slot == playback }?.address
        case 0x3D: // connection-control / source-switch result: re-read the list
            send(Command2.getDevices, type: MDR.typeData2)
        default:
            break
        }
    }

    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "SonyHeadphones", category: "bluetooth")

    private func appendLog(_ line: String) {
        // Lines can hold device names and addresses: private in the system log.
        Self.logger.info("\(line, privacy: .private)")
        log.append(line)
        if log.count > 200 { log.removeFirst(log.count - 200) }
    }

    private func hex(_ b: [UInt8]) -> String { b.map { String(format: "%02X", $0) }.joined(separator: " ") }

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
            self.stepGeneration += 1
            self.queue.removeAll()
            self.awaitingAck = false
            self.link = .connected
            self.send(Command.initialize)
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
            guard let current = self.channel, current === ref.channel, self.link == .connected else { return }
            self.appendLog("Connection closed")
            self.connectionLost()
        }
    }
}
