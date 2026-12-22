import os
import ServiceManagement
import SwiftUI

@main
struct SonyHeadphonesApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() { Snapshot.runIfRequested() }

    // The menu bar icon and its panel are AppKit (see StatusPanel). SwiftUI still wants a
    // scene, so this is one that never shows.
    var body: some Scene {
        MenuBarExtra("Sony Headphone Control", isInserted: .constant(false)) { EmptyView() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var panel: StatusPanel?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let phones = Headphones()
        panel = StatusPanel(phones: phones)
        HotKeys.shared.perform = { phones.perform($0) }
        HotKeys.shared.enabled = Prefs.shared.shortcuts
        // Not under `swift run`, which has no version of its own to compare.
        if LoginItem.available { Updates.shared.start() }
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
    static let width: CGFloat = 320
    /// How long the panel takes to grow or shrink, shared by the rows and the popover.
    static let resizeDuration = 0.25

    @ObservedObject var phones: Headphones
    /// Told the content's height whenever it changes, so the popover can follow it.
    var onHeight: (CGFloat) -> Void = { _ in }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Detail screens push in from the right, from the rows that open them, and the main
        // screen comes back from the left. Both screens are on screen while they slide, so each
        // reports its own height and the panel follows the one being shown.
        // `page` is captured, so a screen sliding out keeps reporting under its own page.
        let page = phones.page
        return ZStack(alignment: .top) {
            screen(page)
                .frame(width: Self.width)
                .fixedSize(horizontal: false, vertical: true)
                .background(Theme.background)
                .background(GeometryReader { g in
                    Color.clear.preference(key: PanelHeight.self, value: [page: g.size.height])
                })
                .id(page)
                .transition(transition(for: page))
        }
        .clipped()
        .animation(.easeInOut(duration: Self.resizeDuration), value: page)
        .onPreferenceChange(PanelHeight.self) { heights in
            if let height = heights[phones.page] { onHeight(height) }
        }
        // Keep the content pinned to the top while the panel grows or shrinks,
        // so nothing above a change jumps around.
        .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
        .background(Theme.background)
        .environment(\.colorScheme, .dark)
        .tint(Theme.accent)
    }
}

extension PanelView {
    @ViewBuilder private func screen(_ page: Headphones.Page) -> some View {
        switch page {
        case .main: MainScreen(phones: phones)
        case .ambient: AmbientScreen(phones: phones)
        case .equalizer: EqualizerScreen(phones: phones)
        case .devices: DevicesScreen(phones: phones)
        case .settings: SettingsScreen(phones: phones)
        }
    }

    /// The main screen always sits to the left of the detail screens, so it enters and leaves
    /// on that side whichever way you go. With Reduce Motion, screens only fade.
    private func transition(for page: Headphones.Page) -> AnyTransition {
        if reduceMotion { return .opacity }
        return .move(edge: page == .main ? .leading : .trailing)
    }
}

/// Each screen's height, by screen: while two screens slide past each other, the panel
/// should take the height of the one being shown, not the taller of the two.
private struct PanelHeight: PreferenceKey {
    static let defaultValue: [Headphones.Page: CGFloat] = [:]
    static func reduce(value: inout [Headphones.Page: CGFloat], nextValue: () -> [Headphones.Page: CGFloat]) {
        value.merge(nextValue()) { $1 }
    }
}

struct MainScreen: View {
    @ObservedObject var phones: Headphones

    var body: some View {
        VStack(spacing: 0) {
            if phones.connected {
                Hero(phones: phones)
                // Only what this device has: no switch without noise control, no rows without
                // anything to open.
                if !phones.noiseModes.isEmpty {
                    ModeSwitch(phones: phones).padding(.top, 14)
                    ModeName(mode: phones.noiseMode, modes: phones.noiseModes).padding(.top, 8)
                }
                if QuickRows.hasRows(phones) {
                    QuickRows(phones: phones).padding(.top, 14)
                }
            } else {
                OfflineRow(phones: phones)
            }
            Notice(connected: phones.connected)
            if phones.showLog { LogCard(log: phones.log).padding(.horizontal, 12).padding(.top, 10) }
        }
        .padding(.bottom, 12)
    }
}

