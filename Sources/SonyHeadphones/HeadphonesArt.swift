import SwiftUI

/// Original vector drawing of over-ear headphones (front view), drawn in a 120×120 space
/// and scaled to fit. Not a copy of any product photo.
struct HeadphonesArt: View {
    var body: some View {
        Canvas { ctx, size in
            let s = min(size.width, size.height) / 120
            ctx.translateBy(x: (size.width - 120 * s) / 2, y: (size.height - 120 * s) / 2)
            ctx.scaleBy(x: s, y: s)

            let shell = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [Color(white: 0.30), Color(white: 0.12)]),
                startPoint: CGPoint(x: 0, y: 20), endPoint: CGPoint(x: 0, y: 110))
            let cushion = GraphicsContext.Shading.color(Color(white: 0.07))
            let highlight = GraphicsContext.Shading.color(Color.white.opacity(0.18))

            // Headband: outer padded arc plus a thin inner band.
            var band = Path()
            band.addArc(center: CGPoint(x: 60, y: 62), radius: 44,
                        startAngle: .degrees(198), endAngle: .degrees(342), clockwise: false)
            ctx.stroke(band, with: shell, style: StrokeStyle(lineWidth: 9, lineCap: .round))
            var inner = Path()
            inner.addArc(center: CGPoint(x: 60, y: 62), radius: 38,
                         startAngle: .degrees(205), endAngle: .degrees(335), clockwise: false)
            ctx.stroke(inner, with: highlight, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))

            // Sliders from band to cups.
            for x in [17.0, 103.0] {
                let slider = Path(roundedRect: CGRect(x: x - 2.5, y: 46, width: 5, height: 20), cornerRadius: 2.5)
                ctx.fill(slider, with: .color(Color(white: 0.45)))
            }

            // Ear cups: oval shell, darker cushion facing inward, small highlight.
            for (x, inward) in [(17.0, 1.0), (103.0, -1.0)] {
                let cup = Path(roundedRect: CGRect(x: x - 15, y: 60, width: 30, height: 46), cornerRadius: 15)
                ctx.fill(cup, with: shell)
                let pad = Path(roundedRect: CGRect(x: x - 15 + (inward > 0 ? 18 : 0), y: 63, width: 12, height: 40),
                               cornerRadius: 6)
                ctx.fill(pad, with: cushion)
                let shine = Path(roundedRect: CGRect(x: x - 9 + (inward > 0 ? -2 : 8), y: 66, width: 3, height: 18),
                                 cornerRadius: 1.5)
                ctx.fill(shine, with: highlight)
            }
        }
        .accessibilityLabel("Headphones")
    }
}
