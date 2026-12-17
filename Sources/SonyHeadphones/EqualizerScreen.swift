import SwiftUI

/// Equalizer screen: the current curve, then the presets as a grid where the chosen one
/// fills with the accent, like the mode switch.
struct EqualizerScreen: View {
    @ObservedObject var phones: Headphones
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 3)

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "Equalizer") { phones.page = .main }
            VStack(spacing: 14) {
                if !phones.eqBands.isEmpty {
                    RowGroup {
                        EQGraph(bands: phones.eqBands, labels: phones.eqBandLabels, clearBass: phones.eqClearBass)
                            .frame(height: 120).padding(12)
                    }
                }
                VStack(spacing: 0) {
                    SectionLabel(text: "Presets")
                    RowGroup {
                        LazyVGrid(columns: columns, spacing: 4) {
                            // The presets this device has, as it lists them.
                            ForEach(phones.eqPresets) { preset in
                                PresetChip(name: preset.name, selected: phones.eqPreset == preset.id) {
                                    phones.setEQPreset(preset.id)
                                }
                            }
                        }
                        .padding(6)
                    }
                }
            }
            .padding(.horizontal, 12).padding(.bottom, 12)
        }
    }
}

struct PresetChip: View {
    let name: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(name)
                .font(.system(size: 12.5, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? Theme.onAccent : Theme.text)
                .lineLimit(1)
                .frame(maxWidth: .infinity).frame(height: 30)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? Theme.accent : Color.clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.15), value: selected)
    }
}

/// Smooth curve through the bands, with Clear Bass as a bar on the left where the device has it.
/// The scale fits the largest level (±10 dB for most devices, ±6 for 10-band ones).
struct EQGraph: View {
    /// Band levels in dB, low to high.
    let bands: [Int]
    /// The bands' frequencies.
    let labels: [String]
    let clearBass: Int?

    var body: some View {
        let curve = bands.count >= 2 ? bands : bands + Array(repeating: 0, count: 2 - bands.count)
        // Most devices go to ±10 dB; the 10-band ones to ±6. Anything larger still fits.
        let largest = CGFloat((bands + [clearBass ?? 0]).map(abs).max() ?? 0)
        let range = max(bands.count >= 9 ? 6 : 10, largest)

        VStack(spacing: 6) {
            HStack(spacing: 12) {
                if let clearBass {
                // Clear Bass bar
                VStack(spacing: 6) {
                    GeometryReader { g in
                        let mid = g.size.height / 2
                        let h = mid * min(CGFloat(abs(clearBass)) / range, 1)
                        ZStack(alignment: .top) {
                            Capsule().fill(Theme.ring.opacity(0.35)).frame(width: 6)
                            Capsule().fill(Theme.accent).frame(width: 6, height: max(h, 3))
                                .offset(y: clearBass >= 0 ? mid - h : mid)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    Text(signed(clearBass)).font(.caption2.monospacedDigit()).foregroundStyle(Theme.text)
                }
                .frame(width: 34)
                }

                // Band curve
                Canvas { ctx, size in
                    let w = size.width, h = size.height
                    func y(_ v: Int) -> CGFloat { h / 2 - min(max(CGFloat(v) / range, -1), 1) * (h / 2 - 6) }
                    for v in [Int(range), 0, -Int(range)] {
                        var grid = Path()
                        grid.move(to: CGPoint(x: 0, y: y(v))); grid.addLine(to: CGPoint(x: w, y: y(v)))
                        ctx.stroke(grid, with: .color(Theme.ring.opacity(v == 0 ? 0.6 : 0.3)),
                                   style: StrokeStyle(lineWidth: 1, dash: v == 0 ? [] : [3, 4]))
                    }
                    let pts = curve.enumerated().map { i, v in
                        CGPoint(x: 8 + (w - 16) * CGFloat(i) / CGFloat(curve.count - 1), y: y(v))
                    }
                    let line = smoothPath(pts)
                    var area = line
                    if let first = pts.first, let last = pts.last {
                        area.addLine(to: CGPoint(x: last.x, y: h)); area.addLine(to: CGPoint(x: first.x, y: h))
                    }
                    area.closeSubpath()
                    ctx.fill(area, with: .linearGradient(Gradient(colors: [Theme.accent.opacity(0.35), Theme.accent.opacity(0)]),
                                                         startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 0, y: h)))
                    ctx.stroke(line, with: .color(Theme.accent), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    for p in pts { ctx.fill(Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)), with: .color(Theme.accent)) }
                }
            }
            HStack(spacing: 12) {
                if clearBass != nil {
                    Text("Clear\nBass").font(.system(size: 9)).multilineTextAlignment(.center).frame(width: 34)
                }
                HStack(spacing: 0) {
                    ForEach(labels.indices, id: \.self) { i in
                        Text(labels[i]).font(.system(size: labels.count > 6 ? 8.5 : 10)).fixedSize()
                        if i < labels.count - 1 { Spacer(minLength: 0) }
                    }
                }
            }
            .foregroundStyle(Theme.secondary)
        }
    }

    private func signed(_ v: Int) -> String { v > 0 ? "+\(v)" : "\(v)" }

    /// Catmull-Rom spline through the points, as cubic Béziers.
    private func smoothPath(_ p: [CGPoint]) -> Path {
        var path = Path()
        guard let first = p.first else { return path }
        path.move(to: first)
        for i in 0..<(p.count - 1) {
            let p0 = p[max(i - 1, 0)], p1 = p[i], p2 = p[i + 1], p3 = p[min(i + 2, p.count - 1)]
            let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
            let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            path.addCurve(to: p2, control1: c1, control2: c2)
        }
        return path
    }
}
