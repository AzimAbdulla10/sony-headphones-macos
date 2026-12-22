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
            // With `low`, the low battery warning instead.
            let low = args.contains("low")
            ConnectPopup.shared.show(name: "WH-CH720N", picture: ModelCatalog.model(named: "WH-CH720N")?.picture(color: nil),
                                     battery: low ? 20 : 72, charging: false, status: low ? "Battery low" : "Connected", seconds: 8)
            let end = Date().addingTimeInterval(8)
            while Date() < end {
                if let event = app.nextEvent(matching: .any, until: Date().addingTimeInterval(0.05),
                                             inMode: .default, dequeue: true) { app.sendEvent(event) }
            }
            exit(0)
        }
        // `--icon out.png` renders the app icon (1024 px) from the built-in drawing.
        if let i = args.firstIndex(of: "--icon"), i + 1 < args.count {
            let icon = ZStack {
                // macOS icon grid: an 824 pt rounded square centred on a 1024 pt canvas.
                RoundedRectangle(cornerRadius: 185, style: .continuous)
                    // The panel's accent, so the dark headphones stand out as they do in the panel.
                    .fill(LinearGradient(colors: [Color(.sRGB, red: 0.80, green: 0.84, blue: 1.0),
                                                  Color(.sRGB, red: 0.52, green: 0.58, blue: 0.93)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: 824, height: 824)
                    .shadow(color: .black.opacity(0.35), radius: 14, y: 8)
                EllipticalGradient(colors: [Color.white.opacity(0.35), Color.white.opacity(0)])
                    .frame(width: 700, height: 560).offset(y: -30)
                EllipticalGradient(colors: [Color.black.opacity(0.35), Color.black.opacity(0)])
                    .frame(width: 420, height: 70).offset(y: 250)
                HeadphonesArt().frame(width: 560, height: 600).offset(y: 10)
            }
            .frame(width: 1024, height: 1024)
            let renderer = ImageRenderer(content: icon)
            renderer.scale = 1
            if let cg = renderer.cgImage, let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) {
                try? png.write(to: URL(fileURLWithPath: args[i + 1]))
                print("wrote \(args[i + 1])")
            }
            exit(0)
        }
        guard let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count else { return }

        let phones = Headphones(autoConnect: false)
        // A WH-CH720N's features, or `model=<name>` (e.g. model=WF-C700N) for another device's.
        let name = args.first { $0.hasPrefix("model=") }.map { String($0.dropFirst(6)) } ?? "WH-CH720N"
        phones.deviceName = name
        phones.model = ModelCatalog.model(named: name)
        // `color=0x05` picks that colour's picture (Sony's colour codes: 0x01 black, 0x03 silver, …).
        if let arg = args.first(where: { $0.hasPrefix("color=0x") }), let code = UInt8(arg.dropFirst(8), radix: 16) {
            phones.color = code
        }
        let buds = phones.model?.form == .earbuds
        phones.features = .fallback(dialect: .v2, earbuds: buds, table2: true)
        // Feature variations: noise=none|ambient|nc, noeq, nomulti.
        if args.contains("noise=none") { phones.features.noise = nil }
        if args.contains("noise=ambient") {
            phones.features.noise = .init(inquiredType: 0x22, hasCancelling: false, hasAmbient: true, hasLevel: true)
        }
        if args.contains("noise=nc") {
            phones.features.noise = .init(inquiredType: 0x01, hasCancelling: true, hasAmbient: false, hasLevel: false)
            phones.noiseMode = .cancel
        }
        if args.contains("noeq") { phones.features.equalizer = nil }
        if args.contains("nomulti") { phones.features.multipoint = nil }
        if buds {
            phones.earbuds = .init(left: BatteryReading(level: 80, charging: false),
                                   right: BatteryReading(level: 75, charging: false),
                                   cradle: BatteryReading(level: 60, charging: true))
        }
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
        phones.eqPreset = 0xA1
        // A WH-CH720N's layout: five bands, then Clear Bass.
        phones.previewEqualizer(dialect: .v2, steps: [13, 11, 8, 12, 15, 14],
                                bandInfo: .init(entries: ["400", "1k", "2.5k", "6.3k", "16k", nil]), stepCount: 21)
        if args.contains("eq") { phones.page = .equalizer }
        if args.contains("ambient") { phones.page = .ambient }
        if args.contains("update") { Updates.shared.available = "9.9" }
        if args.contains("devices") { phones.page = .devices }
        if args.contains("log") {
            phones.showLog = true
            phones.log = ["Found WH-CH720N, connected=true", "Opening RFCOMM channel 9", "→ 00 00", "← 01 00 03 02 01 00 10 00 00",
                          "→ 68 17 01 01 01 00 0C", "← 69 17 01 01 01 00 0C", "←2 39 00 02 [17 hidden] 01 06 [23 hidden] 02 05 [5 hidden] 01"]
        }
        // The settings a WH-CH720N has.
        phones.features.autoPowerOff = 0x04
        phones.features.dsee = 0x01
        phones.features.connectionMode = 0x00
        if args.contains("settings") {
            phones.page = .settings
            phones.features.pauseWhenTakenOff = 0x01
            // Every option there is, so the menu is as wide as it gets on any model.
            phones.autoPowerOffOptions = AutoPowerOffMessages.order
            phones.autoPowerOff = args.contains("longest") ? AutoPowerOffMessages.whenTakenOff : 0x02
            phones.pauseWhenTakenOff = true
            phones.dsee = false
            phones.connectionMode = 0x00
        }
        if args.contains("nc") || phones.features.noise?.hasAmbient == false { phones.noiseMode = .cancel }
        phones.devices = [
            PairedDevice(address: "AA:AA:AA:AA:AA:01", name: "iPhone", slot: 2),
            PairedDevice(address: "AA:AA:AA:AA:AA:02", name: "MacBook Air", slot: 1),
            PairedDevice(address: "AA:AA:AA:AA:AA:03", name: "Windows PC", slot: 0),
        ]
        phones.playbackAddress = "AA:AA:AA:AA:AA:02"
        // `long`: the widest texts there are, to see that everything still fits.
        if args.contains("long") {
            phones.devices = [
                PairedDevice(address: "AA:AA:AA:AA:AA:01", name: "Alexandra's iPhone 17 Pro Max", slot: 2),
                PairedDevice(address: "AA:AA:AA:AA:AA:02", name: "Christopher's MacBook Pro 16-inch", slot: 1),
                PairedDevice(address: "AA:AA:AA:AA:AA:03", name: "Living Room BRAVIA XR 65-inch", slot: 0),
            ]
            phones.battery = 100
            phones.charging = true
            if buds {
                let full = BatteryReading(level: 100, charging: true)
                phones.earbuds = .init(left: full, right: full, cradle: full)
            }
            phones.eqPreset = 0x06
            phones.eqPresets = EQMessages.names.keys.sorted().map { EQPresetInfo(id: $0, name: EQMessages.name($0)) }
        }
        // `tenbands`: the equalizer of a WH-1000XM6, ten bands without Clear Bass.
        if args.contains("tenbands") {
            phones.previewEqualizer(dialect: .v2, steps: [6, 8, 10, 9, 7, 5, 4, 6, 9, 12],
                                    bandInfo: .init(entries: EQMessages.defaultLabels(count: 10)), stepCount: 13)
        }

        let view: AnyView
        if args.contains("popup") {
            let model = PopupModel()
            model.visible = true
            model.battery = args.contains("low") ? 20 : phones.battery
            model.charging = phones.charging
            if args.contains("low") { model.status = "Battery low" }
            if let arg = args.first(where: { $0.hasPrefix("status=") }) { model.status = String(arg.dropFirst(7)) }
            model.form = phones.model?.form ?? .headphones
            model.name = phones.deviceName
            model.picture = phones.pictureID
            view = AnyView(ConnectCard(model: model).background(Color(.sRGB, white: 0.85)))
        } else {
            view = AnyView(PanelView(phones: phones))
        }
        // `window` draws through a real (off-screen) window, which shows native controls such as
        // switches and menus; the plain renderer leaves placeholders for them.
        if args.contains("window") {
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)
            let host = NSHostingView(rootView: view.frame(width: PanelView.width).fixedSize(horizontal: false, vertical: true))
            let size = host.fittingSize
            let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: size.width, height: size.height),
                                  styleMask: .borderless, backing: .buffered, defer: false)
            window.contentView = host
            window.appearance = NSAppearance(named: .darkAqua)
            window.orderFrontRegardless()
            let end = Date().addingTimeInterval(0.6)
            while Date() < end {
                if let e = app.nextEvent(matching: .any, until: Date().addingTimeInterval(0.02), inMode: .default, dequeue: true) { app.sendEvent(e) }
            }
            guard let cg = CGWindowListCreateImage(.null, .optionIncludingWindow, CGWindowID(window.windowNumber), [.bestResolution]),
                  let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else {
                print("snapshot failed"); exit(1)
            }
            try? png.write(to: URL(fileURLWithPath: args[i + 1]))
            print("wrote \(args[i + 1])")
            exit(0)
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
