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

/// «Trascina per aggiornare»: al posto della rotellina, il sentiero chiuso ad anello. Il tratto
/// verde è quello percorso, tratteggiato quello che manca. Compare solo se lo chiedi tu col dito.
private struct TrailRefresh: ViewModifier {
    let action: () async -> Void
    @State private var pull: CGFloat = 0
    @State private var dragging = false
    @State private var busy = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .refreshable {
                busy = true
                // Un istante minimo, altrimenti il segno sparisce prima di farsi vedere.
                async let pause: Void? = try? Task.sleep(for: .milliseconds(900))
                await action()
                _ = await pause
                busy = false
            }
            .onAppear { UIRefreshControl.appearance().tintColor = .clear }
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                max(0, -(geometry.contentOffset.y + geometry.contentInsets.top)).rounded()
            } action: { _, next in
                pull = next
            }
            .onScrollPhaseChange { _, phase in
                dragging = phase == .interacting
            }
            .overlay(alignment: .top) {
                if busy || (dragging && pull > 24) {
                    TimelineView(.animation(paused: !busy || reduceMotion)) { timeline in
                        let turn = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.1) / 1.1
                        TrailRing(progress: busy ? (reduceMotion ? 0.75 : turn) : min(1, Double(pull - 24) / 80))
                    }
                    .padding(.top, 12)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
    }
}

private struct TrailRing: View {
    let progress: Double
    private let side: CGFloat = 30

    var body: some View {
        ZStack {
            Circle().stroke(DS.smoke.opacity(0.45), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [1, 6]))
            Circle().trim(from: 0, to: progress)
                .stroke(DS.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Circle().fill(DS.accent).frame(width: 7, height: 7)
                .offset(y: -side / 2)
                .rotationEffect(.degrees(360 * progress))
        }
        .frame(width: side, height: side)
        .padding(6)
        .background(DS.paper, in: Circle())
    }
}

extension View {
    func trailRefresh(_ action: @escaping () async -> Void) -> some View { modifier(TrailRefresh(action: action)) }
}
