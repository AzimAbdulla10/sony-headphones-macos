import AppKit
import os

/// The Sony headphones the official app supports: names to recognise them by, their type, and
/// where their pictures are. The list itself is in ModelCatalog.swift.
enum ModelCatalog {
    enum FormFactor: String { case headphones, earbuds, neckband }

    struct Model: Equatable {
        /// The name the device reports, e.g. "WH-CH720N" or "LinkBuds S".
        let name: String
        /// Other names it goes by, such as model numbers.
        let aliases: [String]
        let form: FormFactor
        /// Picture id on Sony's image server for each colour code the device reports.
        let pictures: [UInt8: String]

        init(_ name: String, _ aliases: [String], _ form: FormFactor, _ pictures: [UInt8: String]) {
            self.name = name
            self.aliases = aliases
            self.form = form
            self.pictures = pictures
        }

        /// The picture for a colour, falling back to the model's main one (colour 0, which is
        /// the same as its black, or its first colour). `_I` colours (0x11…) are a second shade.
        func picture(color: UInt8?) -> String? {
            if let color {
                if let id = pictures[color] { return id }
                if color > 0x10, let id = pictures[color - 0x10] { return id }
            }
            return pictures[0x00] ?? pictures[0x01] ?? pictures.sorted { $0.key < $1.key }.first?.value
        }
    }

    /// Upper case without spaces, " (h.ear)" suffixes or the "LE_" prefix of Bluetooth LE names.
    static func normalize(_ name: String) -> String {
        var n = name.uppercased()
        if n.hasPrefix("LE_") { n.removeFirst(3) }
        if let paren = n.range(of: "(H.EAR") { n = String(n[..<paren.lowerBound]) }
        return n.filter { !$0.isWhitespace }
    }

    private static let exact: [String: Model] = Dictionary(
        all.flatMap { m in ([m.name] + m.aliases).map { (normalize($0), m) } }, uniquingKeysWith: { first, _ in first })

    /// Every known name, longest first, for finding one inside a longer name.
    private static let names: [(name: String, model: Model)] = all
        .flatMap { m in ([m.name] + m.aliases).map { ($0.uppercased(), m) } }
        .sorted { $0.0.count > $1.0.count }

    /// The model for a reported or Bluetooth name: an exact match, else a known name standing on
    /// its own inside it (a renamed "Jo's WH-1000XM4"). Not part of a longer model number, so an
    /// unknown WF-1000XM7 isn't taken for the WF-1000X. Names made of words, like "LinkBuds", must
    /// come last: "LinkBuds Something" is a different product.
    static func model(named name: String) -> Model? {
        guard !isSpeaker(name) else { return nil }
        let n = normalize(name)
        guard !n.isEmpty else { return nil }
        if let model = exact[n] { return model }
        let upper = name.uppercased()
        return names.first { entry in
            guard let found = upper.range(of: entry.name) else { return false }
            let before = found.lowerBound == upper.startIndex ? nil : upper[upper.index(before: found.lowerBound)]
            let after = found.upperBound == upper.endIndex ? nil : upper[found.upperBound]
            func standsAlone(_ c: Character?) -> Bool { c.map { !$0.isLetter && !$0.isNumber } ?? true }
            guard standsAlone(before), standsAlone(after) else { return false }
            return after == nil || entry.name.contains("-")
        }?.model
    }

    /// Sony's speakers have the same control service, but this app doesn't support them.
    static func isSpeaker(_ name: String) -> Bool {
        let n = normalize(name)
        return ["SRS-", "HT-", "LINKBUDSSPEAKER", "ULTFIELD", "ULTTOWER", "BRAVIATHEATRE"].contains { n.contains($0) }
    }

    /// Bluetooth LE names ("LE_WH-1000XM4", per-bud "LE_WF-C710N") are a second name for a
    /// device whose control connection is under its Classic name.
    static func isLEName(_ name: String) -> Bool { name.uppercased().hasPrefix("LE_") }
}

/// Product pictures, downloaded from Sony's image server the first time a model and colour
/// connects, then kept in ~/Library/Caches. Pictures are trimmed to the product (they come on
/// a square transparent canvas).
@MainActor
final class ProductPictures: ObservableObject {
    static let shared = ProductPictures()
    /// Downloaded this session; publishing it redraws views that were waiting.
    @Published private var images: [String: NSImage] = [:]
    /// Read from the cache folder while a view was drawing, where publishing isn't allowed.
    private var cached: [String: NSImage] = [:]
    private var loading: Set<String> = []
    /// When a download last failed, to try again a while later (offline the first time, say).
    private var failed: [String: Date] = [:]
    private static let retryAfter: TimeInterval = 60
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "SonyHeadphones", category: "pictures")

    private static var folder: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "SonyHeadphones")
            .appendingPathComponent("Pictures", isDirectory: true)
    }

    /// The picture if it's here or in the cache folder; otherwise starts downloading it and
    /// returns nil for now.
    func picture(_ id: String) -> NSImage? {
        if let image = images[id] ?? cached[id] { return image }
        guard Self.valid(id) else { return nil }
        // Already downloaded once: read it now (about 100 KB), so it shows without a flicker.
        if let file = Self.folder?.appendingPathComponent("\(id).png"),
           let data = try? Data(contentsOf: file), let image = Self.trimmed(data) {
            cached[id] = image
            return image
        }
        load(id)
        return nil
    }

    private static func valid(_ id: String) -> Bool {
        id.range(of: #"^[0-9a-f-]{36}$"#, options: .regularExpression) != nil
    }

    private func load(_ id: String) {
        guard !loading.contains(id), Self.valid(id),
              failed[id].map({ Date().timeIntervalSince($0) > Self.retryAfter }) ?? true else { return }
        loading.insert(id)
        let file = Self.folder?.appendingPathComponent("\(id).png")
        Task {
            guard let url = URL(string: "https://hpc-image.data-gateway.seeds.services/\(id).png") else { return }
            do {
                let (data, response) = try await URLSession.shared.data(from: url)
                // A PNG, and not unreasonably large (they're 40–210 KB).
                guard (response as? HTTPURLResponse)?.statusCode == 200, data.count < 4_000_000,
                      data.starts(with: [0x89, 0x50, 0x4E, 0x47]), let image = Self.trimmed(data) else {
                    throw URLError(.cannotDecodeContentData)
                }
                if let file {
                    try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try? data.write(to: file, options: .atomic)
                }
                finish(id, image)
            } catch {
                Self.log.error("Picture \(id, privacy: .public) not loaded: \(error.localizedDescription, privacy: .public)")
                loading.remove(id)
                failed[id] = Date()
            }
        }
    }

    private func finish(_ id: String, _ image: NSImage) {
        loading.remove(id)
        failed[id] = nil
        images[id] = image
    }

    /// The picture cut down to its visible pixels.
    nonisolated static func trimmed(_ data: Data) -> NSImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let w = image.width, h = image.height
        guard let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        var minX = w, minY = h, maxX = -1, maxY = -1
        for y in 0..<h {
            for x in 0..<w where pixels[(y * w + x) * 4 + 3] > 8 {
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        // The context's rows run top to bottom in memory, as cropping expects.
        let crop = CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
        guard let cut = image.cropping(to: crop) else { return nil }
        return NSImage(cgImage: cut, size: NSSize(width: cut.width, height: cut.height))
    }
}
