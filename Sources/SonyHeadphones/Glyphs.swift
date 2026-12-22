import SwiftUI

/// Line icons in the style of Sony's headphone app, drawn on a 24×24 grid.
/// Original drawings, not copied artwork.
enum GlyphKind { case noiseCancel, ambient, off, eqSliders, music, signal }

struct Glyph: View {
    let kind: GlyphKind
    var color: Color = .white

    var body: some View {
        Canvas { ctx, size in
            let k = min(size.width, size.height) / 24
            ctx.translateBy(x: (size.width - 24 * k) / 2, y: (size.height - 24 * k) / 2)
            ctx.scaleBy(x: k, y: k)
            let line = StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round)
            let shade = GraphicsContext.Shading.color(color)

            func person() {
                ctx.stroke(Path(ellipseIn: CGRect(x: 9.2, y: 6.8, width: 5.6, height: 5.6)), with: shade, style: line)
                var body = Path()
                body.move(to: CGPoint(x: 7, y: 17.6))
                body.addQuadCurve(to: CGPoint(x: 17, y: 17.6), control: CGPoint(x: 12, y: 10.8))
                body.closeSubpath()
                ctx.stroke(body, with: shade, style: line)
            }

            switch kind {
            case .noiseCancel:
                person()
                ctx.stroke(Path(ellipseIn: CGRect(x: 2.5, y: 2.5, width: 19, height: 19)), with: shade, style: line)
            case .ambient:
                person()
                ctx.stroke(Path(ellipseIn: CGRect(x: 2.5, y: 2.5, width: 19, height: 19)), with: shade,
                           style: StrokeStyle(lineWidth: 1.7, lineCap: .round, dash: [0.1, 3.1]))
            case .off:
                ctx.stroke(Path(ellipseIn: CGRect(x: 7.5, y: 7.5, width: 9, height: 9)), with: shade, style: line)
            case .eqSliders:
                let knobs: [CGFloat] = [14, 9, 12, 16, 10]
                for (i, y) in knobs.enumerated() {
                    let x = 3 + CGFloat(i) * 4.5
                    var rail = Path()
                    rail.move(to: CGPoint(x: x, y: 3)); rail.addLine(to: CGPoint(x: x, y: 21))
                    ctx.stroke(rail, with: shade, style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                    ctx.fill(Path(roundedRect: CGRect(x: x - 1.9, y: y - 1.6, width: 3.8, height: 3.2), cornerRadius: 1),
                             with: shade)
                }
            case .music:
                var note = Path()
                note.move(to: CGPoint(x: 13.5, y: 15.5)); note.addLine(to: CGPoint(x: 13.5, y: 5.5))
                note.addQuadCurve(to: CGPoint(x: 17.5, y: 9.5), control: CGPoint(x: 14.5, y: 8))
                ctx.stroke(note, with: shade, style: line)
                ctx.fill(Path(ellipseIn: CGRect(x: 8.6, y: 13.4, width: 5.4, height: 4.4)), with: shade)
            case .signal:
                ctx.fill(Path(ellipseIn: CGRect(x: 10.2, y: 10.2, width: 3.6, height: 3.6)), with: shade)
                for r in [5.5, 9.0] as [CGFloat] {
                    for (a, b) in [(140.0, 220.0), (-40.0, 40.0)] {
                        var arc = Path()
                        arc.addArc(center: CGPoint(x: 12, y: 12), radius: r,
                                   startAngle: .degrees(a), endAngle: .degrees(b), clockwise: false)
                        ctx.stroke(arc, with: shade, style: line)
                    }
                }
            }
        }
    }
}

/// Sony-style battery: outline with the terminal on the left, level filled from the right.
struct BatteryGlyph: View {
    let level: Int
    var color: Color = .white

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let body = CGRect(x: w * 0.12, y: 0.75, width: w * 0.88 - 0.75, height: h - 1.5)
            ctx.stroke(Path(roundedRect: body, cornerRadius: 2), with: .color(color), lineWidth: 1.5)
            ctx.fill(Path(roundedRect: CGRect(x: 0, y: h * 0.3, width: w * 0.1, height: h * 0.4), cornerRadius: 1),
                     with: .color(color))
            let inner = body.insetBy(dx: 2.5, dy: 2.5)
            let fillW = max(1.5, inner.width * CGFloat(min(max(level, 0), 100)) / 100)
            ctx.fill(Path(CGRect(x: inner.maxX - fillW, y: inner.minY, width: fillW, height: inner.height)),
                     with: .color(level <= 20 ? .orange : color))
        }
    }
}
