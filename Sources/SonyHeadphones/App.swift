import SwiftUI

@main
struct SonyHeadphonesApp: App {
    @StateObject private var phones = Headphones()

    init() { Snapshot.runIfRequested() }

    var body: some Scene {
        MenuBarExtra {
            PanelView(phones: phones)
        } label: {
            Image(systemName: "headphones")
            if let b = phones.battery { Text("\(b)%") }
        }
        .menuBarExtraStyle(.window)
    }
}

// MARK: - Panel

struct PanelView: View {
    @ObservedObject var phones: Headphones

    var body: some View {
        VStack(spacing: 12) {
            HeroCard(phones: phones)
            if phones.connected {
                NoiseCard(phones: phones)
                EQCard(phones: phones)
                if !phones.devices.isEmpty { DevicesCard(phones: phones) }
            }
            if phones.showLog { LogCard(log: phones.log) }
            Footer(phones: phones)
        }
        .padding(14)
        .frame(width: 340)
        .onAppear { if !phones.connected { phones.connect() } }
    }
}

/// Rounded container used by every section.
struct Card<Content: View>: View {
    var title: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// MARK: - Hero

struct HeroCard: View {
    @ObservedObject var phones: Headphones

    var body: some View {
        Card {
            HStack(spacing: 14) {
                HeadphonesArt().frame(width: 78, height: 78)
                VStack(alignment: .leading, spacing: 6) {
                    Text("WH-CH720N").font(.title3.weight(.semibold))
                    HStack(spacing: 5) {
                        Circle().fill(phones.connected ? Color.green : Color.secondary)
                            .frame(width: 7, height: 7)
                        Text(phones.connected ? "Connected" : phones.status)
                            .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                    if let b = phones.battery, phones.connected {
                        BatteryBar(level: b, charging: phones.charging)
                    } else if !phones.connected {
                        Button("Connect") { phones.connect() }.controlSize(.small)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

struct BatteryBar: View {
    let level: Int
    let charging: Bool

    var body: some View {
        HStack(spacing: 8) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule().fill(level <= 20 ? Color.orange : Color.green)
                        .frame(width: g.size.width * CGFloat(min(max(level, 0), 100)) / 100)
                }
            }
            .frame(width: 90, height: 6)
            Text("\(level)%").font(.caption.monospacedDigit())
            if charging { Image(systemName: "bolt.fill").font(.caption2).foregroundStyle(.yellow) }
        }
    }
}

// MARK: - Noise control

struct NoiseCard: View {
    @ObservedObject var phones: Headphones

    var body: some View {
        Card(title: "Noise control") {
            HStack(spacing: 8) {
                ForEach(NoiseMode.allCases) { mode in
                    Button {
                        phones.noiseMode = mode
                        phones.applyNoise(announce: true)
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: mode.symbol).font(.system(size: 17, weight: .medium))
                            Text(mode.shortName).font(.caption)
                        }
                        .frame(maxWidth: .infinity, minHeight: 56)
                    }
                    .buttonStyle(TileStyle(selected: phones.noiseMode == mode))
                }
            }
            if phones.noiseMode == .ambient {
                HStack(spacing: 8) {
                    Image(systemName: "speaker.wave.1").foregroundStyle(.secondary)
                    Slider(value: $phones.ambientLevel, in: 1...20, step: 1) { editing in
                        if !editing { phones.applyNoise() }
                    }
                    Text("\(Int(phones.ambientLevel))").font(.caption.monospacedDigit())
                        .frame(width: 20, alignment: .trailing)
                }
                Toggle("Focus on voice", isOn: Binding(get: { phones.focusVoice },
                                                       set: { phones.focusVoice = $0; phones.applyNoise() }))
                    .toggleStyle(.switch).controlSize(.small).font(.callout)
            }
        }
    }
}

extension NoiseMode {
    var symbol: String {
        switch self {
        case .cancel: "shield.lefthalf.filled"
        case .ambient: "ear"
        case .off: "circle.slash"
        }
    }
    var shortName: String {
        switch self {
        case .cancel: "Noise Cancel"
        case .ambient: "Ambient"
        case .off: "Off"
        }
    }
}

// MARK: - Equalizer

struct EQCard: View {
    @ObservedObject var phones: Headphones
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 3)

    var body: some View {
        Card(title: "Equalizer") {
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(EQPreset.allCases) { preset in
                    Button {
                        phones.eq = preset
                        phones.applyEQ()
                    } label: {
                        Text(preset.name).font(.caption).lineLimit(1)
                            .frame(maxWidth: .infinity, minHeight: 26)
                    }
                    .buttonStyle(TileStyle(selected: phones.eq == preset, radius: 13))
                }
            }
        }
    }
}

// MARK: - Devices

struct DevicesCard: View {
    @ObservedObject var phones: Headphones

