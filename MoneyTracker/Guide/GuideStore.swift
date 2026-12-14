import Foundation
import Observation
import SwiftData
import SwiftUI
import UIKit

// MARK: - GuideStore (Central Observable State)

@MainActor
@Observable
final class GuideStore {
    static let shared = GuideStore()

    private let defaults: UserDefaults

    // MARK: Welcome
    private(set) var hasSeenWelcome: Bool
    var isPresentingWelcome: Bool = false

    // MARK: Tour
    private(set) var completedChapters: Set<GuideChapterID>
    var isShowingChapterPicker: Bool = false
    var activeChapter: GuideChapterID? = nil { didSet { if activeChapter != oldValue { shownStep = nil } } }
    var currentStepIndex: Int = 0
    var completedChapterSummary: GuideChapterID? = nil
    /// Tappa per cui la navigazione (cambio scheda, fogli, scorrimento) è già stata richiesta tutta:
    /// solo allora il riflettore cerca il suo elemento, senza inseguire posizioni provvisorie.
    private(set) var navigatedStepID: String? = nil
    /// Vero dal gesto di prova riuscito al cambio tappa: il riflettore si spegne subito.
    private(set) var isLeavingStep = false
    /// Vero nel breve intervallo fra l'ultima tappa e la schermata «Fatto»: il velo resta acceso.
    private(set) var isSummaryPending = false
    /// Vero se il giro ha acceso la modalità demo (così al termine riporta ai dati veri).
    var didEnableDemoForTour: Bool = false
    private var pickerTask: Task<Void, Never>? = nil
    private var summaryTask: Task<Void, Never>? = nil

    // MARK: Maps
    var activeMap: GuideMapID? = nil
    var highlightedMapPin: Int? = nil

    // MARK: Navigation commands driven by Tour / Maps / Tips
    var requestedTab: Int? = nil
    var requestedPlanningSegment: Int? = nil
    /// Pannello scorciatoie voluto dalla tappa (nil = chiuso); il nonce avvisa della richiesta.
    private(set) var requestedPanel: Int? = nil
    private(set) var requestedPanelNonce = 0
    var requestedOpenAddTransaction: Bool = false
    var requestedAddTxPreselectSplit: Bool = false
    var requestedOpenWhatIf: Bool = false
    var requestedEditFirstAccount: Bool = false
    var requestedPushHabits: Bool = false
    var requestedPushFirstSplitDetail: Bool = false
    var requestedSettingsSubroute: GuideSettingsSubroute? = nil
    var requestedOpenSettings: Bool = false
    var requestedDismissSheetsToken: Int = 0
    var requestedScrollAnchor: GuideAnchorID? = nil
    var requestedScrollNonce: Int = 0
    /// Contatore incrementato quando il tour prepara i dati demo (es. spesa scaduta per 1.2).
    var tourPreparationNonce: Int = 0

    /// Impostato dall'app SOLO quando esiste il contenitore demo separato (mai il reale): rigenera i dati demo.
    var demoResetHandler: (() -> Void)? = nil

    // MARK: Primi passi
    private(set) var isGettingStartedDismissed: Bool
    private(set) var hasTriedWhatIf: Bool
    /// Scelte manuali dell'utente sui Primi passi (S-91r): prevalgono sul calcolo automatico e restano finché
    /// l'utente non le cambia o riavvia i Primi passi.
    private(set) var gettingStartedOverrides: [String: Bool]
    var showGettingStartedCompletedBanner: Bool = false

    // MARK: Global context for Tips gate
    var openSheetCount: Int = 0
    /// Quante schermate Impostazioni sono presentate adesso (0 = nessuna).
    var settingsPresentedCount: Int = 0
    var paywallShownInSession: Bool = false

    // MARK: Tips Engine
    let tips: GuideTipEngine

    private enum Keys {
        static let welcomeSeen = "guide_welcome_seen"
        static let completedChapters = "guide_completed_chapters"
        static let gettingStartedDismissed = "guide_getting_started_dismissed"
        static let triedWhatIf = "guide_action_tried_whatif"
        static let gettingStartedOverrides = "guide_gs_manual_overrides"
    }

