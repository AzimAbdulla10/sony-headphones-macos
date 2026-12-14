import Foundation
import IOBluetooth

/// Talks to a paired WH-CH720N over RFCOMM (Bluetooth Classic).
@MainActor
final class Headphones: NSObject, ObservableObject, IOBluetoothRFCOMMChannelDelegate {
    @Published var status = "Not connected"
    @Published var connected = false
    @Published var battery: Int?
    @Published var charging = false
    @Published var noiseMode: NoiseMode = .cancel
    @Published var ambientLevel: Double = 20
    @Published var focusVoice = false
    @Published var eq: EQPreset = .off
    /// EQ band levels from the headphones, -10...+10. Assumed order: 400, 1k, 2.5k, 6.3k, 16k, Clear Bass.
    @Published var eqBands: [Int] = []
    @Published var log: [String] = []
    @Published var devices: [PairedDevice] = []
    @Published var playbackAddress: String?
    @Published var showLog = false
    /// Which screen the panel shows.
    @Published var page: Page = .main
    enum Page { case main, ambient, equalizer }

    /// Sony's v2 control service.
    private let serviceUUID = IOBluetoothSDPUUID(bytes: [UInt8]([
        0x95, 0x6C, 0x7B, 0x26, 0xD4, 0x9A, 0x4B, 0xA8,
        0xB0, 0x3F, 0xB1, 0x7D, 0x39, 0x3C, 0xB6, 0xE2,
    ]), length: 16)

    private var device: IOBluetoothDevice?
    private var channel: IOBluetoothRFCOMMChannel?
    private var rx: [UInt8] = []
    private var seq: UInt8 = 0
    private var announceNext = false
    /// This Mac's Bluetooth address in the headphones' format ("FC:B2:...").
    private lazy var macAddress = IOBluetoothHostController.default()?.addressAsString()?
        .uppercased().replacingOccurrences(of: "-", with: ":")
    private var queue: [(type: UInt8, payload: [UInt8])] = []
    private var awaitingAck = false
    private var sentCount = 0

    func connect() {
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        guard let dev = paired.first(where: { ($0.name ?? "").contains("CH720N") }) else {
            status = "No paired WH-CH720N found. Pair it in System Settings first."
            return
        }
        device = dev
        status = "Connecting to \(dev.name ?? "headphones")…"
        appendLog("Found \(dev.name ?? "?") \(dev.addressString ?? ""), connected=\(dev.isConnected())")
        if !dev.isConnected() { appendLog("openConnection → \(dev.openConnection())") }
        logServices(dev, label: "Cached")
        if dev.getServiceRecord(for: serviceUUID) != nil {
            appendLog("Sony service in cache, opening channel")
            openChannel(on: dev)
        } else {
            let r = dev.performSDPQuery(self, uuids: [serviceUUID])
            appendLog("performSDPQuery → \(r)")
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
                guard let self, !self.connected, self.status.hasPrefix("Connecting") else { return }
                self.status = "Timed out. Open the protocol log and send it over."
            }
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
        Task { @MainActor in
            self.appendLog("SDP complete, status \(status)")
            self.logServices(device, label: "SDP")
            self.openChannel(on: device)
        }
    }

    private func openChannel(on dev: IOBluetoothDevice) {
        guard let record = dev.getServiceRecord(for: serviceUUID) else {
            status = "Sony control service not found on device."
            return
        }
        var channelID: BluetoothRFCOMMChannelID = 0
        guard record.getRFCOMMChannelID(&channelID) == kIOReturnSuccess else {
            status = "Could not read RFCOMM channel."
            return
        }
        var ch: IOBluetoothRFCOMMChannel?
        appendLog("Opening RFCOMM channel \(channelID)")
        let r = dev.openRFCOMMChannelAsync(&ch, withChannelID: channelID, delegate: self)
        appendLog("openRFCOMMChannelAsync → \(r)")
        if r != kIOReturnSuccess { status = "RFCOMM open failed (\(r))." }
        channel = ch
    }

