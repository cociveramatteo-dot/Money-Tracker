import SwiftData
import SwiftUI

/// «Primi passi» come tendina dal basso (S-91r): si alza e si abbassa come la legenda delle Mappe,
/// ha la X per chiuderla e sparisce da sola quando tutte le voci sono spuntate.
struct GuidePrimiPassiPanel: View {
    let isDemoMode: Bool
    /// Senza «+» (Statistiche) la pillola chiusa arriva fino al margine destro.
    var hasFab: Bool = true
    let onStartTour: () -> Void
    let onAddAccount: () -> Void
    let onAddExpense: () -> Void
    let onOpenWhatIf: () -> Void

    @Query private var accounts: [Account]
    @Query private var transactions: [Transaction]
    @AppStorage("guidePrimiPassiPanelExpanded") private var isExpanded: Bool = false

    private var progress: GuideGettingStartedProgress {
        GuideStore.shared.applyOverrides(GuideGettingStartedProgress(
            didCompleteBasicsTour: GuideStore.shared.completedChapters.contains(.basics),
            hasAccount: accounts.contains { !$0.isArchived },
            hasExpense: transactions.contains { $0.transactionType == .uscita && !$0.isTransfer },
            hasPlannedOrFixed: transactions.contains { !$0.isDone || $0.isFixed || !$0.recurringFrequency.isEmpty || !$0.templateId.isEmpty },
            hasTriedWhatIf: GuideStore.shared.hasTriedWhatIf
        ))
    }

    var body: some View {
        let progress = progress
        Group {
            if GuideStore.shared.shouldShowGettingStartedCard(progress: progress, isDemoMode: isDemoMode) {
                GuideGettingStartedCard(
                    progress: progress,
                    style: .panel,
                    onToggle: { id, done in GuideStore.shared.setGettingStartedStep(id, done: done) },
                    isExpanded: $isExpanded,
                    onDismiss: {
                        withAnimation(.easeInOut(duration: 0.2)) { GuideStore.shared.dismissGettingStarted() }
                    },
                    onStartTour: onStartTour,
                    onAddAccount: onAddAccount,
                    onAddExpense: onAddExpense,
                    onAddPlanned: onAddExpense,
                    onOpenWhatIf: onOpenWhatIf
                )
                // Chiusa: pillola a sinistra del «+» (stessa altezza, stessi margini). Aperta: sopra la tab bar, copre il «+».
                .padding(.leading, isExpanded ? 12 : 22)
                .padding(.trailing, isExpanded ? 12 : (hasFab ? 22 + 58 + 22 : 22))
                .padding(.bottom, isExpanded ? FloatingTabBar.reservedHeight + 4 : 100)
                .animation(.spring(response: 0.35, dampingFraction: 0.85), value: isExpanded)
                .animation(.spring(response: 0.35, dampingFraction: 0.85), value: hasFab)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onChange(of: progress.isAllDone) { wasDone, isDone in
            // Tutte spuntate: la tendina saluta e scompare da sola.
            guard !wasDone, isDone, !isDemoMode, !GuideStore.shared.isGettingStartedDismissed else { return }
            GuideStore.shared.showGettingStartedCompletedBanner = true
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.8))
                withAnimation(.easeInOut(duration: 0.25)) {
                    GuideStore.shared.showGettingStartedCompletedBanner = false
                    GuideStore.shared.dismissGettingStarted()
                }
            }
        }
    }
}
