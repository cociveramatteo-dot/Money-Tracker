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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack {
            Spacer()
            if visible {
                Image(systemName: "checkmark")
                    .scaledFont(size: 22, weight: .bold)
                    .foregroundStyle(DS.onAccent)
                    .frame(width: 58, height: 58)
                    .background(DS.accent, in: Circle())
                    .shadow(color: DS.accent.opacity(0.35), radius: 14, y: 6)
                    .symbolEffect(.bounce, options: .nonRepeating, value: token)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.4).combined(with: .opacity))
                    .padding(.bottom, FloatingTabBar.reservedHeight + 24)
            }
        }
        .frame(maxWidth: .infinity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onReceive(NotificationCenter.default.publisher(for: .movementSaved)) { _ in
            token += 1
            let mine = token
            withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.6)) { visible = true }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(1100))
                guard mine == token else { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { visible = false }
            }
        }
    }
}