    var body: some View {
        Card(title: "Devices") {
            VStack(spacing: 4) {
                ForEach(phones.devices) { d in
                    let playing = d.address == phones.playbackAddress
                    Button { phones.switchPlayback(to: d) } label: {
                        HStack(spacing: 10) {
                            Image(systemName: d.symbol)
                                .font(.system(size: 15))
                                .frame(width: 22)
                                .foregroundStyle(d.connected ? Color.primary : Color.secondary)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(d.name).font(.callout)
                                    .foregroundStyle(d.connected ? Color.primary : Color.secondary)
                                Text(playing ? "Playing" : (d.connected ? "Connected" : "Not connected"))
                                    .font(.caption2).foregroundStyle(playing ? Color.accentColor : Color.secondary)
                            }
                            Spacer()
                            if playing {
                                Image(systemName: "speaker.wave.2.fill").foregroundStyle(Color.accentColor)
                            }
                        }
                        .padding(.vertical, 6).padding(.horizontal, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(TileStyle(selected: playing, radius: 8, subtle: true))
                    .disabled(!d.connected)
                    .help(d.connected ? "Play audio from this device. Right-click for more." : "Right-click to connect")
                    .contextMenu {
                        if d.connected {
                            Button("Disconnect") { phones.setConnected(d, false) }
                        } else {
                            Button("Connect") { phones.setConnected(d, true) }
                        }
                    }
                }
            }
        }
    }
}

extension PairedDevice {
    /// Icon guessed from the device name; the headphones don't report a device type.
    var symbol: String {
        let n = name.lowercased()
        if n.contains("macbook") { return "laptopcomputer" }
        if n.contains("imac") || n.contains("pc") || n.contains("desktop") { return "desktopcomputer" }
        if n.contains("ipad") || n.contains("tab") { return "ipad" }
        if n.contains("tv") { return "tv" }
        return "iphone"
    }
}

// MARK: - Log and footer

struct LogCard: View {
    let log: [String]

    var body: some View {
        Card(title: "Protocol log") {
            ScrollView {
                Text(log.joined(separator: "\n"))
                    .font(.system(size: 9, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .frame(height: 120)
        }
    }
}

struct Footer: View {
    @ObservedObject var phones: Headphones

    var body: some View {
        HStack {
            Button { phones.refresh() } label: { Image(systemName: "arrow.clockwise") }
                .help("Refresh")
                .disabled(!phones.connected)
            Spacer()
            Menu {
                Toggle("Show protocol log", isOn: $phones.showLog)
                Divider()
                if phones.connected {
                    Button("Disconnect from headphones") { phones.disconnect() }
                } else {
                    Button("Connect to headphones") { phones.connect() }
                }
                Divider()
                Button("Quit") { NSApplication.shared.terminate(nil) }
            } label: {
                Image(systemName: "gearshape")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 4)
    }
}

// MARK: - Styles

/// Selectable tile: filled with the accent color when selected.
struct TileStyle: ButtonStyle {
    var selected: Bool
    var radius: CGFloat = 10
    var subtle = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(selected && !subtle ? Color.white : Color.primary)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(selected
                          ? (subtle ? Color.accentColor.opacity(0.15) : Color.accentColor)
                          : Color.primary.opacity(subtle ? 0 : 0.06))
            )
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}
