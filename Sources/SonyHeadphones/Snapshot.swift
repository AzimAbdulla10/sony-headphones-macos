import SwiftUI

/// Dev aids, so the UI can be checked without headphones:
/// `swift run SonyHeadphones --snapshot out.png [eq|ambient|devices|popup] [nc] [link=failed…]` renders the panel
/// (or a detail screen, or the connect popup) with sample data to a PNG and exits.
@MainActor
enum Snapshot {
    static func runIfRequested() {
        let args = CommandLine.arguments
        // `--demo-popup` shows the connect popup with sample data for 8 s, without Bluetooth.
        if args.contains("--demo-popup") {
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)
            ConnectPopup.shared.show(battery: 72, charging: false)
            let end = Date().addingTimeInterval(8)
            while Date() < end {
                if let event = app.nextEvent(matching: .any, until: Date().addingTimeInterval(0.05),
                                             inMode: .default, dequeue: true) { app.sendEvent(event) }
            }
            exit(0)
        }
        guard let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count else { return }

        let phones = Headphones(autoConnect: false)
        phones.link = .connected
        // `link=failed` etc. renders a not-connected state
        let states: [String: Headphones.Link] = ["connecting": .connecting, "notConnected": .notConnected,
                                                 "notPaired": .notPaired, "bluetoothOff": .bluetoothOff, "failed": .failed]
        if let arg = args.first(where: { $0.hasPrefix("link=") }), let state = states[String(arg.dropFirst(5))] {
            phones.link = state
        }
        phones.battery = 72
        phones.noiseMode = .ambient
        phones.ambientLevel = 14
        phones.eq = .custom1
        phones.eqBands = [3, 1, -2, 2, 5, 4]
        if args.contains("eq") { phones.page = .equalizer }
        if args.contains("ambient") { phones.page = .ambient }
        if args.contains("devices") { phones.page = .devices }
        if args.contains("nc") { phones.noiseMode = .cancel }
        phones.devices = [
            PairedDevice(address: "AA:AA:AA:AA:AA:01", name: "Azim's S23 Ultra", slot: 2),
            PairedDevice(address: "AA:AA:AA:AA:AA:02", name: "Azim’s MacBook Air", slot: 1),
            PairedDevice(address: "AA:AA:AA:AA:AA:03", name: "AZIMS-PC", slot: 0),
        ]
        phones.playbackAddress = "AA:AA:AA:AA:AA:02"

        let view: AnyView
        if args.contains("popup") {
            let model = PopupModel()
            model.visible = true
            model.battery = 72
            view = AnyView(ConnectCard(model: model).background(Color(.sRGB, white: 0.85)))
        } else {
            view = AnyView(PanelView(phones: phones))
        }
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let cg = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else {
            print("snapshot failed"); exit(1)
        }
        try? png.write(to: URL(fileURLWithPath: args[i + 1]))
        print("wrote \(args[i + 1])")
        exit(0)
    }
}
