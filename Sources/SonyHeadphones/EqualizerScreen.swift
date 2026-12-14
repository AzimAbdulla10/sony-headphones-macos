import SwiftUI

/// Full equalizer screen: a graph of the current curve plus the preset list.
struct EqualizerScreen: View {
    @ObservedObject var phones: Headphones

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button { phones.page = .main } label: {
                    Image(systemName: "chevron.left").font(.system(size: 15, weight: .semibold))
                        .frame(width: 28, height: 28).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Text("Equalizer").font(.system(size: 18, weight: .bold))
                Spacer()
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 12).padding(.vertical, 12)
            .background(Theme.hero)

            VStack(spacing: 10) {
                SonyCard(title: phones.eq.name) {
                    EQGraph(bands: phones.eqBands).frame(height: 170)
                }
                SonyCard(title: "Presets") {
                    VStack(spacing: 0) {
                        ForEach(EQPreset.allCases) { preset in
                            Button {
                                phones.eq = preset
                                phones.applyEQ()
                            } label: {
                                HStack {
                                    Text(preset.name).font(.system(size: 14)).foregroundStyle(Theme.text)
                                    Spacer()
                                    RadioDot(selected: phones.eq == preset)
                                }
                                .padding(.vertical, 7)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(12)
        }
    }
}

struct RadioDot: View {
    let selected: Bool

    var body: some View {
        ZStack {
            Circle().strokeBorder(selected ? Theme.accent : Theme.ring, lineWidth: 2)
            if selected { Circle().fill(Theme.accent).padding(5) }
        }
        .frame(width: 20, height: 20)
    }
}

/// Smooth curve through the five bands (-10...+10 dB) with Clear Bass as a bar on the left.
struct EQGraph: View {
    /// From the headphones: [400, 1k, 2.5k, 6.3k, 16k, Clear Bass] (order assumed).
    let bands: [Int]
    static let labels = ["400", "1k", "2.5k", "6.3k", "16k"]

    var body: some View {
        let curve = Array((bands + Array(repeating: 0, count: 6)).prefix(5))
        let clearBass = bands.count > 5 ? bands[5] : 0

        VStack(spacing: 6) {
            HStack(spacing: 12) {
                // Clear Bass bar
                VStack(spacing: 6) {
                    GeometryReader { g in
                        let mid = g.size.height / 2
                        let h = mid * CGFloat(abs(clearBass)) / 10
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

                // Band curve
                Canvas { ctx, size in
                    let w = size.width, h = size.height
                    func y(_ v: Int) -> CGFloat { h / 2 - CGFloat(v) / 10 * (h / 2 - 6) }
                    for v in [10, 0, -10] {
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
                    area.addLine(to: CGPoint(x: pts.last!.x, y: h)); area.addLine(to: CGPoint(x: pts[0].x, y: h))
                    area.closeSubpath()
                    ctx.fill(area, with: .linearGradient(Gradient(colors: [Theme.accent.opacity(0.35), Theme.accent.opacity(0)]),
                                                         startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 0, y: h)))
                    ctx.stroke(line, with: .color(Theme.accent), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    for p in pts { ctx.fill(Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)), with: .color(Theme.accent)) }
                }
            }
            HStack(spacing: 12) {
                Text("Clear\nBass").font(.system(size: 9)).multilineTextAlignment(.center).frame(width: 34)
                HStack {
                    ForEach(Self.labels.indices, id: \.self) { i in
                        Text(Self.labels[i]).font(.system(size: 10))
                        if i < Self.labels.count - 1 { Spacer() }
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
