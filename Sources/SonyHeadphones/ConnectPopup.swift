import AppKit
import SwiftUI

/// A card that slides up at the bottom of the screen when the headphones connect,
/// with their battery. Goes away by itself, stays while the pointer is on it, and
/// closes when clicked.
@MainActor
final class ConnectPopup {
    static let shared = ConnectPopup()

    private let model = PopupModel()
    private var panel: NSPanel?
    private var dismissWork: DispatchWorkItem?

    func show(battery: Int?, charging: Bool) {
        guard Prefs.shared.connectPopup else { return }
        model.battery = battery
        model.charging = charging
        model.visible = false

        let panel = self.panel ?? makePanel()
        self.panel = panel
        let host = PopupHostingView(rootView: ConnectCard(model: model, onTap: { [weak self] in self?.hide() }))
        host.onHover = { [weak self] inside in self?.hover(inside) }
        panel.contentView = host
        place(panel)
        panel.orderFrontRegardless()

        DispatchQueue.main.async {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { self.model.visible = true }
        }
        scheduleDismiss(after: 4.5)
    }

    private func hide() {
        dismissWork?.cancel()
        withAnimation(.easeIn(duration: 0.25)) { model.visible = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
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
    @Published var battery: Int?
    @Published var charging = false
}

/// A slim pill with the headphones resting on it, their top sticking out above the edge.
struct ConnectCard: View {
    static let shadowRoom: CGFloat = 24 // also leaves room for the headphones above the pill
    static let windowSize = NSSize(width: 300 + 2 * shadowRoom, height: 64 + 2 * shadowRoom)

    @ObservedObject var model: PopupModel
    var onTap: () -> Void = {}

    var body: some View {
        HStack(spacing: 12) {
            ProductImage(cutout: true)
                .frame(width: 55, height: 74)
                .shadow(color: .black.opacity(0.35), radius: 4, y: 3)
                .frame(width: 50, height: 64, alignment: .bottomLeading)
                .offset(y: -5)
            VStack(alignment: .leading, spacing: 2) {
                Text("WH-CH720N").font(.system(size: 14, weight: .semibold))
                Text("Connected").font(.system(size: 12)).foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 0)
            if let b = model.battery {
                HStack(spacing: 6) {
                    BatteryGlyph(level: b, color: Theme.text).frame(width: 22, height: 11)
                    Text("\(b)%").font(.system(size: 13, weight: .medium))
                    if model.charging { Image(systemName: "bolt.fill").font(.caption) }
                }
            }
        }
        .foregroundStyle(Theme.text)
        .padding(.leading, 14).padding(.trailing, 18)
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

    @Published var openAtLogin = LoginItem.available && LoginItem.enabled {
        didSet {
            guard openAtLogin != LoginItem.enabled else { return }
            LoginItem.enabled = openAtLogin
            openAtLogin = LoginItem.enabled // shows the real state if macOS refused
        }
    }
}
