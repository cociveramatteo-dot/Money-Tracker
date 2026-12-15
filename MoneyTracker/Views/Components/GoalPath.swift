import SwiftUI

/// Percorso verso la bandierina di un obiettivo: il punto sta alla percentuale raggiunta.
struct GoalPath: View {
    let progress: Double

    private var fraction: Double { progress.isFinite ? min(1, max(0, progress)) : 0 }

    var body: some View {
        Filling(value: fraction, delay: 0.25) { shown in
            GeometryReader { geometry in
                let path = GoalCurve().path(in: CGRect(origin: .zero, size: geometry.size))
                let walked = path.trimmedPath(from: 0, to: max(shown, 0.001))
                let head = walked.currentPoint ?? .zero
                ZStack {
                    path.stroke(DS.fog, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [1, 7]))
                    walked.stroke(DS.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    Circle().fill(DS.accent).frame(width: 12, height: 12).position(head)
                    Image(systemName: fraction >= 1 ? "flag.fill" : "flag")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(DS.accent)
                        .position(x: geometry.size.width - 2, y: -2)
                }
            }
        }
        .frame(height: 56)
        .padding(.horizontal, 12)
        .padding(.top, 14)
        .accessibilityElement(children: .ignore)
        .accessibilityValue(Text(fraction, format: .percent.precision(.fractionLength(0))))
    }

    private nonisolated struct GoalCurve: Shape {
        nonisolated func path(in r: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: 0, y: r.maxY - 6))
            p.addCurve(to: CGPoint(x: r.width * 0.5, y: r.height * 0.55),
                       control1: CGPoint(x: r.width * 0.18, y: r.maxY + 6),
                       control2: CGPoint(x: r.width * 0.32, y: r.height * 0.35))
            p.addCurve(to: CGPoint(x: r.maxX - 10, y: 12),
                       control1: CGPoint(x: r.width * 0.68, y: r.height * 0.75),
                       control2: CGPoint(x: r.width * 0.82, y: 8))
            return p
        }
    }
}
