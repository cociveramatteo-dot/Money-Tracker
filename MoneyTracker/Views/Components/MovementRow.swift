import SwiftUI

struct MovementRow: View {
    enum Kind { case expense, income, transfer }

    /// Presentazione opzionale per spese divise e rimborsi (progetto S-80 §6.2, mockup 04–05).
    /// Quando `nil`, `MovementRow` rimane identico a prima.
    struct SplitPresentation {
        enum Role {
            case open(receivedFraction: Double, receivedLabel: String, remainingLabel: String, hasDuplicate: Bool)
            case settled(summaryLabel: String, hasDuplicate: Bool)
            case archived(hasDuplicate: Bool)
            case readOnlyFuture
            case invalid
            case reimbursement
        }

        let role: Role
        /// Parte evidenziata in `DS.ink` aggiunta dopo `metadata` (es. «tua quota 26,68 €»).
        let highlightedMetadata: String?
        let barAccessibilityLabel: String?

        @MainActor
        static func make(
            for transaction: Transaction,
            splitIndex: SplitIndex,
            money: (Decimal) -> String
        ) -> SplitPresentation? {
            if let result = splitIndex.splitResult(forExpenseId: transaction.id) {
                let hasDuplicate = splitIndex.hasDuplicateSplits(forExpenseId: transaction.id)
                if result.isReadOnlyFuture {
                    return SplitPresentation(
                        role: .readOnlyFuture,
                        highlightedMetadata: nil,
                        barAccessibilityLabel: NSLocalizedString("split_future_readonly_title", comment: "Read-only future split")
                    )
                }
                guard result.isValid else {
                    return SplitPresentation(
                        role: .invalid,
                        highlightedMetadata: nil,
                        barAccessibilityLabel: NSLocalizedString("Da sistemare", comment: "Invalid split badge")
                    )
                }
                let shareText = String(
                    format: NSLocalizedString("split_row_your_share", comment: "your share X"),
                    money(result.countedExpense)
                )
                let barA11y = String(
                    format: NSLocalizedString("split_received_of", comment: "Received X of O"),
                    money(result.totalReceived),
                    money(result.totalOwed)
                )
                switch result.status {
                case .open:
                    let frac = result.totalOwed > 0 ? (result.totalReceived / result.totalOwed).asDouble : 0
                    return SplitPresentation(
                        role: .open(
                            receivedFraction: frac,
                            receivedLabel: barA11y,
                            remainingLabel: money(result.openCredit),
                            hasDuplicate: hasDuplicate
                        ),
                        highlightedMetadata: shareText,
                        barAccessibilityLabel: barA11y
                    )
                case .settled:
                    let summary = result.totalReceived > 0
                        ? "\(NSLocalizedString("Saldato", comment: "Settled")) · \(money(result.totalReceived))"
                        : NSLocalizedString("Saldato", comment: "Settled")
                    return SplitPresentation(
                        role: .settled(summaryLabel: summary, hasDuplicate: hasDuplicate),
                        highlightedMetadata: shareText,
                        barAccessibilityLabel: barA11y
                    )
                case .archived:
                    return SplitPresentation(
                        role: .archived(hasDuplicate: hasDuplicate),
                        highlightedMetadata: shareText,
                        barAccessibilityLabel: NSLocalizedString("Archiviato", comment: "Archived")
                    )
                }
            }

            if splitIndex.isReimbursement(transaction.id) {
                return SplitPresentation(
                    role: .reimbursement,
                    highlightedMetadata: nil,
                    barAccessibilityLabel: nil
                )
            }

            return nil
        }
    }

    let name: String
    /// Testo già localizzato e formattato dalla vista chiamante.
    let metadata: String
    /// Suffisso opzionale (es. " · 15 ott") che non viene mai troncato quando `metadata` è lungo.
    var metadataTail: String? = nil
    var singleLineMetadata = false
    /// Importo già formattato, senza segno.
    let amount: String
    let categoryName: String
    let categorySymbol: String
    var kind: Kind = .expense
    var isPlanned = false
    var compact = false
    var compactSplitFooter = false
    var isRecurring = false
    var splitPresentation: SplitPresentation? = nil
    /// Quando il movimento è appena stato creato, la riga entra e si evidenzia per un istante.
    var createdAt: Date? = nil
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isArchivedSplit: Bool {
        if case .archived = splitPresentation?.role { return true }
        return false
    }

