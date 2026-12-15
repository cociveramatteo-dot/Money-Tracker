import SwiftUI

/// La nuvoletta sopra il punto, con la punta che lo indica anche vicino ai bordi.
/// Importo verde se va tutto bene, rosso con la spiegazione se qualcosa va sotto zero.
struct TrailBubble: View {
    let stop: TrailStop
    let money: (Decimal) -> String
    let date: Date
    let recovery: Date?
    let point: CGPoint
    let width: CGFloat
    @State private var size = CGSize(width: 130, height: 46)

    var body: some View {
        let x = min(max(point.x - size.width / 2, 0), max(width - size.width, 0))
        VStack(spacing: 3) {
            if stop.isToday {
                Text("Saldo attuale").font(DS.Typo.caption)
            } else {
                Text("Atteso il \(date.formatted(.dateTime.day().month(.wide)))").font(DS.Typo.caption)
            }
            // Non solo il colore: c'è anche il segno.
            HStack(spacing: 5) {
                Image(systemName: stop.risk == nil ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .font(DS.Typo.caption)
                Text(money(stop.balance)).font(DS.Typo.sectionTitle).monospacedDigit()
            }
            .foregroundStyle(stop.risk == nil ? DS.accent : DS.danger)
            if let risk = stop.risk { warning(risk) }
        }
        .multilineTextAlignment(.center)
        .fixedSize()
        .foregroundStyle(DS.ink)
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(DS.paper, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(DS.heroDivider, lineWidth: 1))
        .overlay(alignment: .bottomLeading) {
            BubbleTip().fill(DS.paper)
                .frame(width: 12, height: 6)
                .offset(x: min(max(point.x - x - 6, 8), max(size.width - 20, 8)), y: 6)
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .offset(x: x, y: point.y - size.height - 14)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func warning(_ risk: TrailRisk) -> some View {
        Group {
            if let total = risk.total {
                Text("Sei sotto di \(money(-total))")
                if let recovery {
                    Text("Torni in positivo il \(recovery.formatted(.dateTime.day().month(.wide)))")
                }
            } else if let account = risk.account {
                Text("\(account.name) va a \(money(account.balance))")
                if let move = risk.move {
                    // Più avanti il buco si allarga: la proposta copre tutto il mese, e lo dice.
                    if move.amount > -account.balance {
                        Text("Per tutto il mese sposta \(money(move.amount)) da \(move.fromName)").fontWeight(.semibold)
                            .frame(width: 190).fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("Sposta \(money(move.amount)) da \(move.fromName)").fontWeight(.semibold)
                    }
                }
            }
        }
        .font(DS.Typo.caption)
    }

    private nonisolated struct BubbleTip: Shape {
        nonisolated func path(in r: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: r.minX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
            p.closeSubpath()
            return p
        }
    }
}
