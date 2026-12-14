import SwiftUI

/// Barretta di avanzamento «Sentiero» per le spese divise (mockup 04, 05, 06, 07):
/// - Aperto: verde pieno (`DS.accent`) per il ricevuto + tratteggio ambra (`DS.planned`) per il residuo;
/// - Saldato: barra piena verde (`DS.accent`);
/// - Archiviato: barra piena grigia (`DS.fog`).
struct SplitProgressBar: View {
    enum Style: Equatable {
        case open(receivedFraction: Double)
        case settled
        case archived
    }

    let style: Style
    var height: CGFloat = 5
    var accessibilityText: String? = nil

    private var received: Double {
        guard case .open(let raw) = style, raw.isFinite else { return 0 }
        return min(1, max(0, raw))
    }

    var body: some View {
        // La parte rimborsata avanza fino al suo posto.
        Filling(value: received) { shown in
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            guard w > 0, h > 0 else { return }
            let radius = h / 2

            switch style {
            case .settled:
                let rect = CGRect(x: 0, y: 0, width: w, height: h)
                ctx.fill(Path(roundedRect: rect, cornerRadius: radius), with: .color(DS.accent))

            case .archived:
                let rect = CGRect(x: 0, y: 0, width: w, height: h)
                ctx.fill(Path(roundedRect: rect, cornerRadius: radius), with: .color(DS.fog))

            case .open:
                let fraction = shown
                let gap: CGFloat = fraction > 0 && fraction < 1 ? 5 : 0
                let greenWidth = fraction > 0 ? max(h, (w - gap) * fraction) : 0

                if greenWidth > 0 {
                    let greenRect = CGRect(x: 0, y: 0, width: min(w, greenWidth), height: h)
                    ctx.fill(Path(roundedRect: greenRect, cornerRadius: radius), with: .color(DS.accent))
                }

                let dashStart = greenWidth > 0 ? greenWidth + gap : 0
                let remainingWidth = w - dashStart
                if remainingWidth > 1 {
                    let idealDash: CGFloat = 11
                    let dashGap: CGFloat = 4
                    let step = idealDash + dashGap
                    let count = max(1, Int(floor((remainingWidth + dashGap) / step)))
                    let totalGaps = CGFloat(max(0, count - 1)) * dashGap
                    let dashWidth = max(h, (remainingWidth - totalGaps) / CGFloat(count))
                    var x = dashStart
                    for _ in 0..<count {
                        let clampedW = min(dashWidth, w - x)
                        if clampedW <= 0 { break }
                        let dashRect = CGRect(x: x, y: 0, width: clampedW, height: h)
                        ctx.fill(Path(roundedRect: dashRect, cornerRadius: radius), with: .color(DS.planned))
                        x += dashWidth + dashGap
                    }
                }
            }
        }
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText ?? "")
        .accessibilityHidden(accessibilityText == nil)
    }
}

#Preview("Light") {
    VStack(spacing: 16) {
        SplitProgressBar(style: .open(receivedFraction: 0.5))
        SplitProgressBar(style: .open(receivedFraction: 0))
        SplitProgressBar(style: .settled)
        SplitProgressBar(style: .archived)
    }
    .padding()
    .background(DS.surface)
    .environment(\.colorScheme, .light)
}

#Preview("Dark") {
    VStack(spacing: 16) {
        SplitProgressBar(style: .open(receivedFraction: 0.5))
        SplitProgressBar(style: .open(receivedFraction: 0))
        SplitProgressBar(style: .settled)
        SplitProgressBar(style: .archived)
    }
    .padding()
    .background(DS.surface)
    .environment(\.colorScheme, .dark)
}
