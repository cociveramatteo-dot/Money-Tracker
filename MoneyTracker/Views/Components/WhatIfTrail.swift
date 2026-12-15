import SwiftUI

/// «E se?»: la linea di prima resta in trasparenza, quella nuova si sposta con le ipotesi.
struct WhatIfTrail: View {
    let before: [Double]
    /// Di quanto le ipotesi spostano il sentiero (si applicano da oggi).
    let shift: Double
    var colorOfShift: Color

    var body: some View {
        WhatIfLines(before: before, shift: shift, color: colorOfShift)
            .animation(Motion.draw, value: shift)
            .animation(Motion.draw, value: before)
            .frame(height: 46)
            .accessibilityHidden(true)
    }

    private struct WhatIfLines: View, @MainActor Animatable {
        var before: [Double]
        var shift: Double
        let color: Color

        var animatableData: AnimatablePair<Double, TrailSeries> {
            get { AnimatablePair(shift, TrailSeries(values: before)) }
            set { shift = newValue.first; before = newValue.second.values }
        }

        var body: some View {
            Canvas { context, size in
                guard before.count > 1 else { return }
                let after = before.map { $0 + shift }
                let all = before + after
                let lo = all.min() ?? 0, hi = all.max() ?? 0
                func path(_ values: [Double]) -> Path {
                    var p = Path()
                    for (i, v) in values.enumerated() {
                        let t = hi > lo ? (v - lo) / (hi - lo) : 0.5
                        let point = CGPoint(x: 6 + (size.width - 12) * CGFloat(i) / CGFloat(values.count - 1),
                                            y: 6 + (size.height - 12) * CGFloat(1 - t))
                        i == 0 ? p.move(to: point) : p.addLine(to: point)
                    }
                    return p
                }
                let style = StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)
                context.stroke(path(before), with: .color(DS.smoke.opacity(0.35)), style: style)
                if shift != 0 {
                    context.stroke(path(after), with: .color(color), style: style)
                    if let end = path(after).currentPoint {
                        context.fill(Path(ellipseIn: CGRect(x: end.x - 4, y: end.y - 4, width: 8, height: 8)), with: .color(color))
                    }
                }
            }
        }
    }
}
