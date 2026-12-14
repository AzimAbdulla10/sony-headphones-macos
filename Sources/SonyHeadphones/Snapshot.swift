import SwiftUI

/// Dev aid: `swift run SonyHeadphones --snapshot out.png [eq|ambient] [link=failed…]` renders the panel (or a detail screen) with
/// sample data to a PNG and exits, so the UI can be checked without headphones.
@MainActor
enum Snapshot {
    static func runIfRequested() {
        let args = CommandLine.arguments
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
        phones.devices = [
            PairedDevice(address: "AA:AA:AA:AA:AA:01", name: "Azim's S23 Ultra", slot: 2),
            PairedDevice(address: "AA:AA:AA:AA:AA:02", name: "Azim’s MacBook Air", slot: 1),
            PairedDevice(address: "AA:AA:AA:AA:AA:03", name: "AZIMS-PC", slot: 0),
        ]
        phones.playbackAddress = "AA:AA:AA:AA:AA:02"

        let view = PanelView(phones: phones)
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
