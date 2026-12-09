import SwiftUI

/// Scheda «Primi passi · X di 5» in Home (S-91i, tavola `Guida.png` pannello 4).
/// Le 5 voci si spuntano automaticamente; toccando una voce incompleta si apre l'azione corrispondente.
struct GuideGettingStartedCard: View {
    enum Style { case homeCard, settingsList, panel }

    let progress: GuideGettingStartedProgress
    var style: Style = .homeCard
    var onToggle: (String, Bool) -> Void = { _, _ in }
    var onRestart: (() -> Void)? = nil
    /// Solo per `.panel`: tendina che si alza e si abbassa, come la legenda delle Mappe.
    var isExpanded: Binding<Bool> = .constant(true)
    let onDismiss: () -> Void
    let onStartTour: () -> Void
    let onAddAccount: () -> Void
    let onAddExpense: () -> Void
    let onAddPlanned: () -> Void
    let onOpenWhatIf: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct StepRow: Identifiable {
        let id: String
        let titleKey: String
        let titleFallback: String
        let isDone: Bool
        let action: () -> Void
    }

    private var rows: [StepRow] {
        [
            StepRow(
                id: "tour",
                titleKey: "guide_gs_step1",
                titleFallback: "Fai il giro guidato",
                isDone: progress.didCompleteBasicsTour,
                action: onStartTour
            ),
            StepRow(
                id: "accounts",
                titleKey: "guide_gs_step2",
                titleFallback: "Aggiungi i tuoi conti con il saldo vero",
                isDone: progress.hasAccount,
                action: onAddAccount
            ),
            StepRow(
                id: "expense",
                titleKey: "guide_gs_step3",
                titleFallback: "Registra la prima spesa",
                isDone: progress.hasExpense,
                action: onAddExpense
            ),
            StepRow(
                id: "planned",
                titleKey: "guide_gs_step4",
                titleFallback: "Pianifica una spesa futura o fissa",
                isDone: progress.hasPlannedOrFixed,
                action: onAddPlanned
            ),
            StepRow(
                id: "whatif",
                titleKey: "guide_gs_step5",
                titleFallback: "Prova «E se…?»",
                isDone: progress.hasTriedWhatIf,
                action: onOpenWhatIf
            ),
        ]
    }

    private var titleText: String {
        progress.isAllDone
            ? GuideL10n.string("guide_gs_all_done", fallback: "Fatto, sei pronto!")
            : GuideL10n.format("guide_gs_header_format", fallback: "Primi passi · %lld di %lld",
                               Int64(progress.completedCount), Int64(progress.totalCount))
    }

