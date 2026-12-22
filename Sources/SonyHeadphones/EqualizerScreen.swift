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
                    VStack(spacing: 6) {
                        RowGroup {
                            EQGraph(bands: phones.eqBands, labels: phones.eqBandLabels, clearBass: phones.eqClearBass,
                                    editable: phones.eqEditable, maxLevel: phones.eqRange) { bands, clearBass in
                                phones.setEQBands(bands, clearBass: clearBass)
                            }
                            .frame(height: 120).padding(12)
                        }
                        if phones.eqEditable {
                            Text("Drag a point to adjust a band")
                                .font(.system(size: 11)).foregroundStyle(Theme.faint)
                        }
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
                .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 4) // the device may name its own
                .frame(maxWidth: .infinity).frame(height: 30)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? Theme.accent : Color.clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .animation(.easeOut(duration: 0.15), value: selected)
    }
}

/// Smooth curve through the bands, with Clear Bass as a bar on the left where the device has it.
/// Where the device allows it, each band's point and the Clear Bass bar can be dragged; the new
/// curve is sent when the drag ends.
struct EQGraph: View {
    /// Band levels in dB, low to high.
    let bands: [Int]
    /// The bands' frequencies.
    let labels: [String]
    let clearBass: Int?
    var editable = false
    /// The device's limit either way, in dB (10 for most, 6 for 10-band devices).
    var maxLevel = 10
    var onCommit: ([Int], Int?) -> Void = { _, _ in }

    /// The drag in progress. An observed object rather than @State, which needs a compiler
    /// plugin the Command Line Tools don't include.
    @ObservedObject private var state = EQDragState.shared
    private var draft: [Int]? { get { state.draft } nonmutating set { state.draft = newValue } }
    private var draftClearBass: Int? { get { state.draftClearBass } nonmutating set { state.draftClearBass = newValue } }
    private var dragging: Int? { get { state.dragging } nonmutating set { state.dragging = newValue } }
    private var draggingClearBass: Bool { get { state.draggingClearBass } nonmutating set { state.draggingClearBass = newValue } }
    private var curveSize: CGSize { get { state.curveSize } nonmutating set { state.curveSize = newValue } }

