import SwiftUI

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
