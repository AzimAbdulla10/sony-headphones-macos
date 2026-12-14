import AppKit
import Combine
import SwiftUI

/// The menu bar icon and the panel that drops down from it. An AppKit popover rather than
/// SwiftUI's MenuBarExtra: it points at the icon with an arrow, and it grows and shrinks with
/// the content, in step with the content's own animation, while its top edge stays put.
@MainActor
final class StatusPanel: NSObject, NSPopoverDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private let phones: Headphones
    private var host: NSHostingController<PanelView>!
    private var changes: AnyCancellable?
    private var monitors: [Any] = []

    init(phones: Headphones) {
        self.phones = phones
        super.init()
        host = NSHostingController(rootView: PanelView(phones: phones) { [weak self] height in
            self?.resize(to: height)
        })
        host.sizingOptions = [] // sized by resize(to:) instead, so the change can be animated
        popover.contentViewController = host
        popover.appearance = NSAppearance(named: .darkAqua)
        // Closed by hand below: with .transient, a click on the icon to close it would reopen it.
        popover.behavior = .applicationDefined
        popover.animates = true
        popover.delegate = self

        item.button?.target = self
        item.button?.action = #selector(toggle)
        // objectWillChange fires just before a change lands, so redraw on the next turn.
        changes = phones.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.updateIcon() }
        updateIcon()

        NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    @objc private func toggle() { popover.isShown ? close() : open() }

    func open() {
        guard let button = item.button, !popover.isShown else { return }
        phones.panelOpened()
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        paintBackground()
        button.highlight(true)
        // Close on a click in another app or on Escape.
        monitors = [
            NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                MainActor.assumeIsolated { self?.close() }
            },
            NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard event.keyCode == 53 else { return event } // Escape
                MainActor.assumeIsolated { self?.close() }
                return nil
            },
        ].compactMap { $0 }
    }

    func close() {
        if popover.isShown { popover.performClose(nil) }
    }

    private func resize(to height: CGFloat) {
        let size = NSSize(width: PanelView.width, height: height.rounded(.up))
        guard height > 0, popover.contentSize != size else { return }
        guard popover.isShown else { popover.contentSize = size; return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = PanelView.resizeDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            context.allowsImplicitAnimation = true
            popover.contentSize = size
        }
    }

    func popoverDidClose(_ notification: Notification) {
        item.button?.highlight(false)
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
    }

    /// macOS draws the popover as glass, lighter than the panel, so the arrow and edges would
    /// show in a different shade. Paint it in the panel's own colour instead; the popover
    /// still clips it to its shape, arrow included.
    private func paintBackground() {
        guard let content = popover.contentViewController?.view,
              let frame = content.window?.contentView?.superview,
              !frame.subviews.contains(where: { $0 is SolidBackground }) else { return }
        let fill = SolidBackground(frame: frame.bounds)
        fill.autoresizingMask = [.width, .height]
        frame.addSubview(fill, positioned: .below, relativeTo: nil)
        for view in frame.subviews where view !== fill && view !== content { view.isHidden = true }
    }

    private func updateIcon() {
        guard let button = item.button else { return }
        // Disconnected: crossed out and dimmed. Connecting: dimmed only.
        let crossed = !phones.connected && phones.link != .connecting
        let description = phones.connected ? "Sony headphones" : "Sony headphones, not connected"
        let symbol = (crossed ? NSImage(systemSymbolName: "headphones.slash", accessibilityDescription: description) : nil)
            ?? NSImage(systemSymbolName: "headphones", accessibilityDescription: description)
        button.image = phones.connected ? symbol : symbol.map(Self.dimmed)
        button.imagePosition = .imageLeading
        let text = phones.connected ? phones.battery.map { "\($0)%" } ?? "" : ""
        // AppKit sits the digits 1 pt above the icon's centre line; lower them onto it.
        button.attributedTitle = NSAttributedString(string: text, attributes: [
            .font: NSFont.menuBarFont(ofSize: 0),
            .baselineOffset: -1,
        ])
    }

    /// The icon at partial opacity, still a template so it follows the menu bar's colours.
    private static func dimmed(_ image: NSImage) -> NSImage {
        let faded = NSImage(size: image.size, flipped: false) { rect in
            image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 0.45)
            return true
        }
        faded.isTemplate = true
        faded.accessibilityDescription = image.accessibilityDescription
        return faded
    }
}

private final class SolidBackground: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor(Theme.background).setFill()
        bounds.fill()
    }
}
