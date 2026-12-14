import ServiceManagement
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
            if phones.connected, let b = phones.battery { Text("\(b)%") }
        }
        .menuBarExtraStyle(.window)
    }
}

// MARK: - Theme (matches the Sony app's dark theme)

enum Theme {
    static let hero = Color(.sRGB, white: 101 / 255)          // same gray as the product photo background
    static let background = Color(.sRGB, red: 18 / 255, green: 20 / 255, blue: 22 / 255)
    static let card = Color(.sRGB, red: 51 / 255, green: 55 / 255, blue: 58 / 255)
    static let text = Color(.sRGB, white: 0.92)
    static let secondary = Color(.sRGB, white: 0.74)
    static let ring = Color(.sRGB, white: 0.55)
    static let accent = Color(.sRGB, red: 182 / 255, green: 194 / 255, blue: 1)
    static let onAccent = Color(.sRGB, red: 30 / 255, green: 42 / 255, blue: 94 / 255)
    static let raised = Color(.sRGB, red: 27 / 255, green: 30 / 255, blue: 33 / 255)   // mode switch, row group
    static let divider = Color(.sRGB, red: 42 / 255, green: 46 / 255, blue: 50 / 255)
    static let faint = Color(.sRGB, red: 140 / 255, green: 144 / 255, blue: 149 / 255)  // chevrons
}

// MARK: - Panel

struct PanelView: View {
    @ObservedObject var phones: Headphones

    var body: some View {
        Group {
            switch phones.page {
            case .main: MainScreen(phones: phones)
            case .ambient: AmbientScreen(phones: phones)
            case .equalizer: EqualizerScreen(phones: phones)
            case .devices: DevicesScreen(phones: phones)
            }
        }
        .frame(width: 320)
        .fixedSize(horizontal: false, vertical: true)
        .background(Theme.background)
        .background(WindowFitter())
        // Keep the content pinned to the top while the window grows or shrinks,
        // so nothing above a change jumps around.
        .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
        .background(Theme.background)
        .environment(\.colorScheme, .dark)
        .tint(Theme.accent)
        .onAppear { phones.panelOpened() }
    }
}

/// The menu bar window grows when the content gets taller but never shrinks back,
/// leaving empty space. This sits behind the content, takes its size, and resizes
/// the window to match, keeping the top edge pinned under the menu bar. Once the
/// panel is showing, the resize glides in step with the content's own animation.
struct WindowFitter: NSViewRepresentable {
    static let duration = 0.25

    func makeNSView(context: Context) -> NSView { FitView() }
    func updateNSView(_ view: NSView, context: Context) {}

    final class FitView: NSView {
        private var settled = false

        override func setFrameSize(_ size: NSSize) { super.setFrameSize(size); fit() }
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); settled = false; fit() }

        private func fit() {
            DispatchQueue.main.async { [weak self] in
                guard let self, let window = self.window, self.frame.height > 0 else { return }
                let content = window.contentRect(forFrameRect: window.frame)
                let height = self.frame.height
                guard abs(content.height - height) > 0.5 else { self.settled = true; return }
                let target = NSRect(x: content.minX, y: content.maxY - height, width: content.width, height: height)
                let frame = window.frameRect(forContentRect: target)
                if self.settled && window.isVisible {
                    NSAnimationContext.runAnimationGroup { context in
                        context.duration = WindowFitter.duration
                        context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                        window.animator().setFrame(frame, display: true)
                    }
                } else {
                    window.setFrame(frame, display: true)
                    self.settled = true
                }
            }
        }
    }
}

struct MainScreen: View {
    @ObservedObject var phones: Headphones

    var body: some View {
        VStack(spacing: 0) {
            Hero(phones: phones)
            if phones.connected {
                ModeSwitch(phones: phones).padding(.top, 14)
                ModeName(mode: phones.noiseMode).padding(.top, 8)
                QuickRows(phones: phones).padding(.top, 14)
            }
            if phones.showLog { LogCard(log: phones.log).padding(.horizontal, 12).padding(.top, 10) }
        }
        .padding(.bottom, 12)
    }
}

