import AppKit
import SwiftUI

/// A card that slides up at the bottom of the screen when the headphones connect or run low,
/// with their battery. Goes away by itself, stays while the pointer is on it, and
/// closes when clicked.
@MainActor
final class ConnectPopup {
    static let shared = ConnectPopup()

    private let model = PopupModel()
    private var panel: NSPanel?
    private var dismissWork: DispatchWorkItem?

    func show(name: String, picture: String?, form: ModelCatalog.FormFactor = .headphones, battery: Int?, charging: Bool,
              status: String = "Connected", seconds: Double = 4.5) {
        model.name = name
        model.status = status
        model.picture = picture
        model.form = form
        model.battery = battery
        model.charging = charging
        // Already up: only the text changes.
        if model.visible { scheduleDismiss(after: seconds); return }

        let panel = self.panel ?? makePanel()
        self.panel = panel
        let host = PopupHostingView(rootView: ConnectCard(model: model, onTap: { [weak self] in self?.hide() }))
        host.onHover = { [weak self] inside in self?.hover(inside) }
        panel.contentView = host
        place(panel)
        panel.orderFrontRegardless()

        // In in about 300 ms, out in 150: quick, and quicker to leave than to arrive.
        DispatchQueue.main.async {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) { self.model.visible = true }
        }
        scheduleDismiss(after: seconds)
    }

    private func hide() {
        dismissWork?.cancel()
        withAnimation(.easeIn(duration: 0.15)) { model.visible = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self, !self.model.visible else { return }
            self.panel?.orderOut(nil)
            self.panel?.contentView = nil // nothing left drawing in the background
        }
    }

    private func hover(_ inside: Bool) {
        guard model.visible else { return }
        if inside { dismissWork?.cancel() } else { scheduleDismiss(after: 2.5) }
    }

    private func scheduleDismiss(after seconds: Double) {
        dismissWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.hide() }
        dismissWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: ConnectCard.windowSize),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false // the card draws its own
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        return panel
    }

    /// Bottom center of the screen the pointer is on, above the Dock.
    private func place(_ panel: NSPanel) {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main
        else { return }
        let area = screen.visibleFrame
        let size = ConnectCard.windowSize
        panel.setFrame(NSRect(x: area.midX - size.width / 2, y: area.minY + 12,
                              width: size.width, height: size.height), display: true)
    }
}

@MainActor
final class PopupModel: ObservableObject {
    @Published var visible = false
    @Published var name = "Headphones"
    @Published var status = "Connected"
    @Published var picture: String?
    @Published var form: ModelCatalog.FormFactor = .headphones
    @Published var battery: Int?
    @Published var charging = false
}

/// A slim pill with the headphones, "Connected" and the battery.
struct ConnectCard: View {
    static let shadowRoom: CGFloat = 24
    static let windowSize = NSSize(width: 300 + 2 * shadowRoom, height: 64 + 2 * shadowRoom)

    @ObservedObject var model: PopupModel
    var onTap: () -> Void = {}

    var body: some View {
        HStack(spacing: 12) {
            ProductImage(picture: model.picture, form: model.form)
                .frame(width: 56, height: 52)
                .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                Text(model.status).font(.system(size: 12)).foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 0)
            if let b = model.battery {
                // Orange when low, like the bar in the menu bar.
                let color = b <= 20 && !model.charging ? Color.orange : Theme.text
                HStack(spacing: 6) {
                    BatteryGlyph(level: b, color: color).frame(width: 22, height: 11)
                    Text("\(b)%").font(.system(size: 13, weight: .medium))
                    if model.charging { Image(systemName: "bolt.fill").font(.caption) }
                }
                .foregroundStyle(color)
            }
        }
        .foregroundStyle(Theme.text)
        .padding(.leading, 16).padding(.trailing, 18)
        .frame(width: 300, height: 64)
        .background(
            Capsule().fill(Theme.raised)
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.06), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.3), radius: 17, y: 7)
        )
        .contentShape(Capsule())
        .onTapGesture(perform: onTap)
        .offset(y: model.visible ? 0 : 40)
        .opacity(model.visible ? 1 : 0)
        .padding(Self.shadowRoom)
        .environment(\.colorScheme, .dark)
    }
}

/// Takes the first click without activating the app, and reports the pointer
/// entering and leaving even though the window never becomes key.
final class PopupHostingView: NSHostingView<ConnectCard> {
    var onHover: ((Bool) -> Void)?

    required init(rootView: ConnectCard) {
        super.init(rootView: rootView)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseEntered(with event: NSEvent) { super.mouseEntered(with: event); onHover?(true) }
    override func mouseExited(with event: NSEvent) { super.mouseExited(with: event); onHover?(false) }
}

/// Settings from the ⋮ menu. Kept in one observed object so the menu's checkmarks update.
@MainActor
final class Prefs: ObservableObject {
    static let shared = Prefs()

    @Published var connectPopup = UserDefaults.standard.object(forKey: "connectPopupEnabled") as? Bool ?? true {
        didSet { UserDefaults.standard.set(connectPopup, forKey: "connectPopupEnabled") }
    }

    @Published var lowBatteryAlert = UserDefaults.standard.object(forKey: "lowBatteryAlert") as? Bool ?? true {
        didSet { UserDefaults.standard.set(lowBatteryAlert, forKey: "lowBatteryAlert") }
    }

    @Published var checkForUpdates = UserDefaults.standard.object(forKey: "checkForUpdates") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(checkForUpdates, forKey: "checkForUpdates")
            if !checkForUpdates { Updates.shared.available = nil }
        }
    }

    /// Off until chosen: the keys are taken from every app.
    @Published var shortcuts = UserDefaults.standard.bool(forKey: "shortcuts") {
        didSet {
            UserDefaults.standard.set(shortcuts, forKey: "shortcuts")
            HotKeys.shared.enabled = shortcuts
        }
    }

    /// Whether the panel has offered to open the app at login, so it only asks once.
    @Published var loginOffered = UserDefaults.standard.bool(forKey: "loginOffered") {
        didSet { UserDefaults.standard.set(loginOffered, forKey: "loginOffered") }
    }

    @Published var openAtLogin = LoginItem.available && LoginItem.enabled {
        didSet {
            guard openAtLogin != LoginItem.enabled else { return }
            LoginItem.enabled = openAtLogin
            openAtLogin = LoginItem.enabled // shows the real state if macOS refused
        }
    }
}