/// A line at the bottom of the main screen for something to decide, with a way to dismiss it.
struct Notice: View {
    let connected: Bool
    @ObservedObject private var prefs = Prefs.shared
    @ObservedObject private var updates = Updates.shared
    @Environment(\.openURL) private var openURL

    init(connected: Bool) { self.connected = connected }

    var body: some View {
        // Once it has worked, not before: a restart would otherwise leave the menu bar empty.
        if connected, LoginItem.available, !prefs.openAtLogin, !prefs.loginOffered {
            NoticeRow(text: "Open when you log in?", action: "Turn on") {
                prefs.openAtLogin = true
                prefs.loginOffered = true
            } dismiss: {
                prefs.loginOffered = true
            }
        } else if let version = updates.available, version != updates.dismissed {
            NoticeRow(text: "Version \(version) is available", action: "Get it") {
                if let page = Updates.releasePage { openURL(page) }
            } dismiss: {
                updates.dismissed = version
            }
        }
    }
}

struct NoticeRow: View {
    let text: String
    let action: String
    let perform: () -> Void
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Text(text).font(.system(size: 12.5)).foregroundStyle(Theme.text).lineLimit(1)
            Spacer(minLength: 8)
            Button(action, action: perform).buttonStyle(.plain)
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.accent)
            Button(action: dismiss) {
                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.faint)
                    .frame(width: 18, height: 18).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel("Not now").help("Not now")
        }
        .padding(.leading, 12).padding(.trailing, 8).frame(height: 36)
        .background(Theme.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.horizontal, 12).padding(.top, 10)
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
        HStack(spacing: 4) {
            Button(action: back) {
                Image(systemName: "chevron.left").font(.system(size: 13, weight: .semibold))
                    .frame(width: 28, height: 28).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Back")
            Text(title).font(.system(size: 15, weight: .semibold))
            Spacer()
        }
        .foregroundStyle(Theme.text)
        .padding(.horizontal, 8)
        .frame(height: 44)
    }
}

/// Rounded group in the raised colour, like the rows on the main screen.
struct RowGroup<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .frame(maxWidth: .infinity)
            .background(Theme.raised)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Small label above a group.
struct SectionLabel: View {
    let text: String

    var body: some View {
        Text(text).font(.system(size: 11.5, weight: .medium)).foregroundStyle(Theme.faint)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 12).padding(.bottom, 6)
    }
}

// MARK: - Hero

/// The headphones under a soft light, then the name and battery.
struct Hero: View {
    @ObservedObject var phones: Headphones

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                EllipticalGradient(colors: [Color.white.opacity(0.10), Color.white.opacity(0)])
                    .frame(width: 210, height: 148).offset(y: -2)
                EllipticalGradient(colors: [Color.black.opacity(0.6), Color.black.opacity(0)])
                    .frame(width: 92, height: 14).offset(y: 55)
                ProductImage(picture: phones.pictureID, form: phones.model?.form ?? .headphones)
                    .frame(width: 190, height: 112)
            }
            .frame(height: 116)
            VStack(spacing: 4) {
                Text(phones.deviceName).font(.system(size: 18, weight: .semibold)).foregroundStyle(Theme.text)
                    .lineLimit(1)
                if let buds = phones.earbuds {
                    // All three charging at 100% would reach the panel's edges: smaller then.
                    ViewThatFits(in: .horizontal) {
                        batteries(buds)
                        batteries(buds, compact: true)
                    }
                    .foregroundStyle(Theme.secondary)
                    .padding(.horizontal, 20)
                } else if let b = phones.battery {
                    BatteryItem(label: nil, reading: BatteryReading(level: b, charging: phones.charging))
                        .foregroundStyle(Theme.secondary)
                }
            }
            .padding(.top, 8)
        }
        .padding(.top, 16)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .topTrailing) { SettingsMenu(phones: phones).padding(.top, 8).padding(.trailing, 8) }
    }

    /// Earbuds: left, right and case, each where it reports.
    private func batteries(_ buds: Headphones.Earbuds, compact: Bool = false) -> some View {
        HStack(spacing: compact ? 10 : 14) {
            BatteryItem(label: "L", reading: buds.left, compact: compact)
            BatteryItem(label: "R", reading: buds.right, compact: compact)
            if phones.features.battery.cradle != nil { BatteryItem(label: "Case", reading: buds.cradle, compact: compact) }
        }
    }
}