/// Dark rounded card with a title and an optional chevron, like the Sony app's shortcuts.
struct SonyCard<Content: View>: View {
    let title: String
    var chevron = false
    /// When set, the title row is a button that opens a detail screen.
    var open: (() -> Void)? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            let header = HStack {
                Text(title).font(.system(size: 14)).foregroundStyle(Theme.text)
                Spacer()
                if chevron || open != nil {
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.secondary)
                }
            }
            if let open {
                Button(action: open) { header.contentShape(Rectangle()) }.buttonStyle(.plain)
            } else {
                header
            }
            content
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// Title bar with a back arrow, for the detail screens.
struct ScreenHeader: View {
    let title: String
    let back: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: back) {
                Image(systemName: "chevron.left").font(.system(size: 15, weight: .semibold))
                    .frame(width: 28, height: 28).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Text(title).font(.system(size: 17, weight: .bold))
            Spacer()
        }
        .foregroundStyle(Theme.text)
        .padding(.horizontal, 12).padding(.vertical, 10)
    }
}

// MARK: - Hero

/// The headphones under a soft light, then the name and battery (or, while not connected,
/// what's going on).
struct Hero: View {
    @ObservedObject var phones: Headphones

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                EllipticalGradient(colors: [Color.white.opacity(0.10), Color.white.opacity(0)])
                    .frame(width: 210, height: 148).offset(y: -2)
                EllipticalGradient(colors: [Color.black.opacity(0.6), Color.black.opacity(0)])
                    .frame(width: 92, height: 14).offset(y: 55)
                ProductImage(cutout: true).frame(width: 84, height: 112)
            }
            .frame(height: 116)
            VStack(spacing: 4) {
                Text("WH-CH720N").font(.system(size: 18, weight: .semibold)).foregroundStyle(Theme.text)
                if phones.connected, let b = phones.battery {
                    HStack(spacing: 6) {
                        BatteryGlyph(level: b, color: Theme.secondary).frame(width: 22, height: 11)
                        Text("\(b)%").font(.system(size: 13))
                        if phones.charging { Image(systemName: "bolt.fill").font(.caption) }
                    }
                    .foregroundStyle(Theme.secondary)
                } else if !phones.connected {
                    LinkStatus(phones: phones).padding(.top, 2)
                }
            }
            .padding(.top, 8)
        }
        .padding(.top, 16)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .topTrailing) { SettingsMenu(phones: phones).padding(.top, 8) }
    }
}

/// While not connected: what's going on in plain words, and the one useful action.
struct LinkStatus: View {
    @ObservedObject var phones: Headphones

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                if phones.link == .connecting { ProgressView().controlSize(.small) }
                Text(title).font(.system(size: 14, weight: .semibold))
            }
            if let detail {
                Text(detail).font(.system(size: 12)).opacity(0.8)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            action.padding(.top, 4)
        }
        .foregroundStyle(Theme.text)
        .padding(.horizontal, 24)
    }

    private var title: String {
        switch phones.link {
        case .connected: "Connected"
        case .connecting: "Connecting…"
        case .notConnected: phones.manualDisconnect ? "Disconnected" : "Not connected"
        case .notPaired: "Not paired with this Mac"
        case .bluetoothOff: "Bluetooth is off"
        case .failed: "Couldn't connect"
        }
    }

    private var detail: String? {
        switch phones.link {
        case .notConnected where !phones.manualDisconnect: "Turn on your headphones and they'll connect automatically."
        case .notPaired: "Pair your WH-CH720N in Bluetooth settings first."
        case .bluetoothOff: "Turn on Bluetooth to use your headphones."
        case .failed: "Make sure your headphones are on and nearby."
        default: nil
        }
    }

    @ViewBuilder private var action: some View {
        switch phones.link {
        case .notPaired, .bluetoothOff:
            Button("Open Bluetooth Settings") {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.bluetooth")!)
            }
            .buttonStyle(PillStyle(filled: true))
        case .notConnected:
            Button("Connect") { phones.connect() }.buttonStyle(PillStyle(filled: true))
        case .failed:
            Button("Try Again") { phones.connect() }.buttonStyle(PillStyle(filled: true))
        case .connected, .connecting:
            EmptyView()
        }
    }
}

