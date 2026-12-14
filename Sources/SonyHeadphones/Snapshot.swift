import SwiftUI

/// Dev aid: `swift run SonyHeadphones --snapshot out.png [dark]` renders the panel with
/// sample data to a PNG and exits, so the UI can be checked without headphones.
@MainActor
enum Snapshot {
    static func runIfRequested() {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count else { return }
        let dark = args.contains("dark")

        let phones = Headphones()
        phones.connected = true
        phones.status = "Connected"
        phones.battery = 72
        phones.noiseMode = .ambient
        phones.ambientLevel = 14
        phones.eq = .bassBoost
        phones.devices = [
            PairedDevice(address: "AA:AA:AA:AA:AA:01", name: "Azim's S23 Ultra", slot: 2),
            PairedDevice(address: "AA:AA:AA:AA:AA:02", name: "Azim’s MacBook Air", slot: 1),
            PairedDevice(address: "AA:AA:AA:AA:AA:03", name: "AZIMS-PC", slot: 0),
        ]
        phones.playbackAddress = "AA:AA:AA:AA:AA:02"

        let view = PanelView(phones: phones)
            .background(dark ? Color(white: 0.16) : Color(white: 0.95))
            .environment(\.colorScheme, dark ? .dark : .light)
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