/// One battery: an optional label (L, R, Case), the gauge and the percentage, or a dash when
/// that part isn't reporting (an earbud out of reach, a closed case).
struct BatteryItem: View {
    let label: String?
    let reading: BatteryReading?
    var compact = false

    var body: some View {
        HStack(spacing: compact ? 4 : 5) {
            if let label {
                Text(label).font(.system(size: compact ? 10.5 : 11.5, weight: .medium)).foregroundStyle(Theme.faint)
            }
            if let r = reading {
                BatteryGlyph(level: r.level, color: Theme.secondary)
                    .frame(width: compact ? 18 : 22, height: compact ? 9 : 11)
                Text("\(r.level)%").font(.system(size: compact ? 12 : 13))
                if r.charging { Image(systemName: "bolt.fill").font(.system(size: compact ? 9 : 10)) }
            } else {
                Text("–").font(.system(size: compact ? 12 : 13))
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// While not connected: the headphones in one row, with what's going on and the one
/// useful action. Straight on the panel rather than in a card: a card inside a panel this
/// small reads as a second border just inside the panel's own.
struct OfflineRow: View {
    @ObservedObject var phones: Headphones

    var body: some View {
        HStack(spacing: 10) {
            ProductImage(picture: phones.pictureID, form: phones.model?.form ?? .headphones)
                .frame(width: 50, height: 52)
                .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
            // On as many lines as they need: a name or reason cut short is no help here.
            VStack(alignment: .leading, spacing: 2) {
                Text(phones.deviceName).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.text)
                Text(title).font(.system(size: 12)).foregroundStyle(Theme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            action.fixedSize()
            SettingsMenu(phones: phones).padding(.leading, -4)
        }
        .padding(.leading, 14).padding(.trailing, 4).padding(.top, 12) // the screen adds 12 below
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

    @ViewBuilder private var action: some View {
        switch phones.link {
        case .notPaired, .bluetoothOff:
            Button("Settings") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") {
                    NSWorkspace.shared.open(url)
                }
            }
            .buttonStyle(PillStyle(filled: true))
        case .notConnected:
            Button("Connect") { phones.connect() }.buttonStyle(PillStyle(filled: true))
        case .failed:
            Button("Try Again") { phones.connect() }.buttonStyle(PillStyle(filled: true))
        case .connecting:
            ProgressView().controlSize(.small)
        case .connected:
            EmptyView()
        }
    }
}

/// The product picture from Sony's image server (downloaded the first time a model connects,
/// then cached), or a drawing of the type of device until then or if it can't be fetched.
struct ProductImage: View {
    /// Picture id on Sony's image server, from the model catalog.
    let picture: String?
    let form: ModelCatalog.FormFactor
    @ObservedObject private var pictures = ProductPictures.shared

    init(picture: String?, form: ModelCatalog.FormFactor) {
        self.picture = picture
        self.form = form
    }

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        if let id = picture, let photo = pictures.picture(id) {
            GeometryReader { g in
                let image = Self.scaled(photo, toFit: g.size, scale: displayScale)
                // Centred, but on whole pixels: half a pixel off and it gets smeared.
                Image(nsImage: image)
                    .offset(x: snap((g.size.width - image.size.width) / 2),
                            y: snap((g.size.height - image.size.height) / 2))
            }
        } else if form == .headphones {
            HeadphonesArt().aspectRatio(0.75, contentMode: .fit)
        } else {
            Image(systemName: "earbuds").resizable().aspectRatio(contentMode: .fit)
                .foregroundStyle(Theme.ring).frame(maxWidth: 76, maxHeight: 64)
        }
    }

    private func snap(_ points: CGFloat) -> CGFloat { (points * displayScale).rounded(.down) / displayScale }

    @MainActor private static var cache: [String: NSImage] = [:]

    /// The photo scaled down ahead of time to the exact pixels it fills on screen. Drawn
    /// straight from the full-size photo at a small fraction of its size, most of its pixels
    /// get skipped rather than blended, so the edges and lettering come out jagged.
    @MainActor private static func scaled(_ image: NSImage, toFit box: CGSize, scale: CGFloat) -> NSImage {
        guard box.width > 0, box.height > 0, image.size.width > 0, image.size.height > 0 else { return image }
        let fit = min(box.width / image.size.width, box.height / image.size.height)
        let width = max(Int((image.size.width * fit * scale).rounded()), 1)
        let height = max(Int((image.size.height * fit * scale).rounded()), 1)
        let key = "\(ObjectIdentifier(image).hashValue) \(width)x\(height)"
        if let hit = cache[key] { return hit }
        guard let source = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: source.colorSpace ?? CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return image }
        context.interpolationQuality = .high
        context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let pixels = context.makeImage() else { return image }
        let result = NSImage(cgImage: pixels, size: CGSize(width: CGFloat(width) / scale, height: CGFloat(height) / scale))
        cache[key] = result
        return result
    }
}

struct SettingsMenu: View {
    @ObservedObject var phones: Headphones
    @ObservedObject var prefs = Prefs.shared

    var body: some View {
        Menu {
            if phones.connected {
                Button("Refresh") { phones.refresh() }
                Button("Disconnect from headphones") { phones.disconnect() }
            } else {
                Button("Connect to headphones") { phones.connect() }.disabled(phones.link == .connecting)
            }
            Divider()
            Toggle("Show popup when connected", isOn: $prefs.connectPopup)
            Toggle("Warn when battery is low", isOn: $prefs.lowBatteryAlert)
            if LoginItem.available {
                Toggle("Open at login", isOn: $prefs.openAtLogin)
            }
            Toggle("Check for updates daily", isOn: $prefs.checkForUpdates)
            Menu("Keyboard shortcuts") {
                Toggle("Use shortcuts in any app", isOn: $prefs.shortcuts)
                Divider()
                ForEach(HotKeys.Action.allCases, id: \.self) { action in
                    Button(action.title) { phones.perform(action) }
                        .keyboardShortcut(KeyEquivalent(action.letter), modifiers: [.control, .option, .command])
                        .disabled(!phones.connected)
                }
            }
            Divider()
            Toggle("Show protocol log", isOn: $phones.showLog)
            // For problem reports, which ask for it. `swift run` has none.
            if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
                Text("Version \(version)")
            }
            Divider()
            Button("Quit") { NSApplication.shared.terminate(nil) }
        } label: {
            Image(systemName: "ellipsis").rotationEffect(.degrees(90))
                .font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.text)
                .frame(width: 28, height: 28).contentShape(Rectangle())
        }
        // The borderless menu style draws its own small, tinted icon and ignores all of this.
        .menuStyle(.button).buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Options")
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
                Logger(subsystem: Bundle.main.bundleIdentifier ?? "SonyHeadphones", category: "login")
                    .error("Open at Login: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}

// MARK: - Ambient Sound Control

/// The three modes as one switch; the highlight slides to the chosen one.
struct ModeSwitch: View {
    @ObservedObject var phones: Headphones

    var body: some View {
        let modes = phones.noiseModes
        let index = CGFloat(modes.firstIndex(of: phones.noiseMode) ?? 0)
        ZStack(alignment: .leading) {
            Capsule().fill(Theme.accent).frame(width: 64, height: 42).offset(x: index * 64)
            HStack(spacing: 0) {
                ForEach(modes) { mode in
                    Button {
                        phones.setNoiseMode(mode)
                    } label: {
                        Glyph(kind: mode.glyph, color: mode == phones.noiseMode ? Theme.onAccent : Theme.text)
                            .frame(width: 24, height: 24)
                            .frame(width: 64, height: 42)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(mode.sonyName)
                    .accessibilityLabel(mode.sonyName)
                    .accessibilityAddTraits(mode == phones.noiseMode ? .isSelected : [])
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
    let modes: [NoiseMode]

    var body: some View {
        ZStack {
            ForEach(modes) { m in
                // The old name fades out before the new one fades in, so the two never overlap.
                Text(m.sonyName).opacity(m == mode ? 1 : 0).accessibilityHidden(m != mode)
                    .animation(m == mode ? .easeOut(duration: 0.15).delay(0.1) : .easeIn(duration: 0.1), value: mode)
            }
        }
        .font(.system(size: 12.5, weight: .medium))
        .foregroundStyle(Theme.text)
    }
}

/// One group of rows that open the detail screens, for the features the device has. The
/// Ambient row only shows in Ambient mode.
struct QuickRows: View {
    @ObservedObject var phones: Headphones

    /// The ambient screen has something to set: a level or Focus on Voice.
    static func hasAmbientSettings(_ phones: Headphones) -> Bool {
        guard let n = phones.features.noise, n.hasAmbient else { return false }
        return n.hasLevel || phones.hasFocusVoice
    }

    static func hasRows(_ phones: Headphones) -> Bool {
        hasAmbientSettings(phones) || phones.features.equalizer != nil || phones.features.multipoint != nil
            || phones.features.hasSettings
    }

    var body: some View {
        let playing = phones.devices.first { $0.address == phones.playbackAddress }
        let connectedCount = phones.devices.filter(\.connected).count
        let hasEQ = phones.features.equalizer != nil
        let hasDevices = phones.features.multipoint != nil
        let hasSettings = phones.features.hasSettings
        VStack(spacing: 0) {
            // Always there, folded shut outside Ambient mode, so it can fold open and shut
            // smoothly with the rows below sliding into its place.
            let ambient = phones.noiseMode == .ambient && Self.hasAmbientSettings(phones)
            VStack(spacing: 0) {
                PanelRow(title: phones.features.noise?.hasLevel == true ? "Ambient level" : "Ambient Sound",
                         value: phones.features.noise?.hasLevel == true ? "\(Int(phones.ambientLevel))"
                             : (phones.focusVoice ? "Focus on Voice" : ""),
                         action: { phones.page = .ambient }) {
                    Glyph(kind: .ambient, color: Theme.text)
                }
                if hasEQ || hasDevices || hasSettings { RowDivider() }
            }
            .frame(height: ambient ? nil : 0, alignment: .top)
            .clipped()
            .opacity(ambient ? 1 : 0)
            .allowsHitTesting(ambient)
            .accessibilityHidden(!ambient)
            if hasEQ {
                PanelRow(title: "Equalizer", value: phones.eqPresetName ?? "", action: { phones.page = .equalizer }) {
                    Glyph(kind: .eqSliders, color: Theme.text)
                }
                if hasDevices || hasSettings { RowDivider() }
            }
            if hasDevices {
                PanelRow(title: playing == nil ? "Devices" : "Playing on",
                         value: playing?.name ?? (connectedCount > 0 ? "\(connectedCount) connected" : ""),
                         action: { phones.page = .devices }) {
                    Image(systemName: "speaker.wave.2.fill").font(.system(size: 12))
                }
                if hasSettings { RowDivider() }
            }
            if hasSettings {
                PanelRow(title: "Settings", value: "", action: { phones.page = .settings }) {
                    Image(systemName: "gearshape").font(.system(size: 13))
                }
            }
        }
        .background(Theme.raised)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.horizontal, 12)
        .animation(.easeInOut(duration: PanelView.resizeDuration), value: phones.noiseMode == .ambient)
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
                Text(title).font(.system(size: 13.5)).fixedSize()
                Spacer(minLength: 8)
                Text(value).font(.system(size: 12.5)).foregroundStyle(Theme.secondary)
                    .lineLimit(2).multilineTextAlignment(.trailing) // a long device name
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

/// Ambient Sound settings, opened from the Ambient level row. Dimmed if the mode changes
/// away from Ambient while it is open, rather than changing height.
struct AmbientScreen: View {
    @ObservedObject var phones: Headphones

    var body: some View {
        let ambient = phones.noiseMode == .ambient
        VStack(spacing: 0) {
            ScreenHeader(title: "Ambient Sound") { phones.page = .main }
            let hasLevel = phones.features.noise?.hasLevel == true
            let range = Double(phones.ambientLevels.lowerBound)...Double(phones.ambientLevels.upperBound)
            RowGroup {
                if hasLevel {
                    HStack(spacing: 10) {
                        Glyph(kind: .ambient, color: Theme.text).frame(width: 18, height: 18)
                        Text("Level").font(.system(size: 13.5))
                        LevelSlider(title: "Level", level: Binding(
                            get: { min(max(phones.ambientLevel, range.lowerBound), range.upperBound) },
                            set: { level in
                                guard level != phones.ambientLevel else { return }
                                phones.ambientLevel = level
                                phones.applyNoiseSoon()
                            }), range: range)
                        Text("\(Int(phones.ambientLevel))").font(.system(size: 12.5).monospacedDigit())
                            .foregroundStyle(Theme.secondary).frame(width: 20, alignment: .trailing)
                    }
                    .padding(.horizontal, 12).frame(height: 44)
                    if phones.hasFocusVoice { RowDivider() }
                }
                if phones.hasFocusVoice {
                HStack(spacing: 10) {
                    Image(systemName: "person.wave.2").font(.system(size: 13)).frame(width: 18, height: 18)
                    Text("Focus on Voice").font(.system(size: 13.5))
                    Spacer(minLength: 8)
                    Toggle("Focus on Voice", isOn: Binding(get: { phones.focusVoice },
                                                           set: { phones.focusVoice = $0; phones.applyNoise() }))
                        .toggleStyle(SwitchStyle())
                }
                .padding(.horizontal, 12).frame(height: 40)
                }
            }
            .foregroundStyle(Theme.text)
            .disabled(!ambient)
            .opacity(ambient ? 1 : 0.4)
            .padding(.horizontal, 12).padding(.bottom, 12)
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

// MARK: - Settings

/// The headphones' own settings, each only where the device has it.
struct SettingsScreen: View {
    @ObservedObject var phones: Headphones

    var body: some View {
        let f = phones.features
        VStack(spacing: 0) {
            ScreenHeader(title: "Settings") { phones.page = .main }
            VStack(spacing: 14) {
                if f.autoPowerOff != nil || f.pauseWhenTakenOff != nil {
                    VStack(spacing: 0) {
                        SectionLabel(text: "Power")
                        RowGroup {
                            if f.autoPowerOff != nil {
                                SettingRow(icon: "power", title: "Auto power off") {
                                    choice("Auto power off", phones.autoPowerOff, of: autoOffOptions,
                                           label: AutoPowerOffMessages.label, set: phones.setAutoPowerOff)
                                }
                                if f.pauseWhenTakenOff != nil { RowDivider() }
                            }
                            if f.pauseWhenTakenOff != nil {
                                SettingRow(icon: "pause.circle", title: "Pause when taken off") {
                                    toggle("Pause when taken off", phones.pauseWhenTakenOff, phones.setPauseWhenTakenOff)
                                }
                            }
                        }
                    }
                }
                if f.dsee != nil || f.connectionMode != nil {
                    VStack(spacing: 0) {
                        SectionLabel(text: "Sound")
                        RowGroup {
                            if f.dsee != nil {
                                SettingRow(icon: "waveform", title: phones.dseeName) {
                                    toggle(phones.dseeName, phones.dsee, phones.setDSEE)
                                }
                                .help("Restores detail lost in compressed music")
                                if f.connectionMode != nil { RowDivider() }
                            }
                            if f.connectionMode != nil {
                                SettingRow(icon: "antenna.radiowaves.left.and.right", title: "Prioritize") {
                                    choice("Prioritize", phones.connectionMode, of: phones.connectionModes,
                                           label: ConnectionModeMessages.label, set: phones.setConnectionMode)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 12).padding(.bottom, 12)
        }
    }

    /// The device's options, or the usual ones until it lists them; always including the current one.
    private var autoOffOptions: [UInt8] {
        var options = phones.autoPowerOffOptions.isEmpty ? [0x11, 0x00, 0x01, 0x02, 0x03] : phones.autoPowerOffOptions
        if let current = phones.autoPowerOff, !options.contains(current) { options.append(current) }
        return options
    }

    /// The current option with a small arrow, which opens a menu of them all. Like the switches,
    /// it waits for the device's value.
    private func choice(_ title: String, _ value: UInt8?, of options: [UInt8], label: @escaping (UInt8) -> String,
                        set: @escaping (UInt8) -> Void) -> some View {
        Menu {
            Picker(title, selection: Binding(get: { value ?? 0 }, set: set)) {
                ForEach(options, id: \.self) { Text(label($0)).tag($0) }
            }
            .pickerStyle(.inline).labelsHidden()
        } label: {
            HStack(spacing: 6) {
                Text(value.map(label) ?? "–").font(.system(size: 12.5)).foregroundStyle(Theme.secondary)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.faint)
            }
            .frame(height: 28).contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        .disabled(value == nil)
        .accessibilityLabel(title).accessibilityValue(value.map(label) ?? "")
    }

    /// A switch that waits for the device's value before it can be used.
    private func toggle(_ label: String, _ value: Bool?, _ set: @escaping (Bool) -> Void) -> some View {
        Toggle(label, isOn: Binding(get: { value ?? false }, set: set))
            .toggleStyle(SwitchStyle())
            .disabled(value == nil)
    }
}

/// An icon, a title and a control on the right, at the height of the other rows.
struct SettingRow<Control: View>: View {
    let icon: String
    let title: String
    @ViewBuilder var control: Control

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 13)).frame(width: 18, height: 18)
            // Never cut short: the control beside it gives way instead.
            Text(title).font(.system(size: 13.5)).lineLimit(1).fixedSize()
            Spacer(minLength: 0)
            control
        }
        .foregroundStyle(Theme.text)
        .padding(.horizontal, 12).frame(height: 40)
    }
}

// MARK: - Connect to 2 devices

struct DevicesScreen: View {
    @ObservedObject var phones: Headphones

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "Devices") { phones.page = .main }
            DevicesCard(phones: phones).padding(.horizontal, 12).padding(.bottom, 12)
        }
    }
}

/// The headphones' paired devices: up to two connected at once (click one to play from it),
/// then the others, which can be connected.
struct DevicesCard: View {
    @ObservedObject var phones: Headphones

    var body: some View {
        let connected = phones.devices.filter(\.connected).sorted { $0.slot < $1.slot }
        let others = phones.devices.filter { !$0.connected }
        VStack(spacing: 14) {
            VStack(spacing: 0) {
                SectionLabel(text: "Connected · up to 2 at once")
                RowGroup {
                    if connected.isEmpty {
                        Text("None").font(.system(size: 13.5)).foregroundStyle(Theme.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12).frame(height: 40)
                    }
                    ForEach(Array(connected.enumerated()), id: \.element.id) { index, device in
                        if index > 0 { RowDivider() }
                        connectedRow(device)
                    }
                }
            }
            if !others.isEmpty {
                VStack(spacing: 0) {
                    SectionLabel(text: "Paired")
                    RowGroup {
                        ForEach(Array(others.enumerated()), id: \.element.id) { index, device in
                            if index > 0 { RowDivider() }
                            HStack(spacing: 10) {
                                Image(systemName: "speaker.slash.fill").font(.system(size: 12))
                                    .foregroundStyle(Theme.faint).frame(width: 18)
                                Text(device.name).font(.system(size: 13.5)).foregroundStyle(Theme.secondary).lineLimit(2)
                                Spacer(minLength: 8)
                                connectionButton("Connect", device, true)
                            }
                            .padding(.horizontal, 12).frame(height: 40)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private func connectionButton(_ title: String, _ device: PairedDevice, _ connect: Bool) -> some View {
        if phones.features.multipoint?.canConnect == true {
            Button(title) { phones.setConnected(device, connect) }
                .buttonStyle(.plain)
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.accent)
        }
    }

    private func connectedRow(_ device: PairedDevice) -> some View {
        let playing = device.address == phones.playbackAddress
        return HStack(spacing: 0) {
            Button { phones.switchPlayback(to: device) } label: {
                HStack(spacing: 10) {
                    Image(systemName: playing ? "speaker.wave.2.fill" : "speaker.fill").font(.system(size: 12))
                        .foregroundStyle(playing ? Theme.accent : Theme.faint).frame(width: 18)
                    Text(device.name).font(.system(size: 13.5)).lineLimit(2).multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    if playing { Text("Playing").font(.system(size: 12.5)).foregroundStyle(Theme.secondary) }
                }
                .foregroundStyle(Theme.text)
                .padding(.leading, 12).frame(height: 40)
                .contentShape(Rectangle())
            }
            .buttonStyle(RowStyle())
            .disabled(phones.features.multipoint?.canSwitch != true)
            .help(playing ? "Playing audio" : "Play audio from this device")
            .accessibilityAddTraits(playing ? .isSelected : [])
            // Not on the playing one, usually this Mac: the app would lose the headphones too.
            if !playing { connectionButton("Disconnect", device, false) }
        }
        .padding(.trailing, 12)
        .contextMenu {
            if phones.features.multipoint?.canConnect == true {
                Button("Disconnect") { phones.setConnected(device, false) }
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

/// A switch in the app's own colors, like the mode switch. macOS darkens the accent on its own
/// controls, and turns them gray whenever the panel isn't the active window.
struct SwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        let on = configuration.isOn
        Button { configuration.isOn.toggle() } label: {
            Capsule().fill(on ? Theme.accent : Theme.card)
                .frame(width: 32, height: 19)
                .overlay(alignment: on ? .trailing : .leading) {
                    Circle().fill(on ? Theme.onAccent : Theme.secondary).padding(3)
                }
                .animation(.easeOut(duration: 0.15), value: on)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
        }
    }
}

/// A slider over whole numbers in the app's own colors, like SwitchStyle.
struct LevelSlider: View {
    let title: String
    @Binding var level: Double
    let range: ClosedRange<Double>
    private let knob: CGFloat = 16

    var body: some View {
        GeometryReader { g in
            let travel = max(g.size.width - knob, 1)
            let x = travel * CGFloat((level - range.lowerBound) / (range.upperBound - range.lowerBound))
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.card).frame(height: 4)
                Capsule().fill(Theme.accent).frame(width: x + knob / 2, height: 4)
                Circle().fill(Theme.accent).frame(width: knob, height: knob).offset(x: x)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                set(range.lowerBound + Double((drag.location.x - knob / 2) / travel) * (range.upperBound - range.lowerBound))
            })
        }
        .frame(height: 24)
        .focusableByKeyboard()
        .onMoveCommand { direction in
            switch direction {
            case .right, .up: set(level + 1)
            case .left, .down: set(level - 1)
            @unknown default: break
            }
        }
        .accessibilityRepresentation {
            Slider(value: Binding(get: { level }, set: { set($0) }), in: range, step: 1) { Text(title) }
        }
    }

    private func set(_ value: Double) { level = min(max(value.rounded(), range.lowerBound), range.upperBound) }
}

private extension View {
    /// Can be reached with Tab when macOS's Keyboard navigation is on, like macOS's own controls.
    @ViewBuilder func focusableByKeyboard() -> some View {
        if #available(macOS 14, *) { focusable(interactions: .activate) } else { focusable() }
    }
}

struct PillStyle: ButtonStyle {
    var filled: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 12).padding(.vertical, 5)
            .foregroundStyle(filled ? Theme.onAccent : Theme.accent)
            .background(Capsule().fill(filled ? Theme.accent : Color.clear))
            .overlay(Capsule().strokeBorder(Theme.accent, lineWidth: filled ? 0 : 1.5))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