    /// Tendina chiusa: pillola alta come il «+», con titolo, avanzamento, freccia per aprire e X.
    private var compactBody: some View {
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 7) {
                Text(titleText)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DS.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(DS.divider)
                        Capsule().fill(DS.accent)
                            .frame(width: max(0, geo.size.width * progress.fraction))
                    }
                }
                .frame(height: 5)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                haptic(.soft)
                withAnimation(reduceMotion ? .none : .spring(response: 0.35, dampingFraction: 0.85)) { isExpanded.wrappedValue = true }
            } label: {
                Image(systemName: "chevron.up")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DS.smoke)
                    .frame(width: 32, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(GuideL10n.string("guide_gs_expand_a11y", fallback: "Espandi Primi passi"))
            .accessibilityIdentifier("guide_primiPassi_toggle")
            Button {
                haptic(.soft)
                onDismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DS.smoke)
                    .frame(width: 36, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(GuideL10n.string("guide_gs_close_a11y", fallback: "Chiudi Primi passi"))
            .accessibilityIdentifier("guide_primiPassi_close")
        }
        .padding(.leading, 14)
        .padding(.trailing, 4)
        .frame(height: 58)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(DS.fog, lineWidth: 1))
        .shadow(color: Color.black.opacity(0.18), radius: 12, y: 4)
        .contentShape(RoundedRectangle(cornerRadius: 20))
        .onTapGesture {
            haptic(.soft)
            withAnimation(reduceMotion ? .none : .spring(response: 0.35, dampingFraction: 0.85)) { isExpanded.wrappedValue = true }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("guide_primiPassi_card")
    }

    var body: some View {
        if style == .panel && !isExpanded.wrappedValue {
            compactBody
        } else {
            fullBody
        }
    }

    private var fullBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: DS.Space.s) {
                Text(
                    progress.isAllDone
                    ? GuideL10n.string("guide_gs_all_done", fallback: "Fatto, sei pronto!")
                    : GuideL10n.format(
                        "guide_gs_header_format",
                        fallback: "Primi passi · %lld di %lld",
                        Int64(progress.completedCount),
                        Int64(progress.totalCount)
                    )
                )
                .font(DS.Typo.sectionTitle)
                .foregroundStyle(DS.ink)
                .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: DS.Space.s)

                if style == .panel {
                    Button {
                        haptic(.soft)
                        withAnimation(reduceMotion ? .none : .spring(response: 0.35, dampingFraction: 0.85)) { isExpanded.wrappedValue.toggle() }
                    } label: {
                        Image(systemName: isExpanded.wrappedValue ? "chevron.down" : "chevron.up")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(DS.smoke)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isExpanded.wrappedValue
                        ? GuideL10n.string("guide_gs_collapse_a11y", fallback: "Riduci Primi passi")
                        : GuideL10n.string("guide_gs_expand_a11y", fallback: "Espandi Primi passi"))
                    .accessibilityIdentifier("guide_primiPassi_toggle")
                }
                if style == .settingsList {
                    Button {
                        haptic(.soft)
                        onRestart?()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(DS.smoke)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(GuideL10n.string("guide_gs_restart_a11y", fallback: "Riavvia Primi passi"))
                    .accessibilityIdentifier("guide_primiPassi_restart")
                } else {
                    Button {
                        haptic(.soft)
                        onDismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(DS.smoke)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(GuideL10n.string("guide_gs_close_a11y", fallback: "Chiudi Primi passi"))
                    .accessibilityIdentifier("guide_primiPassi_close")
                }
            }
            .padding(.top, -6)
            .padding(.trailing, -10)

            // Barra di avanzamento
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(DS.divider)
                    Capsule()
                        .fill(DS.accent)
                        .frame(width: max(0, geo.size.width * progress.fraction))
                        .animation(reduceMotion ? .none : .spring(response: 0.4, dampingFraction: 0.8), value: progress.fraction)
                }
            }
            .frame(height: 6)
            .accessibilityHidden(true)

            if style != .panel || isExpanded.wrappedValue {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(rows) { row in
                    HStack(alignment: .center, spacing: 10) {
                        Button {
                            haptic(.soft)
                            onToggle(row.id, !row.isDone)
                        } label: {
                            ZStack {
                                if row.isDone {
                                    Circle()
                                        .fill(DS.accent)
                                        .frame(width: 22, height: 22)
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(DS.onAccent)
                                } else {
                                    Circle()
                                        .strokeBorder(DS.fog, lineWidth: 1.5)
                                        .frame(width: 22, height: 22)
                                }
                            }
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("guide_primiPassi_check_\(row.id)")
                        .accessibilityLabel(GuideL10n.string(row.titleKey, fallback: row.titleFallback))
                        .accessibilityValue(row.isDone
                            ? GuideL10n.string("guide_done_a11y", fallback: "Completato")
                            : GuideL10n.string("guide_todo_a11y", fallback: "Da fare"))
                        .accessibilityAddTraits(.isButton)

                        Button {
                            haptic(.soft)
                            if style == .settingsList || row.isDone { onToggle(row.id, !row.isDone) } else { row.action() }
                        } label: {
                            Text(GuideL10n.string(row.titleKey, fallback: row.titleFallback))
                                .font(DS.Typo.secondary.weight(row.isDone ? .regular : .semibold))
                                .foregroundStyle(row.isDone ? DS.smoke : DS.ink)
                                .strikethrough(row.isDone, color: DS.smoke)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 5)
                                .frame(minHeight: 32)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("guide_primiPassi_row_\(row.id)")
                        .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                }
            }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(DS.fog, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(style == .settingsList ? 0 : (style == .panel ? 0.18 : 0.06)), radius: style == .panel ? 18 : 10, y: 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("guide_primiPassi_card")
    }
}
