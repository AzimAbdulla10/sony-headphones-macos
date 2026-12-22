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
    /// The app the user was in, which gets the keyboard back when the panel closes.
    private var previousApp: NSRunningApplication?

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
        // Only what the icon shows, not every change (the log alone changes with each message).
        // @Published fires just before a change lands, so redraw on the next turn.
        changes = Publishers.CombineLatest4(phones.$link, phones.$noiseMode, phones.$battery,
                                            Publishers.CombineLatest(phones.$features, phones.$model))
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.updateIcon() }
        updateIcon()

        NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
        prewarm()
    }

    /// Opens the popover once, offscreen and without animating, so its window and content
    /// are built before the first click; otherwise that first open stalls for about 90 ms.
    private func prewarm() {
        let stage = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 40, height: 40),
                             styleMask: .borderless, backing: .buffered, defer: false)
        guard let anchor = stage.contentView else { return }
        stage.isReleasedWhenClosed = false
        stage.orderFrontRegardless()
        popover.animates = false
        popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
        paintBackground()
        popover.contentViewController?.view.window?.displayIfNeeded()
        popover.close()
        popover.animates = true
        stage.orderOut(nil)
    }

    @objc private func toggle() { popover.isShown ? closeAndReturn() : open() }

    func open() {
        guard let button = item.button, !popover.isShown else { return }
        phones.panelOpened()
        if !NSApp.isActive { previousApp = NSWorkspace.shared.frontmostApplication }
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey() // so Tab and the arrow keys work in it
        paintBackground()
        button.highlight(true)
        // Close on a click in another app or on Escape.
        monitors = [
            NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                MainActor.assumeIsolated { self?.close() }
            },
            NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard event.keyCode == 53 else { return event } // Escape
                MainActor.assumeIsolated { self?.closeAndReturn() }
                return nil
            },
        ].compactMap { $0 }
    }

    func close() {
        if popover.isShown { popover.performClose(nil) }
    }

    /// Closes the panel and gives the keyboard back to the app the user was in.
    private func closeAndReturn() {
        close()
        if NSApp.isActive { previousApp?.activate(options: []) }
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
        EQDragState.shared.reset() // its screen stays loaded, so it doesn't see the panel close
        phones.page = .main // the next click shows the battery and mode, whichever screen was open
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
        // Connected: a badge for the noise mode (solid dot: Noise Canceling, dashed ring:
        // Ambient, none: Off). Disconnected: crossed out and dimmed. Connecting: dimmed only.
        let crossed = !phones.connected && phones.link != .connecting
        // No badge on devices without noise control.
        let modeBadge: String? = switch phones.noiseMode {
        case .cancel: "circle.fill"
        case .ambient: "circle.dashed"
        case .off: nil
        }
        let badge = phones.features.noise == nil ? nil : modeBadge
        let level = phones.connected ? phones.battery : nil
        let mode = phones.features.noise == nil ? "" : ", \(phones.noiseMode.sonyName)"
        let description = phones.connected
            ? phones.deviceName + mode + (level.map { ", \($0)% battery" } ?? "")
            : "\(phones.deviceName), not connected"
        let symbol = Self.icon(badge: phones.connected ? badge : nil, crossed: crossed, description: description,
                               earbuds: (phones.model?.form ?? .headphones) != .headphones)
        button.image = !phones.connected ? Self.dimmed(symbol) : level.map { Self.withBattery(symbol, level: $0) } ?? symbol
        button.imagePosition = .imageOnly
        button.title = ""
        button.toolTip = level.map { "\($0)% battery" }
    }

    /// The icon over a thin battery bar: a faint track filled to the level, orange at 20% and below.
    /// Above 20% it stays a template so it follows the menu bar's colours; the orange needs a
    /// coloured image, which draws the icon in the menu bar's label colour instead.
    static func withBattery(_ icon: NSImage, level: Int) -> NSImage {
        let low = level <= 20
        let gap = 2.0, thickness = 2.0
        let size = NSSize(width: icon.size.width, height: icon.size.height + gap + thickness)
        let image = NSImage(size: size, flipped: false) { rect in
            let ink = low ? NSColor.labelColor : NSColor.black
            let iconRect = NSRect(x: 0, y: gap + thickness, width: icon.size.width, height: icon.size.height)
            if low {
                // Tint the template icon with the label colour, in its own layer.
                let tinted = NSImage(size: icon.size, flipped: false) { r in
                    icon.draw(in: r)
                    ink.set(); r.fill(using: .sourceAtop)
                    return true
                }
                tinted.draw(in: iconRect)
            } else {
                icon.draw(in: iconRect)
            }
            let track = NSRect(x: 1, y: 0, width: rect.width - 2, height: thickness)
            ink.withAlphaComponent(0.3).setFill()
            NSBezierPath(roundedRect: track, xRadius: 1, yRadius: 1).fill()
            var fill = track
            // In steps with their types spelled out: Swift 6.1 finds the one-line form ambiguous.
            let share = CGFloat(min(max(level, 0), 100)) / CGFloat(100)
            fill.size.width = max(CGFloat(thickness), track.width * share)
            (low ? NSColor.systemOrange : ink).setFill()
            NSBezierPath(roundedRect: fill, xRadius: 1, yRadius: 1).fill()
            return true
        }
        image.isTemplate = !low
        image.accessibilityDescription = icon.accessibilityDescription
        return image
    }

    /// Over-ear headphones (or earbuds), with a small mode badge cut into the bottom-right
    /// corner, or a slash drawn across in the style of macOS's own crossed-out symbols.
    static func icon(badge: String?, crossed: Bool, description: String, earbuds: Bool = false) -> NSImage {
        let base = (earbuds ? NSImage(systemSymbolName: "earbuds", accessibilityDescription: description) : nil)
            ?? NSImage(systemSymbolName: "airpods.max", accessibilityDescription: description)
            ?? NSImage(systemSymbolName: "headphones", accessibilityDescription: description)
            ?? NSImage(size: NSSize(width: 16, height: 16))
        let mark = badge.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }?
            .withSymbolConfiguration(.init(pointSize: badge == "circle.fill" ? 6.5 : 7, weight: .bold))
        // Room for the badge with or without one: the same width in every mode keeps the icons beside
        // it, and the open panel, from shifting.
        let size = NSSize(width: base.size.width + 3, height: base.size.height)
        let image = NSImage(size: size, flipped: false) { _ in
            let rect = NSRect(origin: .zero, size: base.size)
            base.draw(in: rect)
            guard let context = NSGraphicsContext.current else { return true }
            NSColor.black.set()
            if crossed {
                let line = NSBezierPath()
                line.move(to: NSPoint(x: rect.minX + 1.5, y: rect.maxY - 1.5))
                line.line(to: NSPoint(x: rect.maxX - 1.5, y: rect.minY + 1.5))
                line.lineCapStyle = .round
                context.compositingOperation = .destinationOut
                line.lineWidth = 4
                line.stroke()
                context.compositingOperation = .sourceOver
                line.lineWidth = 1.5
                line.stroke()
            }
            if let mark {
                let spot = NSRect(x: size.width - mark.size.width, y: 0, width: mark.size.width, height: mark.size.height)
                context.compositingOperation = .destinationOut
                NSBezierPath(ovalIn: spot.insetBy(dx: -1.6, dy: -1.6)).fill()
                context.compositingOperation = .sourceOver
                mark.draw(in: spot)
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = description
        return image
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