/// The product photo: inside the app when built with scripts/build-app.sh, or straight
/// from the repo's Resources folder under `swift run`. Falls back to the built-in drawing.
struct ProductImage: View {
    /// The headphones alone, with the photo's gray background removed.
    var cutout = false

    private static let photo = load("headphones")
    private static let cutoutPhoto = load("headphones-cutout")

    private static func load(_ name: String) -> NSImage? {
        if let url = Bundle.main.url(forResource: name, withExtension: "png") {
            return NSImage(contentsOf: url)
        }
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Resources/\(name).png").standardized
        return NSImage(contentsOf: repo)
    }

    var body: some View {
        if let photo = cutout ? Self.cutoutPhoto : Self.photo {
            Image(nsImage: photo).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
        } else {
            HeadphonesArt()
        }
    }
}

struct SettingsMenu: View {
    @ObservedObject var phones: Headphones
    @ObservedObject var prefs = Prefs.shared

    var body: some View {
        Menu {
            Button("Refresh") { phones.refresh() }.disabled(!phones.connected)
            Toggle("Show protocol log", isOn: $phones.showLog)
            Toggle("Show popup when connected", isOn: $prefs.connectPopup)
            if LoginItem.available {
                Toggle("Open at Login", isOn: $prefs.openAtLogin)
            }
            Divider()
            if phones.connected {
                Button("Disconnect from headphones") { phones.disconnect() }
            } else {
                Button("Connect to headphones") { phones.connect() }
            }
            Divider()
            Button("Quit") { NSApplication.shared.terminate(nil) }
        } label: {
            Image(systemName: "ellipsis").rotationEffect(.degrees(90))
                .font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.text)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .padding(.trailing, 14)
    }
}

/// Start at login via macOS's login items. Only works when running as an app bundle.
enum LoginItem {
    static var available: Bool { Bundle.main.bundleURL.pathExtension == "app" }
    static var enabled: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                print("Open at Login: \(error.localizedDescription)")
            }
        }
    }
}

// MARK: - Ambient Sound Control

/// The three modes as one switch; the highlight slides to the chosen one.
struct ModeSwitch: View {
    @ObservedObject var phones: Headphones

    var body: some View {
        let index = CGFloat(NoiseMode.allCases.firstIndex(of: phones.noiseMode) ?? 0)
        ZStack(alignment: .leading) {
            Capsule().fill(Theme.accent).frame(width: 64, height: 42).offset(x: index * 64)
            HStack(spacing: 0) {
                ForEach(NoiseMode.allCases) { mode in
                    Button {
                        phones.noiseMode = mode
                        phones.applyNoise(announce: true)
                    } label: {
                        Glyph(kind: mode.glyph, color: mode == phones.noiseMode ? Theme.onAccent : Theme.text)
                            .frame(width: 24, height: 24)
                            .frame(width: 64, height: 42)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(mode.sonyName)
                    .accessibilityLabel(mode.sonyName)
                }
            }
        }
        .padding(5)
        .background(Theme.raised, in: Capsule())
        .animation(.spring(response: 0.35, dampingFraction: 0.86), value: phones.noiseMode)
    }
}

/// The chosen mode's name under the switch, cross-fading when it changes.
struct ModeName: View {
    let mode: NoiseMode

