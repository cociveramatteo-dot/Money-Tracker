import Observation
import SwiftUI
import UIKit

// MARK: - GuideAnchorID

/// Identificatori univoci di tutte le ancore reali usate dal Giro guidato e dalle Mappe a pallini (S-91i).
enum GuideAnchorID: String, CaseIterable, Hashable, Sendable {
    // Home
    case homeEyeButton
    case homeSettingsButton
    case homeHeroCard
    case homeTrailChart
    case homeHeroCreditsBadge
    case homeAccountOrderButton
    case homeFixedSection
    case homeOverdueSection
    case homeRecentHeader
    case homeOpenCreditsCard
    case fabButton

    // Barra e pannello scorciatoie
    case tabBar
    case tabShortcutPanel

    // Movimenti
    case movementsSearchField
    case movementsTypeChips
    case movementsSecondaryChips
    case movementsAdvancedFilter
    case movementsFirstRow

    // Nuovo movimento
    case addTxAmountField
    case addTxNameAndAmountArea
    case addTxCategoryRow
    case addTxFixedToggle
    case addTxTypeNormal
    case addTxTypeRecurring
    case addTxTypeSplit
    case addTxSplitEditorArea
    case addTxDateRow
    case addTxNotesField
    case addTxSaveButton

    // E se…?
    case whatIfResultsCard

    // Pianifica
    case planningSegmentPicker
    case planningSortButton
    case planningHeroCard
    case planningFirstBudgetCard

    // Statistiche & Abitudini
    case statisticsPdfButton
    case statisticsRangeToggle
    case statisticsMonthBar
    case habitsFirstCard

    // Dettaglio credito
    case splitDetailRegisterPaymentRow

    // Conti & Modifica conto
    case accountsOrderButton
    case accountsHeroCard
    case accountsFirstRow
    case editAccountBalanceArea

    // Impostazioni & Automazioni
    case settingsCurrencyRow
    case settingsFaceIDRow
    case settingsAuditLogRow
    case settingsImportSection
    case settingsDemoToggle
    case settingsSiriRow
    case settingsWalletRow
    case settingsCacheSection
    case siriShortcutsCard
    case backTapPreviewCard
    case walletSettingsCard
}

// MARK: - Live Global Geometry Registry (traverses TabView, NavigationStack, List, Sheets)

struct GuideAnchorRecord: Equatable {
    let token: UUID
    let globalRect: CGRect
    let cornerRadius: CGFloat
    let padding: CGFloat
}

@MainActor
@Observable
final class GuideAnchorRegistry {
    static let shared = GuideAnchorRegistry()

    private(set) var records: [GuideAnchorID: GuideAnchorRecord] = [:]

    func update(
        id: GuideAnchorID,
        token: UUID,
        globalRect: CGRect,
        cornerRadius: CGFloat,
        padding: CGFloat,
        lockHorizontal: Bool = false
    ) {
        var globalRect = globalRect
        // Righe con gesto di scorrimento: il buco deve restare fermo mentre la riga si sposta (S-91r).
        if lockHorizontal {
            // Riquadro a tutta larghezza: la riga scorre dentro, il buco non si muove né si restringe.
            if let screenW = UIApplication.shared.foregroundSceneScreenBounds?.width {
                globalRect.origin.x = 12
                globalRect.size.width = max(100, screenW - 24)
            }
        }
        let q = CGRect(
            x: (globalRect.origin.x * 2).rounded() / 2,
            y: (globalRect.origin.y * 2).rounded() / 2,
            width: (globalRect.size.width * 2).rounded() / 2,
            height: (globalRect.size.height * 2).rounded() / 2
        )
        let record = GuideAnchorRecord(token: token, globalRect: q, cornerRadius: cornerRadius, padding: padding)
        if let existing = records[id],
           existing.globalRect == record.globalRect,
           existing.cornerRadius == record.cornerRadius,
           existing.padding == record.padding {
            return
        }
        records[id] = record
    }

    func remove(id: GuideAnchorID, token: UUID) {
        guard records[id]?.token == token else { return }
        records.removeValue(forKey: id)
    }
}

private struct GuideAnchorModifier: ViewModifier {
    let id: GuideAnchorID
    let cornerRadius: CGFloat
    let padding: CGFloat
    let lockHorizontal: Bool
    let trimTop: CGFloat
    @State private var token = UUID()

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .global)
            } action: { newRect in
                guard newRect.width > 0.5, newRect.height > 0.5 else { return }
                var rect = newRect
                if trimTop > 0, rect.height > trimTop + 20 {
                    rect.origin.y += trimTop
                    rect.size.height -= trimTop
                }
                GuideAnchorRegistry.shared.update(
                    id: id,
                    token: token,
                    globalRect: rect,
                    cornerRadius: cornerRadius,
                    padding: padding,
                    lockHorizontal: lockHorizontal
                )
            }
            .onDisappear {
                GuideAnchorRegistry.shared.remove(id: id, token: token)
            }
    }
}

extension View {
    /// Registra la geometria reale della vista (anche attraverso TabView, NavigationStack, List e sheet).
    func guideAnchor(
        _ id: GuideAnchorID,
        cornerRadius: CGFloat = 18,
        padding: CGFloat = 6,
        lockHorizontal: Bool = false,
        trimTop: CGFloat = 0
    ) -> some View {
        modifier(GuideAnchorModifier(id: id, cornerRadius: cornerRadius, padding: padding, lockHorizontal: lockHorizontal, trimTop: trimTop))
    }
}

struct ConditionalGuideAnchor: ViewModifier {
    let enabled: Bool
    let id: GuideAnchorID
    var cornerRadius: CGFloat = 18
    var padding: CGFloat = 6
    var lockHorizontal: Bool = false

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content.guideAnchor(id, cornerRadius: cornerRadius, padding: padding, lockHorizontal: lockHorizontal)
        } else {
            content
        }
    }
}


extension UIApplication {
    /// Schermo della scena in primo piano (ripiego: la prima scena). `nil` se non c'è nessuna scena.
    var foregroundSceneScreenBounds: CGRect? {
        let scenes = connectedScenes.compactMap { $0 as? UIWindowScene }
        return (scenes.first { $0.activationState == .foregroundActive } ?? scenes.first)?.screen.bounds
    }
}
