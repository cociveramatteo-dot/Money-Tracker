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
    @State private var flight: TransferFlight?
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
            flight = note.userInfo?["flight"] as? TransferFlight
            token += 1
            let mine = token
            withAnimation(reduceMotion ? nil : Motion.pop) { visible = true }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(flight == nil ? 1150 : 2100))
                guard mine == token else { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { visible = false }
            }
        }
    }

    @ViewBuilder
    private var badge: some View {
        if let flight {
            TransferFlightBadge(flight: flight)
        } else if isTransfer {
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
                DrawnCheckShape().trim(from: 0, to: drawn)
                    .stroke(DS.onAccent, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                    .frame(width: 24, height: 18)
            }
            .frame(width: 58, height: 58)
            .background(DS.accent, in: Circle())
        }
    }
}

nonisolated struct DrawnCheckShape: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY + rect.height * 0.05))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.36, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return path
    }
}

/// Cosa mostrare quando un trasferimento sposta davvero i soldi.
struct TransferFlight: Equatable {
    let fromName: String
    let toName: String
    let amount: Decimal
    let fromBefore: Decimal
    let toBefore: Decimal
}

/// L'importo viaggia da un conto all'altro e i due saldi scorrono insieme.
private struct TransferFlightBadge: View {
    let flight: TransferFlight
    @AppStorage("hideBalance") private var hideBalance = false
    @State private var landed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: DS.Space.s) {
            side(flight.fromName, landed ? flight.fromBefore - flight.amount : flight.fromBefore, .leading)
            GeometryReader { geometry in
                Text(flight.amount.currencyFormatted(hidden: hideBalance))
                    .font(DS.Typo.caption.weight(.bold)).monospacedDigit()
                    .foregroundStyle(DS.accent)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(DS.onAccent, in: Capsule())
                    .fixedSize()
                    .position(x: landed ? geometry.size.width - 34 : 34, y: geometry.size.height / 2)
            }
            .frame(minWidth: 96, maxHeight: 40)
            side(flight.toName, landed ? flight.toBefore + flight.amount : flight.toBefore, .trailing)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(DS.accent, in: RoundedRectangle(cornerRadius: 22))
        .padding(.horizontal, 16)
        .onAppear {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.75).delay(0.35)) { landed = true }
        }
    }

    private func side(_ name: String, _ balance: Decimal, _ alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(name).font(DS.Typo.caption).foregroundStyle(DS.onAccent.opacity(0.85)).lineLimit(1)
            Text(balance.currencyFormatted(hidden: hideBalance))
                .font(DS.Typo.secondary.weight(.semibold)).monospacedDigit()
                .foregroundStyle(DS.onAccent)
                .contentTransition(.numericText(value: (balance as NSDecimalNumber).doubleValue))
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: 120, alignment: alignment == .leading ? .leading : .trailing)
    }
}
