import SwiftUI

extension Notification.Name {
    /// Inviata quando un movimento è stato salvato (nuovo o modificato).
    static let movementSaved = Notification.Name("bucktrail.movementSaved")
}

/// Piccolo «tick» verde che compare sopra la tab bar per un istante dopo un salvataggio.
/// Non intercetta tocchi e non è letto da VoiceOver (il salvataggio ha già la vibrazione di successo).
struct SavedCheckOverlay: View {
    @State private var visible = false
    @State private var token = 0
    /// Giroconto: l'importo viaggia da un conto all'altro invece della semplice spunta.
    @State private var isTransfer = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack {
            Spacer()
            if visible {
                badge
                    .id(token)
                    .shadow(color: DS.accent.opacity(0.35), radius: 14, y: 6)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.4).combined(with: .opacity))
                    .padding(.bottom, TabBarMetrics.reservedHeight + 24)
            }
        }
        .frame(maxWidth: .infinity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onReceive(NotificationCenter.default.publisher(for: .movementSaved)) { note in
            isTransfer = note.object as? String == "transfer"
            token += 1
            let mine = token
            withAnimation(reduceMotion ? nil : Motion.pop) { visible = true }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(1150))
                guard mine == token else { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { visible = false }
            }
        }
    }

    @ViewBuilder
    private var badge: some View {
        if isTransfer {
            HStack(spacing: DS.Space.s) {
                Circle().fill(DS.onAccent.opacity(0.55)).frame(width: 9, height: 9)
                Filling(value: 1, delay: 0.1) { travelled in
                    ZStack(alignment: .leading) {
                        Capsule().fill(DS.onAccent.opacity(0.3)).frame(width: 46, height: 2)
                        Circle().fill(DS.onAccent).frame(width: 11, height: 11).offset(x: 35 * travelled)
                    }
                }
                .frame(width: 46, height: 11)
                Circle().fill(DS.onAccent).frame(width: 9, height: 9)
            }
            .padding(.horizontal, 18)
            .frame(height: 46)
            .background(DS.accent, in: Capsule())
        } else {
            // La spunta si disegna.
            Filling(value: 1, delay: 0.08) { drawn in
                CheckShape().trim(from: 0, to: drawn)
                    .stroke(DS.onAccent, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                    .frame(width: 24, height: 18)
            }
            .frame(width: 58, height: 58)
            .background(DS.accent, in: Circle())
        }
    }
}

private struct CheckShape: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY + rect.height * 0.05))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.36, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return path
    }
}