    init(
        defaults: UserDefaults = .standard,
        nowProvider: @escaping () -> Date = { Date() }
    ) {
        self.defaults = defaults
        self.hasSeenWelcome = defaults.bool(forKey: Keys.welcomeSeen)
        let savedRaw = defaults.stringArray(forKey: Keys.completedChapters) ?? []
        self.completedChapters = Set(savedRaw.compactMap(GuideChapterID.init(rawValue:)))
        self.isGettingStartedDismissed = defaults.bool(forKey: Keys.gettingStartedDismissed)
        self.hasTriedWhatIf = defaults.bool(forKey: Keys.triedWhatIf)
        self.gettingStartedOverrides = (defaults.dictionary(forKey: Keys.gettingStartedOverrides) as? [String: Bool]) ?? [:]
        self.tips = GuideTipEngine(defaults: defaults, nowProvider: nowProvider)
        installKeyboardTracking()
    }

    /// Bordo alto della tastiera (coordinate globali), `nil` se nascosta. Tracciato fin dall'avvio, così il giro sa
    /// che la tastiera è già aperta anche quando il foglio «Nuovo movimento» la apre prima che la bolla compaia (S-91r).
    private(set) var keyboardTopGlobal: CGFloat? = nil

    private func installKeyboardTracking() {
        NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillChangeFrameNotification, object: nil, queue: .main) { [weak self] note in
            let end = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue
            MainActor.assumeIsolated {
                guard let end else { return }
                guard let screenH = UIApplication.shared.foregroundSceneScreenBounds?.height else {
                    self?.keyboardTopGlobal = nil
                    return
                }
                self?.keyboardTopGlobal = end.minY < screenH - 1 ? end.minY : nil
            }
        }
        NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.keyboardTopGlobal = nil }
        }
    }

    // MARK: - Welcome

    var shouldShowInitialWelcome: Bool {
        if MoneyTrackerApp.isUITesting {
            return GuideFeatures.forcedWelcomeInUITesting && !hasSeenWelcome
        }
        return !hasSeenWelcome
    }

    func markWelcomeSeen() {
        hasSeenWelcome = true
        isPresentingWelcome = false
        defaults.set(true, forKey: Keys.welcomeSeen)
    }

    func replayWelcome() {
        isPresentingWelcome = true
    }

    // MARK: - Primi passi

    func markTriedWhatIf() {
        if !hasTriedWhatIf {
            hasTriedWhatIf = true
            defaults.set(true, forKey: Keys.triedWhatIf)
        }
        tips.recordAction(.openedWhatIf)
    }

    static let gettingStartedStepIDs = ["tour", "accounts", "expense", "planned", "whatif"]

    /// Applica le scelte manuali (spunta/de-spunta) al calcolo automatico dei Primi passi.
    func applyOverrides(_ p: GuideGettingStartedProgress) -> GuideGettingStartedProgress {
        let o = gettingStartedOverrides
        return GuideGettingStartedProgress(
            didCompleteBasicsTour: o["tour"] ?? p.didCompleteBasicsTour,
            hasAccount: o["accounts"] ?? p.hasAccount,
            hasExpense: o["expense"] ?? p.hasExpense,
            hasPlannedOrFixed: o["planned"] ?? p.hasPlannedOrFixed,
            hasTriedWhatIf: o["whatif"] ?? p.hasTriedWhatIf
        )
    }

    func setGettingStartedStep(_ id: String, done: Bool) {
        gettingStartedOverrides[id] = done
        defaults.set(gettingStartedOverrides, forKey: Keys.gettingStartedOverrides)
    }

    /// «Riavvia Primi passi»: tutte le voci da fare, la scheda torna in Home. Nessun dato dell'utente viene toccato.
    func restartGettingStarted() {
        for id in Self.gettingStartedStepIDs { gettingStartedOverrides[id] = false }
        defaults.set(gettingStartedOverrides, forKey: Keys.gettingStartedOverrides)
        showGettingStartedCompletedBanner = false
        reopenGettingStarted()
    }

    func dismissGettingStarted() {
        isGettingStartedDismissed = true
        defaults.set(true, forKey: Keys.gettingStartedDismissed)
    }

    func reopenGettingStarted() {
        isGettingStartedDismissed = false
        defaults.set(false, forKey: Keys.gettingStartedDismissed)
    }

    func shouldShowGettingStartedCard(progress: GuideGettingStartedProgress, isDemoMode: Bool) -> Bool {
        if GuideFeatures.forcedPrimiPassiInUITesting {
            return !isGettingStartedDismissed
        }
        if GuideFeatures.suppressAutomaticGuide { return false }
        if isDemoMode { return false }
        if isGettingStartedDismissed { return false }
        if progress.isAllDone && !showGettingStartedCompletedBanner { return false }
        return true
    }

    // MARK: - Current Tour Step

    var isTourActive: Bool {
        activeChapter != nil || isShowingChapterPicker || completedChapterSummary != nil
    }

    var currentChapterSteps: [GuideTourStep] {
        guard let activeChapter else { return [] }
        return GuideCatalog.steps(for: activeChapter)
    }

    var currentStep: GuideTourStep? {
        let steps = currentChapterSteps
        guard currentStepIndex >= 0, currentStepIndex < steps.count else { return nil }
        return steps[currentStepIndex]
    }

    // MARK: - Starting & Navigating the Guided Tour

    /// Apre la scelta capitolo accendendo la modalità demo se necessario.
    func openTourChapterPicker(demoModeEnabled: Bool, setDemoMode: (Bool) -> Void) {
        pickerTask?.cancel()
        summaryTask?.cancel()
        isSummaryPending = false
        activeMap = nil
        highlightedMapPin = nil
        completedChapterSummary = nil
        activeChapter = nil
        if !demoModeEnabled {
            didEnableDemoForTour = true
            setDemoMode(true)
        }
        requestedDismissSheetsToken &+= 1
        requestedOpenSettings = false
        requestedTab = 0
        pickerTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, self.activeChapter == nil, self.activeMap == nil else { return }
            self.isShowingChapterPicker = true
        }
    }

    /// Avvia direttamente un capitolo del giro guidato nella demo.
    func startChapter(_ chapter: GuideChapterID, demoModeEnabled: Bool, setDemoMode: (Bool) -> Void) {
        pickerTask?.cancel()
        summaryTask?.cancel()
        isSummaryPending = false
        activeMap = nil
        highlightedMapPin = nil
        isShowingChapterPicker = false
        completedChapterSummary = nil

        // S-91r: ogni capitolo parte da una demo completa e fresca.
        demoResetHandler?()
        if !demoModeEnabled {
            didEnableDemoForTour = true
            setDemoMode(true)
        }

        let steps = GuideCatalog.steps(for: chapter)
        guard !steps.isEmpty else { return }

        activeChapter = chapter
        currentStepIndex = 0
        tourPreparationNonce &+= 1
        navigateToCurrentStep()
    }

    /// Avanza alla tappa successiva (o conclude il capitolo mostrando la schermata «Fatto»).
    func advanceStep() {
        guard let chapter = activeChapter else { return }
        let steps = GuideCatalog.steps(for: chapter)
        if currentStepIndex + 1 < steps.count {
            currentStepIndex += 1
            navigateToCurrentStep()
        } else {
            finishChapter(chapter)
        }
    }

    /// Torna alla tappa precedente (S-91r): permette di rivedere senza chiudere e riaprire il giro.
    func previousStep() {
        guard activeChapter != nil, currentStepIndex > 0 else { return }
        currentStepIndex -= 1
        navigateToCurrentStep()
    }

    /// Con un gesto «prova» il tocco/scorrimento non deve far scorrere la schermata sotto il buco (S-91r).
    var locksUnderlyingScroll: Bool {
        activeChapter != nil && currentStep?.allowHoleInteraction == true
    }

    /// Salta la tappa se l'ancora non esiste nei dati attuali (sicurezza anti-crash).
    func skipMissingAnchorIfNeeded(stepID: String) {
        guard currentStep?.id == stepID else { return }
        advanceStep()
    }

    /// Notifica dal gesto reale sui dati demo: se corrisponde alla tappa attiva, avanza da solo.
    func handleInteractiveGesture(_ gesture: GuideTourGesture) {
        guard let step = currentStep, step.expectedGesture == gesture else { return }
        // Occhio (saldi nascosti): si può accendere/spegnere a piacere, si prosegue solo con «Avanti» (S-91r).
        if gesture == .tapEye { return }
        // Piccola pausa per far percepire il feedback del gesto reale prima di passare alla tappa successiva.
        let stepID = step.id
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(320))
            guard self.currentStep?.id == stepID else { return }
            self.advanceStep()
        }
        isLeavingStep = true
    }

    private func finishChapter(_ chapter: GuideChapterID) {
        pickerTask?.cancel()
        summaryTask?.cancel()
        isSummaryPending = false
        completedChapters.insert(chapter)
        defaults.set(completedChapters.map(\.rawValue).sorted(), forKey: Keys.completedChapters)
        activeChapter = nil
        currentStepIndex = 0
        clearNavigationRequests()
        requestedDismissSheetsToken &+= 1
        isSummaryPending = true
        summaryTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(260))
            guard !Task.isCancelled else { return }
            self.isSummaryPending = false
            guard self.activeChapter == nil, self.activeMap == nil else { return }
            self.completedChapterSummary = chapter
        }
    }

    /// Interrompe il giro a metà («Salta»): non segna il capitolo completato, chiude fogli e ripristina la demo se accesa dal giro.
    func cancelTour(setDemoMode: (Bool) -> Void) {
        pickerTask?.cancel()
        summaryTask?.cancel()
        isSummaryPending = false
        isShowingChapterPicker = false
        activeChapter = nil
        currentStepIndex = 0
        completedChapterSummary = nil
        clearNavigationRequests()
        requestedDismissSheetsToken &+= 1
        if didEnableDemoForTour {
            didEnableDemoForTour = false
            setDemoMode(false)
        }
        demoResetHandler?()
    }

    /// Chiamato da «Torna ai tuoi dati» a fine capitolo.
    func exitTourToUserData(setDemoMode: (Bool) -> Void) {
        pickerTask?.cancel()
        summaryTask?.cancel()
        isSummaryPending = false
        isShowingChapterPicker = false
        activeChapter = nil
        currentStepIndex = 0
        completedChapterSummary = nil
        clearNavigationRequests()
        requestedDismissSheetsToken &+= 1
        didEnableDemoForTour = false
        setDemoMode(false)
        demoResetHandler?()
    }

    // MARK: - Maps

    /// Il «?» lavora sempre sui dati veri: i pallini compaiono solo per ciò che c'è davvero.
    /// `sheetPresented`: il foglio della mappa è già aperto (non va chiuso, si perderebbe ciò che è scritto).
    func openMap(_ mapID: GuideMapID, sheetPresented: Bool = false) {
        pickerTask?.cancel()
        summaryTask?.cancel()
        isShowingChapterPicker = false
        activeChapter = nil
        completedChapterSummary = nil
        highlightedMapPin = nil
        activeMap = mapID
        applyMapNavigation(GuideCatalog.map(for: mapID), sheetPresented: sheetPresented)
    }

    func switchMap(to mapID: GuideMapID) {
        highlightedMapPin = nil
        let def = GuideCatalog.map(for: mapID)
        activeMap = mapID
        applyMapNavigation(def, sheetPresented: mapID.host == .addTransactionSheet)
    }

    func closeMap() {
        activeMap = nil
        highlightedMapPin = nil
        clearNavigationRequests()
    }

    private func applyMapNavigation(_ def: GuideMapDefinition, sheetPresented: Bool = false) {
        clearNavigationRequests()
        switch def.id.host {
        case .root:
            requestedDismissSheetsToken &+= 1
            if let tab = def.id.tab { requestedTab = tab }
            if def.id == .planning { requestedPlanningSegment = 0 }
        case .addTransactionSheet where sheetPresented:
            break
        case .addTransactionSheet:
            requestedDismissSheetsToken &+= 1
            requestedTab = 0
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(220))
                guard self.activeMap == def.id else { return }
                self.requestedOpenAddTransaction = true
                self.requestedAddTxPreselectSplit = false
                if let scroll = def.scrollTarget {
                    try? await Task.sleep(for: .milliseconds(380))
                    guard self.activeMap == def.id else { return }
                    self.requestScroll(to: scroll)
                }
            }
            return
        case .settingsSheet:
            // Impostazioni già aperta (dall'ingranaggio): la mappa si mostra lì, senza chiuderla e riaprirla.
            if settingsPresentedCount == 0 { requestedOpenSettings = true }
            requestedSettingsSubroute = nil
        default:
            break
        }
        if let scroll = def.scrollTarget {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(320))
                guard self.activeMap == def.id else { return }
                self.requestScroll(to: scroll)
            }
        }
    }

    // MARK: - Step navigation orchestration

    private func clearNavigationRequests() {
        requestedOpenAddTransaction = false
        requestedAddTxPreselectSplit = false
        requestedOpenWhatIf = false
        requestedEditFirstAccount = false
        requestedPushHabits = false
        requestedPushFirstSplitDetail = false
        requestedSettingsSubroute = nil
        requestedOpenSettings = false
    }

    private func requestPanel(_ panel: Int?) {
        requestedPanel = panel
        requestedPanelNonce &+= 1
    }

    func requestScroll(to anchor: GuideAnchorID) {
        requestedScrollAnchor = anchor
        requestedScrollNonce &+= 1
    }

    /// La tappa corrente resta sulla schermata della precedente: niente attese e riflettore che scivola.
    private(set) var staysOnPage = false
    private var shownStep: GuideTourStep?

    private static func samePage(_ a: GuideTourStep, _ b: GuideTourStep) -> Bool {
        func plain(_ step: GuideTourStep) -> Bool {
            step.host == .root && step.opensPanel == nil && !step.pushesHabits && !step.pushesFirstSplitDetail
        }
        return plain(a) && plain(b) && (b.tab == nil || a.tab == b.tab)
            && (b.planningSegment == nil || a.planningSegment == b.planningSegment)
    }

    private func navigateToCurrentStep() {
        guard let step = currentStep else { return }
        staysOnPage = shownStep.map { Self.samePage($0, step) } ?? false
        shownStep = step
        clearNavigationRequests()
        navigatedStepID = nil
        isLeavingStep = false

        if let tab = step.tab {
            requestedTab = tab
        }
        if let seg = step.planningSegment {
            requestedPlanningSegment = seg
        }

        let targetHost = step.host
        let stepID = step.id

        if targetHost == .root {
            requestedDismissSheetsToken &+= 1
            requestPanel(nil)
            if let panel = step.opensPanel {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(300))
                    guard self.currentStep?.id == stepID else { return }
                    self.requestPanel(panel)
                    self.navigatedStepID = stepID
                }
                return
            }
            if step.anchor == .tabBar {
                navigatedStepID = stepID
                return
            }
            if step.pushesHabits {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(260))
                    guard self.currentStep?.id == stepID else { return }
                    self.requestedPushHabits = true
                }
            } else if step.pushesFirstSplitDetail {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(260))
                    guard self.currentStep?.id == stepID else { return }
                    self.requestedPushFirstSplitDetail = true
                }
            }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(self.staysOnPage ? 40 : 300))
                guard self.currentStep?.id == stepID else { return }
                self.requestScroll(to: step.anchor)
                self.navigatedStepID = stepID
            }
        } else if step.opensAddTransaction {
            requestedDismissSheetsToken &+= 1
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(260))
                guard self.currentStep?.id == stepID else { return }
                self.requestedAddTxPreselectSplit = step.preselectsSplitInAddTx
                self.requestedOpenAddTransaction = true
                try? await Task.sleep(for: .milliseconds(420))
                guard self.currentStep?.id == stepID else { return }
                self.requestScroll(to: step.anchor)
                self.navigatedStepID = stepID
            }
        } else if step.opensWhatIf {
            requestedDismissSheetsToken &+= 1
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(260))
                guard self.currentStep?.id == stepID else { return }
                self.requestedOpenWhatIf = true
                self.navigatedStepID = stepID
            }
        } else if step.opensEditFirstAccount {
            requestedDismissSheetsToken &+= 1
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(260))
                guard self.currentStep?.id == stepID else { return }
                self.requestedEditFirstAccount = true
                try? await Task.sleep(for: .milliseconds(420))
                guard self.currentStep?.id == stepID else { return }
                self.requestScroll(to: step.anchor)
                self.navigatedStepID = stepID
            }
        } else if let subroute = step.settingsSubroute {
            requestedOpenSettings = true
            requestedSettingsSubroute = subroute
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(420))
                guard self.currentStep?.id == stepID else { return }
                self.requestScroll(to: step.anchor)
                self.navigatedStepID = stepID
            }
        } else {
            navigatedStepID = stepID
        }
    }

    // MARK: - Tip Context Builder

    func tipContext(isDemoMode: Bool, isPaywallOpen: Bool) -> GuideTipContext {
        GuideTipContext(
            isDemoMode: isDemoMode,
            isWelcomeVisible: shouldShowInitialWelcome || isPresentingWelcome,
            isTourActive: isTourActive,
            isMapActive: activeMap != nil,
            isPaywallOpen: isPaywallOpen,
            paywallShownInSession: paywallShownInSession,
            isModalSheetOpen: openSheetCount > 0,
            suppressForUITesting: GuideFeatures.suppressAutomaticGuide,
            forcedTipID: GuideFeatures.forcedTipIDInUITesting,
            walletEnabled: GuideFeatures.isWalletFeatureEnabled
        )
    }

    // MARK: - Demo Overdue Helper (Strictly Demo Container Only!)

    /// Assicura che il container DEMO abbia almeno una spesa pianificata scaduta per la tappa 1.2 («Da confermare»).
    /// Non tocca MAI i dati reali dell'utente (`demoModeEnabled` deve essere true).
    func ensureDemoOverdueExpenseIfNeeded(in context: ModelContext, isDemoMode: Bool) {
        guard isDemoMode else { return }
        let today = Calendar.current.startOfDay(for: Date())
        let all = (try? context.fetch(FetchDescriptor<Transaction>())) ?? []
        let delayRaw = UserDefaults.standard.string(forKey: OverdueConfirmDelay.appStorageKey) ?? OverdueConfirmDelay.nextDay.rawValue
        let delay = OverdueConfirmDelay.from(raw: delayRaw)
        let existing = OverduePlannedMovements.list(from: all, relativeTo: today, delay: delay)
        guard existing.isEmpty else { return }

        let accounts = (try? context.fetch(FetchDescriptor<Account>())) ?? []
        let account = accounts.first { !$0.isArchived }
        let pastDate: Date = {
            if delay == .endOfMonth {
                let startOfMonth = Calendar.current.dateInterval(of: .month, for: today)?.start ?? today
                return Calendar.current.date(byAdding: .day, value: -5, to: startOfMonth) ?? today
            }
            return Calendar.current.date(byAdding: .day, value: -3, to: today) ?? today
        }()
        let sampleName = GuideL10n.string("guide_demo_overdue_name", fallback: "Abbonamento palestra")
        let tx = Transaction(
            name: sampleName,
            amount: Decimal(string: "34.90") ?? 35,
            type: .uscita,
            category: "Abbonamenti",
            categoryIcon: DS.categoryIcon(for: "Abbonamenti"),
            date: pastDate,
            isDone: false,
            isFixed: true,
            account: account
        )
        context.insert(tx)
        context.safeSave()
    }
}
