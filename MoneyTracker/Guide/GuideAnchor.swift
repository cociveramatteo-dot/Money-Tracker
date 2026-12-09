import Observation
import SwiftUI

// MARK: - GuideAnchorID

/// Identificatori univoci di tutte le ancore reali usate dal Giro guidato e dalle Mappe a pallini (S-91i).
enum GuideAnchorID: String, CaseIterable, Hashable, Sendable {
    // Home
    case homeWhatIfButton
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
    case planningHistoryButton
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
        padding: CGFloat
    ) {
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
    @State private var token = UUID()

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .global)
            } action: { newRect in
                guard newRect.width > 0.5, newRect.height > 0.5 else { return }
                GuideAnchorRegistry.shared.update(
                    id: id,
                    token: token,
                    globalRect: newRect,
                    cornerRadius: cornerRadius,
                    padding: padding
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
        padding: CGFloat = 6
    ) -> some View {
        modifier(GuideAnchorModifier(id: id, cornerRadius: cornerRadius, padding: padding))
    }
}

struct ConditionalGuideAnchor: ViewModifier {
    let enabled: Bool
    let id: GuideAnchorID
    var cornerRadius: CGFloat = 18
    var padding: CGFloat = 6

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content.guideAnchor(id, cornerRadius: cornerRadius, padding: padding)
        } else {
            content
        }
    }
}