    var body: some View {
        ZStack {
            ForEach(NoiseMode.allCases) { m in
                // The old name fades out before the new one fades in, so the two never overlap.
                Text(m.sonyName).opacity(m == mode ? 1 : 0).accessibilityHidden(m != mode)
                    .animation(m == mode ? .easeOut(duration: 0.15).delay(0.1) : .easeIn(duration: 0.1), value: mode)
            }
        }
        .font(.system(size: 12.5, weight: .medium))
        .foregroundStyle(Theme.text)
    }
}

/// One group of rows that open the detail screens. The Ambient row only shows in Ambient mode.
struct QuickRows: View {
    @ObservedObject var phones: Headphones

    var body: some View {
        let playing = phones.devices.first { $0.address == phones.playbackAddress }
        let connectedCount = phones.devices.filter(\.connected).count
        VStack(spacing: 0) {
            // Always there, folded shut outside Ambient mode, so it can fold open and shut
            // smoothly with the rows below sliding into its place.
            let ambient = phones.noiseMode == .ambient
            VStack(spacing: 0) {
                PanelRow(title: "Ambient level", value: "\(Int(phones.ambientLevel))",
                         action: { phones.page = .ambient }) {
                    Glyph(kind: .ambient, color: Theme.text)
                }
                RowDivider()
            }
            .frame(height: ambient ? nil : 0, alignment: .top)
            .clipped()
            .opacity(ambient ? 1 : 0)
            .allowsHitTesting(ambient)
            .accessibilityHidden(!ambient)
            PanelRow(title: "Equalizer", value: phones.eq.name, action: { phones.page = .equalizer }) {
                Glyph(kind: .eqSliders, color: Theme.text)
            }
            RowDivider()
            PanelRow(title: playing == nil ? "Devices" : "Playing on",
                     value: playing?.name ?? (connectedCount > 0 ? "\(connectedCount) connected" : ""),
                     action: { phones.page = .devices }) {
                Image(systemName: "speaker.wave.2.fill").font(.system(size: 12))
            }
        }
        .background(Theme.raised)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.horizontal, 12)
        .animation(.easeInOut(duration: WindowFitter.duration), value: phones.noiseMode == .ambient)
    }
}

struct PanelRow<Icon: View>: View {
    let title: String
    let value: String
    let action: () -> Void
    @ViewBuilder var icon: Icon

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                icon.frame(width: 18, height: 18)
                Text(title).font(.system(size: 13.5))
                Spacer(minLength: 8)
                Text(value).font(.system(size: 12.5)).foregroundStyle(Theme.secondary).lineLimit(1)
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.faint)
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 12)
            .frame(height: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowStyle())
    }
}

struct RowDivider: View {
    var body: some View {
        Rectangle().fill(Theme.divider).frame(height: 1).padding(.leading, 40)
    }
}

struct ModeButtons: View {
    @ObservedObject var phones: Headphones

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(NoiseMode.allCases) { mode in
                RoundOption(glyph: mode.glyph, label: mode.sonyName, selected: phones.noiseMode == mode) {
                    phones.noiseMode = mode
                    phones.applyNoise(announce: true)
                }
            }
        }
    }
}

/// Full Ambient Sound Control screen, opened from the card's chevron as in Sony's app.
/// The level and Focus on Voice stay visible (dimmed outside Ambient) so the height never changes.
struct AmbientScreen: View {
    @ObservedObject var phones: Headphones

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "Ambient Sound Control") { phones.page = .main }
            VStack(spacing: 8) {
                SonyCard(title: "Mode") { ModeButtons(phones: phones) }
                SonyCard(title: "Ambient Sound") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 10) {
                            Text("Level").font(.caption).foregroundStyle(Theme.secondary)
                            Slider(value: $phones.ambientLevel, in: 1...20, step: 1) { editing in
                                if !editing { phones.applyNoise() }
                            }
                            Text("\(Int(phones.ambientLevel))").font(.caption.monospacedDigit())
                                .foregroundStyle(Theme.text).frame(width: 20, alignment: .trailing)
                        }
                        Toggle("Focus on Voice", isOn: Binding(get: { phones.focusVoice },
                                                               set: { phones.focusVoice = $0; phones.applyNoise() }))
                            .toggleStyle(.switch).controlSize(.small)
                            .font(.system(size: 13)).foregroundStyle(Theme.text)
                    }
                    .disabled(phones.noiseMode != .ambient)
                    .opacity(phones.noiseMode == .ambient ? 1 : 0.4)
                }
            }
            .padding(10)
        }
    }
}