    func disconnect() {
        channel?.close()
        channel = nil
        queue.removeAll()
        awaitingAck = false
        connected = false
        status = "Disconnected"
    }

    // MARK: Commands

    func refresh() {
        send(Command.getBattery)
        send(Command.getNoise)
        send(Command.getEQ)
        send(Command2.getDevices, type: MDR.typeData2)
    }

    /// `announce`: beep for the new mode once the headphones confirm it.
    func applyNoise(announce: Bool = false) {
        announceNext = announce
        send(Command.setNoise(noiseMode, ambientLevel: UInt8(ambientLevel), focusVoice: focusVoice))
    }

    func applyEQ() { send(Command.setEQ(eq)) }

    func switchPlayback(to device: PairedDevice) {
        send(Command2.switchPlayback(device.address), type: MDR.typeData2)
    }

    func setConnected(_ device: PairedDevice, _ connect: Bool) {
        send(Command2.connectionControl(connect ? 1 : 0, device.address), type: MDR.typeData2)
    }


    /// The headphones drop a command sent before they've ACKed the previous one,
    /// so commands go out one at a time.
    private func send(_ payload: [UInt8], type: UInt8 = MDR.typeData) {
        queue.append((type, payload))
        pump()
    }

    private func pump() {
        guard let channel, !awaitingAck, !queue.isEmpty else { return }
        let (type, payload) = queue.removeFirst()
        var bytes = MDR.encode(type: type, seq: seq, payload: payload)
        appendLog((type == MDR.typeData2 ? "→2 " : "→ ") + hex(payload))
        awaitingAck = true
        channel.writeSync(&bytes, length: UInt16(bytes.count))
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
        var bytes = MDR.encode(type: MDR.typeAck, seq: 1 - frameSeq, payload: [])
        channel?.writeSync(&bytes, length: UInt16(bytes.count))
    }

    // MARK: Incoming

    private func handle(_ frame: MDR.Frame) {
        if frame.type == MDR.typeAck {
            seq = 1 - frame.seq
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
            if p.count >= 4 { battery = Int(p[2]); charging = p[3] == 1 }
        case 0x67, 0x69: // ambient sound control reply / notify
            if p.count >= 7 {
                noiseMode = p[3] == 0 ? .off : (p[4] == 1 ? .ambient : .cancel)
                focusVoice = p[5] == 1
                ambientLevel = Double(p[6])
                if p[0] == 0x69, announceNext {
                    announceNext = false
                    // Sound from the Mac makes the headphones switch playback to it, cutting off
                    // another device that's playing, so only beep when no other device is.
                    if playbackAddress == nil || playbackAddress == macAddress { Beeps.play(for: noiseMode) }
                }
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

    private func appendLog(_ line: String) {
        print(line)
        fflush(stdout)
        log.append(line)
        if log.count > 200 { log.removeFirst(log.count - 200) }
    }

    private func hex(_ b: [UInt8]) -> String { b.map { String(format: "%02X", $0) }.joined(separator: " ") }

    // MARK: IOBluetoothRFCOMMChannelDelegate

    nonisolated func rfcommChannelOpenComplete(_ ch: IOBluetoothRFCOMMChannel!, status error: IOReturn) {
        Task { @MainActor in
            guard error == kIOReturnSuccess else { self.status = "Channel open failed (\(error))."; return }
            self.connected = true
            self.status = "Connected"
            self.send(Command.initialize)
        }
    }

    nonisolated func rfcommChannelData(_ ch: IOBluetoothRFCOMMChannel!, data ptr: UnsafeMutableRawPointer!, length: Int) {
        let bytes = Array(UnsafeRawBufferPointer(start: ptr, count: length))
        Task { @MainActor in
            self.rx += bytes
            for frame in MDR.decode(&self.rx) { self.handle(frame) }
        }
    }

    nonisolated func rfcommChannelClosed(_ ch: IOBluetoothRFCOMMChannel!) {
        Task { @MainActor in
            self.connected = false
            self.channel = nil
            self.queue.removeAll()
            self.awaitingAck = false
            self.status = "Disconnected"
        }
    }
}