    var body: some View {
        let shown = draft ?? bands
        let shownClearBass = draftClearBass ?? clearBass
        let curve = shown.count >= 2 ? shown : shown + Array(repeating: 0, count: 2 - shown.count)
        // The device's own range; anything larger still fits.
        let largest = CGFloat((shown + [shownClearBass ?? 0]).map(abs).max() ?? 0)
        let range = max(CGFloat(maxLevel), largest)

        VStack(spacing: 6) {
            HStack(spacing: 12) {
                if let cb = shownClearBass {
                    // Clear Bass bar
                    VStack(spacing: 6) {
                        GeometryReader { g in
                            let mid = g.size.height / 2
                            let h = mid * min(CGFloat(abs(cb)) / range, 1)
                            ZStack(alignment: .top) {
                                Capsule().fill(Theme.ring.opacity(0.35)).frame(width: draggingClearBass ? 8 : 6)
                                Capsule().fill(Theme.accent).frame(width: draggingClearBass ? 8 : 6, height: max(h, 3))
                                    .offset(y: cb >= 0 ? mid - h : mid)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                            .contentShape(Rectangle())
                            .gesture(editable ? DragGesture(minimumDistance: 0)
                                .onChanged { drag in
                                    draggingClearBass = true
                                    draft = draft ?? bands
                                    draftClearBass = level(at: drag.location.y, height: g.size.height, inset: 0, range: range)
                                }
                                .onEnded { _ in commit() } : nil)
                        }
                        Text(signed(cb)).font(.caption2.monospacedDigit()).foregroundStyle(Theme.text)
                    }
                    .frame(width: 34)
                    .accessibilityElement()
                    .accessibilityLabel("Clear Bass")
                    .accessibilityValue("\(cb) dB")
                    .accessibilityAdjustableAction { nudge(band: nil, $0) }
                }

                // Band curve
                GeometryReader { g in
                    let w = g.size.width, h = g.size.height
                    let x = { (i: Int) in Self.x(i, of: curve.count, width: w) }
                    Canvas { ctx, _ in
                        func y(_ v: Int) -> CGFloat { h / 2 - min(max(CGFloat(v) / range, -1), 1) * (h / 2 - 6) }
                        for v in [Int(range), 0, -Int(range)] {
                            var grid = Path()
                            grid.move(to: CGPoint(x: 0, y: y(v))); grid.addLine(to: CGPoint(x: w, y: y(v)))
                            ctx.stroke(grid, with: .color(Theme.ring.opacity(v == 0 ? 0.6 : 0.3)),
                                       style: StrokeStyle(lineWidth: 1, dash: v == 0 ? [] : [3, 4]))
                        }
                        let pts = curve.indices.map { CGPoint(x: x($0), y: y(curve[$0])) }
                        let line = smoothPath(pts)
                        var area = line
                        if let first = pts.first, let last = pts.last {
                            area.addLine(to: CGPoint(x: last.x, y: h)); area.addLine(to: CGPoint(x: first.x, y: h))
                        }
                        area.closeSubpath()
                        ctx.fill(area, with: .linearGradient(Gradient(colors: [Theme.accent.opacity(0.35), Theme.accent.opacity(0)]),
                                                             startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 0, y: h)))
                        ctx.stroke(line, with: .color(Theme.accent), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        for (i, p) in pts.enumerated() {
                            let r: CGFloat = i == dragging ? 6.5 : (editable ? 5 : 4)
                            ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)), with: .color(Theme.accent))
                        }
                    }
                    Color.clear
                        .onAppear { curveSize = g.size }
                        .onChange(of: g.size) { curveSize = $0 }
                    // The level being set, above the point.
                    if let i = dragging, i < curve.count {
                        let v = curve[i]
                        Text(signed(v) + " dB").font(.system(size: 10, weight: .semibold).monospacedDigit())
                            .padding(.horizontal, 5).padding(.vertical, 2)
                            .background(Capsule().fill(Theme.card))
                            .foregroundStyle(Theme.text)
                            .position(x: min(max(x(i), 24), w - 24),
                                      y: max(h / 2 - min(max(CGFloat(v) / range, -1), 1) * (h / 2 - 6) - 16, 8))
                    }
                }
                .contentShape(Rectangle())
                .gesture(editable ? DragGesture(minimumDistance: 0)
                    .onChanged { value in follow(value, count: curve.count, range: range) }
                    .onEnded { _ in commit() } : nil)
                .onHover { inside in state.showResizeCursor(inside && editable) }
                .onDisappear { state.reset() }
                // VoiceOver gets one adjustable element per band, in place of the drawing.
                .accessibilityElement(children: .ignore)
                .accessibilityChildren {
                    HStack(spacing: 0) {
                        ForEach(shown.indices, id: \.self) { i in
                            Rectangle()
                                .accessibilityLabel(spoken(i < labels.count ? labels[i] : "\(i + 1)"))
                                .accessibilityValue("\(shown[i]) dB")
                                .accessibilityAdjustableAction { nudge(band: i, $0) }
                        }
                    }
                }
            }
            HStack(spacing: 12) {
                if shownClearBass != nil {
                    Text("Clear\nBass").font(.system(size: 9)).multilineTextAlignment(.center).frame(width: 34)
                }
                GeometryReader { g in
                    ForEach(labels.indices, id: \.self) { i in
                        Text(labels[i]).font(.system(size: labels.count > 6 ? 8.5 : 10)).fixedSize()
                            .foregroundStyle(i == dragging ? Theme.text : Theme.secondary)
                            .position(x: Self.x(i, of: labels.count, width: g.size.width), y: g.size.height / 2)
                    }
                }
                .frame(height: 13)
            }
            .foregroundStyle(Theme.secondary)
        }
    }

    /// Where a band's point and label go: evenly across the curve area, with 8 pt margins.
    private static func x(_ band: Int, of count: Int, width: CGFloat) -> CGFloat {
        8 + (width - 16) * CGFloat(band) / CGFloat(max(count - 1, 1))
    }

    /// Picks the band nearest the pointer when a drag starts, then follows the pointer up and down.
    private func follow(_ drag: DragGesture.Value, count: Int, range: CGFloat) {
        // The points sit across the curve area's width with 8 pt margins.
        guard count > 1 else { return }
        if dragging == nil {
            let width = curveSize.width
            let step = (width - 16) / CGFloat(count - 1)
            dragging = min(max(Int(((drag.startLocation.x - 8) / step).rounded()), 0), count - 1)
            draft = bands
            draftClearBass = clearBass
        }
        guard let i = dragging, var d = draft, i < d.count else { return }
        d[i] = level(at: drag.location.y, height: curveSize.height, inset: 6, range: range)
        draft = d
    }


    private func level(at y: CGFloat, height: CGFloat, inset: CGFloat, range: CGFloat) -> Int {
        let half = max(height / 2 - inset, 1)
        let value = (height / 2 - y) / half * range
        return Int(min(max(value, -CGFloat(maxLevel)), CGFloat(maxLevel)).rounded())
    }

    /// One step up or down from VoiceOver; nil is Clear Bass.
    private func nudge(band: Int?, _ direction: AccessibilityAdjustmentDirection) {
        guard editable else { return }
        let step = direction == .increment ? 1 : -1
        func moved(_ v: Int) -> Int { min(max(v + step, -maxLevel), maxLevel) }
        var levels = bands
        if let band {
            guard band < levels.count else { return }
            levels[band] = moved(levels[band])
        }
        onCommit(levels, band == nil ? clearBass.map(moved) : clearBass)
    }

    /// "2.5k" → "2.5 kilohertz".
    private func spoken(_ label: String) -> String {
        label.hasSuffix("k") ? "\(label.dropLast()) kilohertz" : "\(label) hertz"
    }

    private func commit() {
        if let d = draft, d != bands || draftClearBass != clearBass { onCommit(d, draftClearBass ?? clearBass) }
        draft = nil
        draftClearBass = nil
        dragging = nil
        draggingClearBass = false
    }

    private func signed(_ v: Int) -> String { v > 0 ? "+\(v)" : v < 0 ? "−\(-v)" : "0" }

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

/// Levels while an equalizer drag is in progress, shown before they're sent. There is one
/// equalizer screen, so one shared state.
@MainActor
final class EQDragState: ObservableObject {
    static let shared = EQDragState()
    @Published var draft: [Int]?
    @Published var draftClearBass: Int?
    @Published var dragging: Int?
    @Published var draggingClearBass = false
    /// The curve area's size, recorded as it lays out.
    var curveSize = CGSize(width: 220, height: 96)

    private var cursorShown = false

    /// Pushes and pops exactly once each, however the pointer comes and goes.
    func showResizeCursor(_ show: Bool) {
        guard show != cursorShown else { return }
        cursorShown = show
        if show { NSCursor.resizeUpDown.push() } else { NSCursor.pop() }
    }

    /// The equalizer went away, perhaps mid-drag or with the pointer still over it.
    func reset() {
        showResizeCursor(false)
        if draft != nil { draft = nil }
        if draftClearBass != nil { draftClearBass = nil }
        if dragging != nil { dragging = nil }
        if draggingClearBass { draggingClearBass = false }
    }
}