extension NoiseMode {
    var glyph: GlyphKind {
        switch self { case .cancel: .noiseCancel; case .ambient: .ambient; case .off: .off }
    }
    var sonyName: String {
        switch self { case .cancel: "Noise Canceling"; case .ambient: "Ambient Sound"; case .off: "Off" }
    }
}

/// Circle button with a line icon and a label underneath.
struct RoundOption: View {
    let glyph: GlyphKind
    let label: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ZStack {
                    Circle().fill(selected ? Theme.accent : Color.clear)
                    Circle().strokeBorder(selected ? Color.clear : Theme.ring, lineWidth: 2)
                    Glyph(kind: glyph, color: selected ? Theme.onAccent : Theme.text).frame(width: 26, height: 26)
                }
                .frame(width: 46, height: 46)
                Text(label).font(.system(size: 12)).foregroundStyle(Theme.text)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Connect to 2 devices

struct DevicesScreen: View {
    @ObservedObject var phones: Headphones

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "Devices") { phones.page = .main }
            DevicesCard(phones: phones).padding(10)
        }
    }
}

struct DevicesCard: View {
    @ObservedObject var phones: Headphones

    var body: some View {
        let connected = phones.devices.filter(\.connected).sorted { $0.slot < $1.slot }
        let others = phones.devices.filter { !$0.connected }
        SonyCard(title: "Connect to 2 devices simultaneously") {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(connected) { d in
                    let playing = d.address == phones.playbackAddress
                    Button { phones.switchPlayback(to: d) } label: {
                        HStack(spacing: 10) {
                            Text("\(d.slot).").font(.system(size: 15, weight: .bold)).frame(width: 22, alignment: .leading)
                            Image(systemName: "speaker.wave.2.fill").font(.system(size: 13))
                                .frame(width: 22).opacity(playing ? 1 : 0)
                            Text(d.name).font(.system(size: 15, weight: .bold)).lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(Theme.text)
                        .padding(.vertical, 6).padding(.horizontal, 6)
                        .background(RoundedRectangle(cornerRadius: 8).fill(playing ? Theme.accent.opacity(0.12) : .clear))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(playing ? "Playing audio" : "Play audio from this device")
                    .contextMenu { Button("Disconnect") { phones.setConnected(d, false) } }
                }
                if !others.isEmpty {
                    Text("Paired").font(.caption).foregroundStyle(Theme.secondary).padding(.top, 6)
                    ForEach(others) { d in
                        HStack {
                            Text(d.name).font(.system(size: 13)).foregroundStyle(Theme.secondary)
                            Spacer()
                            Button("Connect") { phones.setConnected(d, true) }.buttonStyle(PillStyle(filled: false))
                        }
                        .padding(.horizontal, 6)
                    }
                }
            }
        }
    }
}

// MARK: - Log

struct LogCard: View {
    let log: [String]

    var body: some View {
        SonyCard(title: "Protocol log") {
            ScrollView {
                Text(log.joined(separator: "\n"))
                    .font(.system(size: 9, design: .monospaced)).foregroundStyle(Theme.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .frame(height: 120)
        }
    }
}

// MARK: - Styles

/// Rows darken slightly while pressed.
struct RowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background(Color.white.opacity(configuration.isPressed ? 0.06 : 0))
    }
}

struct PillStyle: ButtonStyle {
    var filled: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 14).padding(.vertical, 5)
            .foregroundStyle(filled ? Theme.onAccent : Theme.accent)
            .background(Capsule().fill(filled ? Theme.accent : Color.clear))
            .overlay(Capsule().strokeBorder(Theme.accent, lineWidth: filled ? 0 : 1.5))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
