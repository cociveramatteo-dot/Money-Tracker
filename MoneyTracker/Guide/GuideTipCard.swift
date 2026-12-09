import SwiftUI

/// Riquadro suggerimento inline (S-91i, tavole `Tip1..3.png`).
/// Vive nel flusso della pagina (la pagina scorre sotto, nessuna sovrapposizione con tab bar o FAB).
struct GuideTipCard: View {
    let tip: GuideTipDefinition
    var onDismiss: () -> Void
    var onCTA: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topTrailing) {
                HStack(alignment: .top, spacing: 11) {
                    Image(systemName: "lightbulb")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(DS.accent)
                        .frame(width: 30, height: 30)
                        .background(DS.accentSoft, in: RoundedRectangle(cornerRadius: 10))
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(GuideL10n.string(tip.titleKey, fallback: tip.titleFallback))
                            .font(DS.Typo.rowName.weight(.bold))
                            .foregroundStyle(DS.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.trailing, 32)

                        Text(GuideL10n.string(tip.bodyKey, fallback: tip.bodyFallback))
                            .font(DS.Typo.secondary)
                            .foregroundStyle(DS.smoke)
                            .lineSpacing(1.5)
                            .fixedSize(horizontal: false, vertical: true)

                        if let ctaKey = tip.ctaKey, let ctaFallback = tip.ctaFallback, let onCTA {
                            Button {
                                haptic(.soft)
                                onCTA()
                            } label: {
                                Text(GuideL10n.string(ctaKey, fallback: ctaFallback))
                                    .font(DS.Typo.secondary.weight(.semibold))
                                    .foregroundStyle(DS.onAccent)
                                    .padding(.horizontal, 14)
                                    .frame(minHeight: 34)
                                    .background(DS.accent, in: RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 8)
                            .accessibilityIdentifier("guide_tip_cta_\(tip.id.rawValue)")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 12)
                .padding(.leading, 14)
                .padding(.trailing, 14)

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
                .accessibilityLabel(GuideL10n.string("guide_tip_close_a11y", fallback: "Chiudi suggerimento"))
                .accessibilityIdentifier("guide_tip_close_\(tip.id.rawValue)")
            }
            .background(DS.surface, in: RoundedRectangle(cornerRadius: 18))
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(DS.fog, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.08), radius: 10, y: 4)

            if tip.pointsDownward {
                GuideDownPointer()
                    .fill(DS.surface)
                    .frame(width: 16, height: 8)
                    .overlay {
                        GuideDownPointer()
                            .stroke(DS.fog, lineWidth: 1)
                    }
                    .offset(y: -1)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("guide_tip_\(tip.id.rawValue)")
    }
}

private struct GuideDownPointer: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return p
    }
}

/// Wrapper intelligente collegato a `GuideStore.shared.tips`:
/// mostra la card solo se le condizioni + regole globali sono soddisfatte, registra la visualizzazione
/// una sola volta alla comparsa e libera lo slot all'uscita.
struct GuideInlineTipSlot: View {
    let id: GuideTipID
    let condition: Bool
    var onCTA: (() -> Void)? = nil

    @AppStorage("demoModeEnabled") private var demoModeEnabled = false
    private var guide: GuideStore { .shared }

    private var context: GuideTipContext {
        guide.tipContext(
            isDemoMode: demoModeEnabled,
            isPaywallOpen: EntitlementStore.shared.presentedPaywallContext != nil
        )
    }

    var body: some View {
        // Un solo suggerimento alla volta (S-91r): una scheda compare solo se è quella ATTIVA; la prenotazione
        // dello slot avviene in `reserveSlot()`, così più slot sulla stessa schermata non appaiono insieme.
        let isActive = (context.forcedTipID != nil || guide.tips.activeTipID == id)
            && guide.tips.canShow(id, conditionMet: condition, context: context)
        VStack(spacing: 0) {
            if isActive {
                let def = GuideCatalog.tip(for: id)
                GuideTipCard(
                    tip: def,
                    onDismiss: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            guide.tips.dismiss(id)
                        }
                    },
                    onCTA: onCTA.map { action in
                        {
                            if let invalidating = def.invalidatingAction {
                                guide.tips.recordAction(invalidating)
                            } else {
                                guide.tips.dismiss(id)
                            }
                            action()
                        }
                    }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }
            Color.clear.frame(height: 0)
        }
        .onAppear { reserveSlot() }
        .onChange(of: condition) { _, _ in reserveSlot() }
        .onChange(of: guide.tips.revision) { _, _ in reserveSlot() }
        .onDisappear { guide.tips.releaseActiveSlot(ifShowing: id) }
    }

    private func reserveSlot() {
        guard guide.tips.activeTipID == nil else { return }
        guide.tips.markDisplayedIfEligible(id, conditionMet: condition, context: context)
    }
}