    private var isInvalidSplit: Bool {
        if case .invalid = splitPresentation?.role { return true }
        return false
    }

    private var isReimbursementRow: Bool {
        if case .reimbursement = splitPresentation?.role { return true }
        return false
    }

    private var amountColor: Color {
        if isArchivedSplit { return DS.smoke }
        if isPlanned { return DS.plannedText }
        switch kind {
        case .expense: return DS.ink
        case .income: return DS.accent
        case .transfer: return DS.transfer
        }
    }
    private var signedAmount: String {
        switch kind {
        case .expense: return "−" + amount
        case .income: return "+" + amount
        case .transfer: return amount
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: (compactSplitFooter && splitPresentation != nil) ? 5 : 8) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: DS.Space.s) {
                    movementTitle
                    metadataView
                    Text(signedAmount).font(DS.Typo.rowAmount).foregroundStyle(amountColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            } else {
                standardRow
            }

            if let splitPresentation {
                if compactSplitFooter {
                    compactSplitBar(splitPresentation)
                        .padding(.leading, dynamicTypeSize.isAccessibilitySize ? 0 : 50)
                } else {
                    splitFooter(splitPresentation)
                        .padding(.leading, dynamicTypeSize.isAccessibilitySize ? 0 : 50)
                }
            }
        }
        .padding(.vertical, compact ? 10 : DS.Layout.rowVPad)
        .modifier(FreshRow(createdAt: createdAt))
        .accessibilityElement(children: .combine)
    }

    private var movementTitle: some View {
        HStack(spacing: DS.Space.xs) {
            Text(name).font(DS.Typo.rowName).foregroundStyle(DS.ink)
            if isRecurring {
                Image(systemName: "repeat")
                    .font(DS.Typo.caption)
                    .foregroundStyle(DS.smoke)
                    .accessibilityLabel(Text("Ricorrenza"))
            }
            if let badge = splitTitleBadge {
                Image(systemName: badge.symbol)
                    .scaledFont(size: 11, weight: .semibold)
                    .foregroundStyle(badge.color)
                    .accessibilityHidden(true)
            }
        }
    }

    private var splitTitleBadge: (symbol: String, color: Color)? {
        guard let role = splitPresentation?.role else { return nil }
        switch role {
        case .open: return ("person.2.fill", DS.planned)
        case .settled: return ("person.2.fill", DS.accent)
        case .archived: return ("person.2.fill", DS.smoke)
        case .readOnlyFuture: return ("lock.fill", DS.smoke)
        case .invalid: return ("person.2.fill", DS.danger)
        case .reimbursement: return nil
        }
    }

    private var resolvedIconSymbol: String {
        if isReimbursementRow { return "arrow.uturn.down" }
        return kind == .transfer ? "arrow.left.arrow.right" : categorySymbol
    }

    private var resolvedIconForeground: Color {
        if isReimbursementRow { return DS.accent }
        if isInvalidSplit { return DS.danger }
        if isArchivedSplit { return DS.smoke }
        if isPlanned { return DS.plannedText }
        return kind == .transfer ? DS.transfer : CategoryTint.tint(for: categoryName).foreground
    }

    private var resolvedIconBackground: Color {
        if isReimbursementRow { return DS.accentSoft }
        if isInvalidSplit { return DS.dangerSoft }
        if isArchivedSplit { return DS.divider }
        return CategoryTint.tint(for: kind == .transfer ? "Giroconto" : categoryName).background
    }

    @ViewBuilder
    private var metadataView: some View {
        if let highlighted = splitPresentation?.highlightedMetadata, !highlighted.isEmpty {
            let prefix = metadata.isEmpty ? "" : "\(metadata) · "
            if dynamicTypeSize.isAccessibilitySize {
                Text("\(Text(prefix).foregroundStyle(DS.smoke))\(Text(highlighted).foregroundStyle(DS.ink).fontWeight(.medium))")
                    .font(DS.Typo.caption)
                    .monospacedDigit()
                    .lineLimit(2)
            } else {
                HStack(spacing: 0) {
                    if !metadata.isEmpty {
                        Text(metadata)
                            .foregroundStyle(DS.smoke)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Text(" · ")
                            .foregroundStyle(DS.smoke)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    Text(highlighted)
                        .foregroundStyle(DS.ink)
                        .fontWeight(.medium)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .font(DS.Typo.caption)
                .monospacedDigit()
            }
        } else if let metadataTail, !metadataTail.isEmpty {
            HStack(spacing: 0) {
                Text(metadata)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(metadataTail)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .font(DS.Typo.caption)
            .foregroundStyle(DS.smoke)
        } else {
            Text(metadata)
                .font(DS.Typo.caption)
                .foregroundStyle(DS.smoke)
                .lineLimit(singleLineMetadata ? 1 : nil)
        }
    }

    private var standardRow: some View {
        HStack(spacing: DS.Space.m) {
            Image(systemName: resolvedIconSymbol)
                .font(DS.Typo.rowName)
                .foregroundStyle(resolvedIconForeground)
                .frame(width: 38, height: 38)
                .background {
                    if !isPlanned {
                        RoundedRectangle(cornerRadius: DS.Space.m)
                            .fill(resolvedIconBackground)
                    }
                }
                .overlay {
                    if isPlanned {
                        RoundedRectangle(cornerRadius: DS.Space.m)
                            .strokeBorder(DS.planned, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    }
                }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DS.Space.xs) {
                movementTitle
                    .lineLimit(1)
                metadataView
            }
            Spacer(minLength: DS.Space.s)
            Text(signedAmount).font(DS.Typo.rowAmount).foregroundStyle(amountColor)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(1)
        }
    }

    /// R-07: versione compatta per «Ultimi movimenti» in Home — mantiene l'altezza
    /// coerente con le altre righe integrando una barra percentuale sottile (3 pt).
    @ViewBuilder
    private func compactSplitBar(_ presentation: SplitPresentation) -> some View {
        switch presentation.role {
        case .open(let fraction, _, _, let hasDuplicate):
            VStack(alignment: .leading, spacing: 4) {
                SplitProgressBar(
                    style: .open(receivedFraction: fraction),
                    height: 3,
                    accessibilityText: presentation.barAccessibilityLabel
                )
                if hasDuplicate { needsAttentionPill }
            }
        case .settled(_, let hasDuplicate):
            VStack(alignment: .leading, spacing: 4) {
                SplitProgressBar(
                    style: .settled,
                    height: 3,
                    accessibilityText: presentation.barAccessibilityLabel
                )
                if hasDuplicate { needsAttentionPill }
            }
        case .archived(let hasDuplicate):
            VStack(alignment: .leading, spacing: 4) {
                SplitProgressBar(
                    style: .archived,
                    height: 3,
                    accessibilityText: presentation.barAccessibilityLabel
                )
                if hasDuplicate { needsAttentionPill }
            }
        case .readOnlyFuture:
            readOnlyFuturePill
        case .invalid:
            needsAttentionPill
        case .reimbursement:
            EmptyView()
        }
    }

    @ViewBuilder
    private func splitFooter(_ presentation: SplitPresentation) -> some View {
        switch presentation.role {
        case .open(let fraction, let receivedLabel, let remainingLabel, let hasDuplicate):
            VStack(alignment: .leading, spacing: 5) {
                SplitProgressBar(
                    style: .open(receivedFraction: fraction),
                    height: 5,
                    accessibilityText: presentation.barAccessibilityLabel
                )
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) {
                        Text(receivedLabel)
                            .font(DS.Typo.caption)
                            .monospacedDigit()
                            .foregroundStyle(DS.smoke)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(remainingLabel)
                            .font(DS.Typo.caption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(DS.plannedText)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(receivedLabel)
                            .font(DS.Typo.caption)
                            .monospacedDigit()
                            .foregroundStyle(DS.smoke)
                        Text(remainingLabel)
                            .font(DS.Typo.caption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(DS.plannedText)
                    }
                }
                if hasDuplicate {
                    needsAttentionPill
                }
            }

        case .settled(let summaryLabel, let hasDuplicate):
            VStack(alignment: .leading, spacing: 5) {
                SplitProgressBar(
                    style: .settled,
                    height: 5,
                    accessibilityText: presentation.barAccessibilityLabel
                )
                HStack(spacing: 6) {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle.fill")
                            .scaledFont(size: 11)
                        Text(summaryLabel)
                            .font(DS.Typo.caption.weight(.semibold))
                            .monospacedDigit()
                    }
                    .foregroundStyle(DS.accent)
                    Spacer(minLength: 4)
                    Text("100%")
                        .font(DS.Typo.caption)
                        .monospacedDigit()
                        .foregroundStyle(DS.smoke)
                }
                if hasDuplicate {
                    needsAttentionPill
                }
            }

        case .archived(let hasDuplicate):
            VStack(alignment: .leading, spacing: 5) {
                SplitProgressBar(
                    style: .archived,
                    height: 5,
                    accessibilityText: presentation.barAccessibilityLabel
                )
                if hasDuplicate {
                    needsAttentionPill
                }
            }

        case .readOnlyFuture:
            readOnlyFuturePill

        case .invalid:
            needsAttentionPill

        case .reimbursement:
            EmptyView()
        }
    }

    private var readOnlyFuturePill: some View {
        HStack(spacing: 4) {
            Image(systemName: "lock.fill")
                .scaledFont(size: 10, weight: .semibold)
            Text("split_future_readonly_title")
                .font(DS.Typo.caption.weight(.medium))
        }
        .foregroundStyle(DS.smoke)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(DS.paper, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(DS.fog))
    }

    private var needsAttentionPill: some View {
        HStack(spacing: 4) {
            Image(systemName: "exclamationmark.triangle.fill")
                .scaledFont(size: 10, weight: .semibold)
            Text("Da sistemare")
                .font(DS.Typo.caption.weight(.semibold))
        }
        .foregroundStyle(DS.danger)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(DS.dangerSoft, in: RoundedRectangle(cornerRadius: 8))
    }
}

private struct FreshRow: ViewModifier {
    let createdAt: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var arrived = false
    @State private var glow = false

    private var isFresh: Bool {
        guard let createdAt, !reduceMotion, !Motion.isOff else { return false }
        return -createdAt.timeIntervalSinceNow < 3
    }

    func body(content: Content) -> some View {
        let waiting = isFresh && !arrived
        content
            .offset(x: waiting ? 28 : 0)
            .opacity(waiting ? 0 : 1)
            .background {
                RoundedRectangle(cornerRadius: 12).fill(DS.accentSoft)
                    .padding(.horizontal, -8)
                    .opacity(glow ? 1 : 0)
            }
            .task {
                guard isFresh, !arrived else { return }
                // Il tempo che il foglio di inserimento si chiuda.
                try? await Task.sleep(for: .milliseconds(320))
                withAnimation(Motion.move) { arrived = true; glow = true }
                try? await Task.sleep(for: .milliseconds(900))
                withAnimation(Motion.draw) { glow = false }
            }
    }
}

#Preview("Light") {
    MovementRow(name: "Spesa", metadata: "Cibo · Conto · 13 nov", amount: "42 €", categoryName: "Cibo", categorySymbol: "cart")
        .padding().background(DS.surface).environment(\.colorScheme, .light)
}
#Preview("Dark") {
    VStack {
        MovementRow(name: "Spesa", metadata: "Cibo · Conto · 13 nov", amount: "42 €", categoryName: "Cibo", categorySymbol: "cart")
        MovementRow(name: "Stipendio", metadata: "Lavoro · Conto", amount: "2.000 €", categoryName: "Lavoro", categorySymbol: "briefcase", kind: .income)
        MovementRow(name: "Affitto", metadata: "Casa · Conto", amount: "600 €", categoryName: "Casa", categorySymbol: "house", isPlanned: true)
        MovementRow(name: "Giroconto", metadata: "Conto · Risparmio", amount: "100 €", categoryName: "Giroconto", categorySymbol: "", kind: .transfer)
    }.padding().background(DS.surface).environment(\.colorScheme, .dark)
}
