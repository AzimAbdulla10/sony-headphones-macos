import AppKit
import Carbon.HIToolbox
import os

/// Keyboard shortcuts that work in any app, for the noise modes. Registered with the system as
/// hot keys, so they need no permission to watch the keyboard.
@MainActor
final class HotKeys {
    static let shared = HotKeys()

    enum Action: UInt32, CaseIterable {
        case cancel = 1, ambient, off, next

        var key: Int {
            switch self {
            case .cancel: kVK_ANSI_1
            case .ambient: kVK_ANSI_2
            case .off: kVK_ANSI_3
            case .next: kVK_ANSI_N
            }
        }

        /// The same key, for the menu.
        var letter: Character {
            switch self { case .cancel: "1"; case .ambient: "2"; case .off: "3"; case .next: "n" }
        }

        var title: String {
            switch self {
            case .cancel: NoiseMode.cancel.sonyName
            case .ambient: NoiseMode.ambient.sonyName
            case .off: NoiseMode.off.sonyName
            case .next: "Next mode"
            }
        }
    }

    var perform: (Action) -> Void = { _ in }
    private var registered: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "SonyHeadphones", category: "shortcuts")

    var enabled = false {
        didSet {
            guard enabled != oldValue else { return }
            if enabled { register() } else { unregister() }
        }
    }

    private func register() {
        if handler == nil {
            var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                var id = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                  nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
                let raw = id.id
                // Carbon delivers these on the main thread.
                MainActor.assumeIsolated { if let action = Action(rawValue: raw) { HotKeys.shared.perform(action) } }
                return noErr
            }, 1, &pressed, nil, &handler)
        }
        for action in Action.allCases {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: OSType(0x534E_5948), id: action.rawValue) // "SNYH"
            let status = RegisterEventHotKey(UInt32(action.key), UInt32(controlKey | optionKey | cmdKey), id,
                                             GetApplicationEventTarget(), 0, &ref)
            if let ref { registered.append(ref) } else {
                Self.log.error("Shortcut ⌃⌥⌘\(String(action.letter), privacy: .public) not available (\(status))")
            }
        }
    }

    private func unregister() {
        registered.forEach { UnregisterEventHotKey($0) }
        registered = []
    }
}
