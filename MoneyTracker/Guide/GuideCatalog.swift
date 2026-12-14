import Foundation
import SwiftUI

// MARK: - Feature gates

enum GuideFeatures {
    /// Wallet + ultime 4 cifre è attivo su iOS (S-93a).
    static var isWalletFeatureEnabled: Bool { true }

    /// Prova/acquisto segue lo switch centrale `StoreConfig.isPaywallEnabled`.
    static var isTrialPurchaseEnabled: Bool { StoreConfig.isPaywallEnabled }

    /// Argomenti di lancio per i test UI di S-91 senza impattare la suite esistente (`--uitesting`).
    static var isGuideEnabledInUITesting: Bool {
        let args = ProcessInfo.processInfo.arguments
        return args.contains("-S91Guide")
            || args.contains("-S91Welcome")
            || args.contains("-S91PrimiPassi")
            || args.contains("-S91ShowTip")
            || args.contains("-S91StartTour")
            || args.contains("-S91ShowMap")
            || args.contains("-S91OpenGuida")
    }

    static var forcedWelcomeInUITesting: Bool {
        ProcessInfo.processInfo.arguments.contains("-S91Welcome")
    }

    static var forcedPrimiPassiInUITesting: Bool {
        ProcessInfo.processInfo.arguments.contains("-S91PrimiPassi")
    }

    static var forcedTipIDInUITesting: GuideTipID? {
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: "-S91ShowTip"), idx + 1 < args.count else { return nil }
        return GuideTipID(rawValue: args[idx + 1])
    }

    static var forcedTourChapterInUITesting: GuideChapterID? {
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: "-S91StartTour"), idx + 1 < args.count else { return nil }
        return GuideChapterID(rawValue: args[idx + 1])
    }

    static var forcedMapInUITesting: GuideMapID? {
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: "-S91ShowMap"), idx + 1 < args.count else { return nil }
        return GuideMapID(rawValue: args[idx + 1])
    }

    static var forcedOpenGuidaInUITesting: Bool {
        ProcessInfo.processInfo.arguments.contains("-S91OpenGuida")
    }

    /// Suppresses automatic guide surfaces (welcome, Primi passi, tips) during unrelated UI tests.
    static var suppressAutomaticGuide: Bool {
        MoneyTrackerApp.isUITesting && !isGuideEnabledInUITesting
    }
}

// MARK: - Localization helper

enum GuideL10n {
    static func string(_ key: String, fallback: String) -> String {
        Bundle.main.localizedString(forKey: key, value: fallback, table: nil)
    }

    static func format(_ key: String, fallback: String, _ args: CVarArg...) -> String {
        let fmt = string(key, fallback: fallback)
        return String(format: fmt, locale: Locale.current, arguments: args)
    }
}

// MARK: - Tour Chapters & Steps Catalog

enum GuideChapterID: String, CaseIterable, Identifiable, Sendable {
    case basics
    case shortcuts
    case planning
    case splits
    case accounts
    case automations

    var id: String { rawValue }

    var number: Int {
        switch self {
        case .basics:      return 1
        case .shortcuts:   return 2
        case .planning:    return 3
        case .splits:      return 4
        case .accounts:    return 5
        case .automations: return 6
        }
    }

    var isRecommended: Bool { self == .basics }

    var titleKey: String { "guide_chapter_\(rawValue)_title" }
    var shortLabelKey: String { "guide_chapter_\(rawValue)_label" }
    var doneTitleKey: String { "guide_chapter_\(rawValue)_done_title" }
    var doneBodyKey: String { "guide_chapter_\(rawValue)_done_body" }

    var titleFallback: String {
        switch self {
        case .basics:      return "Le basi"
        case .shortcuts:   return "Barra e scorciatoie"
        case .planning:    return "Pianificare e prevedere"
        case .splits:      return "Spese divise"
        case .accounts:    return "Conti e dati"
        case .automations: return "Registrare senza aprire l'app"
        }
    }

    var shortLabelFallback: String {
        switch self {
        case .basics:      return "Capitolo 1 · Le basi"
        case .shortcuts:   return "Capitolo 2 · Scorciatoie"
        case .planning:    return "Capitolo 3 · Pianificare"
        case .splits:      return "Capitolo 4 · Spese divise"
        case .accounts:    return "Capitolo 5 · Conti e dati"
        case .automations: return "Capitolo 6 · Senza aprire l'app"
        }
    }

    var doneTitleFallback: String {
        switch self {
        case .basics:      return "Fatto: le basi"
        case .shortcuts:   return "Fatto: barra e scorciatoie"
        case .planning:    return "Fatto: pianificare e prevedere"
        case .splits:      return "Fatto: spese divise"
        case .accounts:    return "Fatto: conti e dati"
        case .automations: return "Fatto: senza aprire l'app"
        }
    }

    var doneBodyFallback: String {
        switch self {
        case .basics:      return "Ora sai leggere il sentiero, confermare, registrare e gestire le righe."
        case .shortcuts:   return "Ora sai che tenendo premuta un'icona trovi le azioni più usate di ogni scheda."
        case .planning:    return "Ora sai simulare spese con «E se…?», impostare budget e trovare le tue abitudini."
        case .splits:      return "Ora sai dividere una spesa, controllare i crediti e registrare gli incassi."
        case .accounts:    return "Ora sai rettificare un saldo, gestire i conti, nascondere gli importi ed esportare il PDF."
        case .automations: return "Ora sai usare Siri, il doppio tocco sul retro e Wallet per registrare in un attimo."
        }
    }

    var nextChapter: GuideChapterID? {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self), idx + 1 < all.count else { return nil }
        return all[idx + 1]
    }
}

enum GuideBubblePlacement: Sendable {
    case auto
    case above
    case below
}

enum GuideTourHost: Hashable, Sendable {
    case root
    case addTransactionSheet
    case whatIfSheet
    case editAccountSheet
    case settingsSheet
}

enum GuideTourGesture: String, Sendable {
    case confirmOverdue
    case swipeMovementLeft
    case swipeAccountLeft
    case tapWhatIf
    case tapOpenCredits
    case tapEye
}

enum GuideSettingsSubroute: Hashable, Sendable {
    case guideHub
    case quickAdd
    case siri
    case backTap
    case wallet
}

struct GuideTourStep: Identifiable, Equatable, Sendable {
    let id: String
    let chapter: GuideChapterID
    let host: GuideTourHost
    let tab: Int?
    let planningSegment: Int?
    let anchor: GuideAnchorID
    let titleKey: String
    let titleFallback: String
    let bodyKey: String
    let bodyFallback: String
    let gestureKey: String?
    let gestureFallback: String?
    let expectedGesture: GuideTourGesture?
    let preferredPlacement: GuideBubblePlacement
    let allowHoleInteraction: Bool
    let opensAddTransaction: Bool
    let preselectsSplitInAddTx: Bool
    let opensWhatIf: Bool
    let opensEditFirstAccount: Bool
    let pushesHabits: Bool
    let pushesFirstSplitDetail: Bool
    let settingsSubroute: GuideSettingsSubroute?
    let requiresWalletFeature: Bool
    /// Scheda di cui la tappa apre il pannello scorciatoie.
    let opensPanel: Int?

    init(
        id: String,
        chapter: GuideChapterID,
        host: GuideTourHost = .root,
        tab: Int? = nil,
        planningSegment: Int? = nil,
        anchor: GuideAnchorID,
        titleKey: String,
        titleFallback: String,
        bodyKey: String,
        bodyFallback: String,
        gestureKey: String? = nil,
        gestureFallback: String? = nil,
        expectedGesture: GuideTourGesture? = nil,
        preferredPlacement: GuideBubblePlacement = .auto,
        allowHoleInteraction: Bool = false,
        opensAddTransaction: Bool = false,
        preselectsSplitInAddTx: Bool = false,
        opensWhatIf: Bool = false,
        opensEditFirstAccount: Bool = false,
        pushesHabits: Bool = false,
        pushesFirstSplitDetail: Bool = false,
        settingsSubroute: GuideSettingsSubroute? = nil,
        requiresWalletFeature: Bool = false,
        opensPanel: Int? = nil
    ) {
        self.id = id
        self.chapter = chapter
        self.host = host
        self.tab = tab
        self.planningSegment = planningSegment
        self.anchor = anchor
        self.titleKey = titleKey
        self.titleFallback = titleFallback
        self.bodyKey = bodyKey
        self.bodyFallback = bodyFallback
        self.gestureKey = gestureKey
        self.gestureFallback = gestureFallback
        self.expectedGesture = expectedGesture
        self.preferredPlacement = preferredPlacement
        self.allowHoleInteraction = allowHoleInteraction
        self.opensAddTransaction = opensAddTransaction
        self.preselectsSplitInAddTx = preselectsSplitInAddTx
        self.opensWhatIf = opensWhatIf
        self.opensEditFirstAccount = opensEditFirstAccount
        self.pushesHabits = pushesHabits
        self.pushesFirstSplitDetail = pushesFirstSplitDetail
        self.settingsSubroute = settingsSubroute
        self.requiresWalletFeature = requiresWalletFeature
        self.opensPanel = opensPanel
    }
}

// MARK: - Maps Catalog (10 maps across 8 areas)

enum GuideMapID: String, CaseIterable, Identifiable, Sendable {
    case homeTop
    case homeScroll
    case movements
    case addTxTop
    case addTxOptions
    case planning
    case statistics
    case accounts
    case settingsPart1
    case settingsPart2

    var id: String { rawValue }

    var host: GuideTourHost {
        switch self {
        case .addTxTop, .addTxOptions:        return .addTransactionSheet
        case .settingsPart1, .settingsPart2:  return .settingsSheet
        default:                              return .root
        }
    }

    var tab: Int? {
        switch self {
        case .homeTop, .homeScroll: return 0
        case .movements:            return 1
        case .statistics:           return 2
        case .planning:             return 3
        case .accounts:             return 4
        default:                    return nil
        }
    }

    var siblingMap: GuideMapID? {
        switch self {
        case .homeTop:       return .homeScroll
        case .homeScroll:    return .homeTop
        case .addTxTop:      return .addTxOptions
        case .addTxOptions:  return .addTxTop
        case .settingsPart1: return .settingsPart2
        case .settingsPart2: return .settingsPart1
        default:             return nil
        }
    }

    var pageIndexInPair: Int? {
        switch self {
        case .homeTop, .addTxTop, .settingsPart1:      return 1
        case .homeScroll, .addTxOptions, .settingsPart2: return 2
        default: return nil
        }
    }
}

enum GuidePinPlacement: Sendable {
    case center
    case topTrailing
    case trailingCenter
    case leadingCenter
    case topLeading
    case bottomTrailing
    /// Sul bordo alto, a destra: per file di chip che scorrono e non hanno spazio libero dentro (S-91r).
    case edgeTopTrailing
}

struct GuideMapPin: Identifiable, Equatable, Sendable {
    let number: Int
    let anchor: GuideAnchorID
    let placement: GuidePinPlacement
    let titleKey: String
    let titleFallback: String
    let bodyKey: String
    let bodyFallback: String

    var id: Int { number }
}

struct GuideMapDefinition: Identifiable, Sendable {
    let id: GuideMapID
    let titleKey: String
    let titleFallback: String
    let subtitleKey: String
    let subtitleFallback: String
    let noteKey: String?
    let noteFallback: String?
    let scrollTarget: GuideAnchorID?
    let pins: [GuideMapPin]
}

// MARK: - Tips Catalog (12 contextual tips)

enum GuideTipID: String, CaseIterable, Identifiable, Sendable {
    case t01Sentiero   = "t01_sentiero"
    case t02WhatIf     = "t02_whatif"
    case t03Overdue    = "t03_overdue"
    case t04Movements  = "t04_movements"
    case t05Category   = "t05_category"
    case t06FutureDate = "t06_future_date"
    case t07Split      = "t07_split"
    case t08Reconcile  = "t08_reconcile"
    case t09Accounts   = "t09_accounts"
    case t10Habits     = "t10_habits"
    case t11QuickAdd   = "t11_quick_add"
    case t12Wallet     = "t12_wallet"

    var id: String { rawValue }
}

enum GuideTipScope: Sendable {
    case mainTab
    case addTransactionSheet
    case editAccountSheet
}

enum GuideTipAction: String, Sendable {
    case openedWhatIf
    case confirmedOverdue
    case interactedMovementRow
    case savedSplitExpense
    case adjustedAccountBalance
    case interactedAccountRow
    case openedHabits
    case openedQuickAddGuide
    case openedWalletGuide
}

struct GuideTipDefinition: Identifiable, Sendable {
    let id: GuideTipID
    let scope: GuideTipScope
    let titleKey: String
    let titleFallback: String
    let bodyKey: String
    let bodyFallback: String
    let ctaKey: String?
    let ctaFallback: String?
    let maxDisplays: Int
    let invalidatingAction: GuideTipAction?
    let pointsDownward: Bool
    let requiresWalletFeature: Bool

    init(
        id: GuideTipID,
        scope: GuideTipScope = .mainTab,
        titleKey: String,
        titleFallback: String,
        bodyKey: String,
        bodyFallback: String,
        ctaKey: String? = nil,
        ctaFallback: String? = nil,
        maxDisplays: Int = 2,
        invalidatingAction: GuideTipAction? = nil,
        pointsDownward: Bool = false,
        requiresWalletFeature: Bool = false
    ) {
        self.id = id
        self.scope = scope
        self.titleKey = titleKey
        self.titleFallback = titleFallback
        self.bodyKey = bodyKey
        self.bodyFallback = bodyFallback
        self.ctaKey = ctaKey
        self.ctaFallback = ctaFallback
        self.maxDisplays = maxDisplays
        self.invalidatingAction = invalidatingAction
        self.pointsDownward = pointsDownward
        self.requiresWalletFeature = requiresWalletFeature
    }
}

// MARK: - Unified GuideCatalog

enum GuideCatalog {

    // MARK: Tour Steps

    static func steps(for chapter: GuideChapterID, walletEnabled: Bool = GuideFeatures.isWalletFeatureEnabled) -> [GuideTourStep] {
        allTourSteps.filter { $0.chapter == chapter && (!$0.requiresWalletFeature || walletEnabled) }
    }

    static func activeTourSteps(walletEnabled: Bool = GuideFeatures.isWalletFeatureEnabled) -> [GuideTourStep] {
        allTourSteps.filter { !$0.requiresWalletFeature || walletEnabled }
    }

    static let allTourSteps: [GuideTourStep] = [
        // Capitolo 1 · Le basi (4)
        GuideTourStep(
            id: "1.1",
            chapter: .basics,
            host: .root,
            tab: 0,
            anchor: .homeHeroCard,
            titleKey: "guide_step_1_1_title",
            titleFallback: "Il sentiero",
            bodyKey: "guide_step_1_1_body",
            bodyFallback: "Verde: il saldo vero. Ambra: dove arrivi. Tocca il sentiero per il saldo di ogni giorno. Rosso: un conto va sotto zero.",
            preferredPlacement: .below
        ),
        GuideTourStep(
            id: "1.2",
            chapter: .basics,
            host: .root,
            tab: 0,
            anchor: .homeOverdueSection,
            titleKey: "guide_step_1_2_title",
            titleFallback: "Da confermare",
            bodyKey: "guide_step_1_2_body",
            bodyFallback: "Spese pianificate con la data passata. Pagata? Tocca ✓ o scorri a sinistra per confermarla.",
            gestureKey: "guide_step_1_2_gesture",
            gestureFallback: "Prova: tocca ✓ o scorri a sinistra",
            expectedGesture: .confirmOverdue,
            preferredPlacement: .below,
            allowHoleInteraction: true
        ),
        GuideTourStep(
            id: "1.3",
            chapter: .basics,
            host: .addTransactionSheet,
            tab: 0,
            anchor: .addTxNameAndAmountArea,
            titleKey: "guide_step_1_3_title",
            titleFallback: "Nome e importo",
            bodyKey: "guide_step_1_3_body",
            bodyFallback: "Scrivi nome e importo: la categoria la propone Bucktrail. Una data futura rende la spesa pianificata.",
            preferredPlacement: .below,
            allowHoleInteraction: true,
            opensAddTransaction: true
        ),
        GuideTourStep(
            id: "1.4",
            chapter: .basics,
            host: .root,
            tab: 1,
            anchor: .movementsFirstRow,
            titleKey: "guide_step_1_4_title",
            titleFallback: "Gesti sulle righe",
            bodyKey: "guide_step_1_4_body",
            bodyFallback: "Scorri a sinistra per eliminare, tocca una riga per modificarla.",
            gestureKey: "guide_step_1_4_gesture",
            gestureFallback: "Prova: scorri a sinistra",
            expectedGesture: .swipeMovementLeft,
            preferredPlacement: .below,
            allowHoleInteraction: true
        ),

        // Capitolo 2 · Barra e scorciatoie (6)
        GuideTourStep(
            id: "6.1",
            chapter: .shortcuts,
            host: .root,
            tab: 0,
            anchor: .tabBar,
            titleKey: "guide_step_k_1_title",
            titleFallback: "La barra",
            bodyKey: "guide_step_k_1_body",
            bodyFallback: "Solo icone: quella piena è la scheda in cui sei. Tieni premuta un'icona per un secondo e si aprono le sue scorciatoie.",
            preferredPlacement: .above
        ),
        GuideTourStep(
            id: "6.2",
            chapter: .shortcuts,
            host: .root,
            tab: 0,
            anchor: .tabShortcutPanel,
            titleKey: "guide_step_k_2_title",
            titleFallback: "Home",
            bodyKey: "guide_step_k_2_body",
            bodyFallback: "«E se…?» per provare una spesa, poi le spese e le entrate fisse del mese.",
            preferredPlacement: .above,
            opensPanel: 0
        ),
        GuideTourStep(
            id: "6.3",
            chapter: .shortcuts,
            host: .root,
            tab: 0,
            anchor: .tabShortcutPanel,
            titleKey: "guide_step_k_3_title",
            titleFallback: "Movimenti",
            bodyKey: "guide_step_k_3_body",
            bodyFallback: "Cerca un movimento, vai a quelli da confermare o a quelli da rimborsare.",
            preferredPlacement: .above,
            opensPanel: 1
        ),
        GuideTourStep(
            id: "6.4",
            chapter: .shortcuts,
            host: .root,
            tab: 0,
            anchor: .tabShortcutPanel,
            titleKey: "guide_step_k_4_title",
            titleFallback: "Il tuo calendario",
            bodyKey: "guide_step_k_4_body",
            bodyFallback: "Un quadratino verde per ogni giorno in cui hai aperto l'app. Tocca il contatore per la percentuale.",
            preferredPlacement: .above,
            opensPanel: 2
        ),
        GuideTourStep(
            id: "6.5",
            chapter: .shortcuts,
            host: .root,
            tab: 0,
            anchor: .tabShortcutPanel,
            titleKey: "guide_step_k_5_title",
            titleFallback: "Pianifica",
            bodyKey: "guide_step_k_5_body",
            bodyFallback: "Crea un budget o un obiettivo, e rivedi lo storico dei budget.",
            preferredPlacement: .above,
            opensPanel: 3
        ),
        GuideTourStep(
            id: "6.6",
            chapter: .shortcuts,
            host: .root,
            tab: 0,
            anchor: .tabShortcutPanel,
            titleKey: "guide_step_k_6_title",
            titleFallback: "Conti",
            bodyKey: "guide_step_k_6_body",
            bodyFallback: "Aggiungi un conto o sposta soldi da un conto all'altro.",
            preferredPlacement: .above,
            opensPanel: 4
        ),

        // Capitolo 3 · Pianificare e prevedere (4)
        GuideTourStep(
            id: "2.1",
            chapter: .planning,
            host: .root,
            tab: 0,
            anchor: .tabShortcutPanel,
            titleKey: "guide_step_2_1_title",
            titleFallback: "Prova una spesa",
            bodyKey: "guide_step_2_1_body",
            bodyFallback: "Ti chiedi se puoi permetterti una spesa? Tieni premuta la Home e tocca «E se?»: niente viene salvato.",
            expectedGesture: .tapWhatIf,
            preferredPlacement: .above,
            allowHoleInteraction: true,
            opensPanel: 0
        ),
        GuideTourStep(
            id: "2.2",
            chapter: .planning,
            host: .whatIfSheet,
            tab: 0,
            anchor: .whatIfResultsCard,
            titleKey: "guide_step_2_2_title",
            titleFallback: "Il saldo di domani",
            bodyKey: "guide_step_2_2_body",
            bodyFallback: "Guarda come cambia il saldo a fine mese con le tue ipotesi, per tutti i conti o per uno solo.",
            preferredPlacement: .above,
            opensWhatIf: true
        ),
        GuideTourStep(
            id: "2.3",
            chapter: .planning,
            host: .root,
            tab: 3,
            planningSegment: 0,
            anchor: .planningFirstBudgetCard,
            titleKey: "guide_step_2_3_title",
            titleFallback: "Un tetto per categoria",
            bodyKey: "guide_step_2_3_body",
            bodyFallback: "Ti avvisiamo all'80% e quando lo superi. Lo storico dei mesi è tra le scorciatoie di Pianifica.",
            preferredPlacement: .below
        ),
        GuideTourStep(
            id: "2.4",
            chapter: .planning,
            host: .root,
            tab: 2,
            anchor: .habitsFirstCard,
            titleKey: "guide_step_2_4_title",
            titleFallback: "Le tue abitudini",
            bodyKey: "guide_step_2_4_body",
            bodyFallback: "Le spese che ripeti spesso, trovate da sole, con quanto hai speso finora. Con i tuoi dati servono almeno 3 mesi.",
            preferredPlacement: .below,
            pushesHabits: true
        ),

        // Capitolo 3 · Spese divise (3)
        GuideTourStep(
            id: "3.1",
            chapter: .splits,
            host: .addTransactionSheet,
            tab: 0,
            anchor: .addTxSplitEditorArea,
            titleKey: "guide_step_3_1_title",
            titleFallback: "Dividi la spesa",
            bodyKey: "guide_step_3_1_body",
            bodyFallback: "Hai pagato per tutti? Scegli «Diviso con altri»: nel saldo resta solo la tua parte.",
            preferredPlacement: .below,
            opensAddTransaction: true,
            preselectsSplitInAddTx: true
        ),
        GuideTourStep(
            id: "3.2",
            chapter: .splits,
            host: .root,
            tab: 0,
            anchor: .homeOpenCreditsCard,
            titleKey: "guide_step_3_2_title",
            titleFallback: "Chi ti deve soldi",
            bodyKey: "guide_step_3_2_body",
            bodyFallback: "«Da recuperare» è il totale dei crediti. Aprilo per vedere chi ti deve quanto e mandare un promemoria.",
            expectedGesture: .tapOpenCredits,
            preferredPlacement: .above,
            allowHoleInteraction: true
        ),
        GuideTourStep(
            id: "3.3",
            chapter: .splits,
            host: .root,
            tab: 0,
            anchor: .splitDetailRegisterPaymentRow,
            titleKey: "guide_step_3_3_title",
            titleFallback: "Registra gli incassi",
            bodyKey: "guide_step_3_3_body",
            bodyFallback: "Quando ti ridanno i soldi, tocca «Registra incasso»: la barra si riempie fino a «Saldato».",
            preferredPlacement: .above,
            pushesFirstSplitDetail: true
        ),

        // Capitolo 4 · Conti e dati (4)
        GuideTourStep(
            id: "4.1",
            chapter: .accounts,
            host: .editAccountSheet,
            tab: 4,
            anchor: .editAccountBalanceArea,
            titleKey: "guide_step_4_1_title",
            titleFallback: "Il saldo non torna?",
            bodyKey: "guide_step_4_1_body",
            bodyFallback: "Scrivi il saldo vero: Bucktrail aggiunge la differenza da solo, senza toccare i movimenti.",
            preferredPlacement: .above,
            opensEditFirstAccount: true
        ),
        GuideTourStep(
            id: "4.2",
            chapter: .accounts,
            host: .root,
            tab: 4,
            anchor: .accountsFirstRow,
            titleKey: "guide_step_4_2_title",
            titleFallback: "Gesti sui conti",
            bodyKey: "guide_step_4_2_body",
            bodyFallback: "Qui come nei Movimenti: a sinistra elimini, tocca per modificare. Tieni premuto per archiviare o escludere dal totale.",
            gestureKey: "guide_step_4_2_gesture",
            gestureFallback: "Prova: scorri a sinistra",
            expectedGesture: .swipeAccountLeft,
            preferredPlacement: .below,
            allowHoleInteraction: true
        ),
        GuideTourStep(
            id: "4.3",
            chapter: .accounts,
            host: .root,
            tab: 0,
            anchor: .homeEyeButton,
            titleKey: "guide_step_4_3_title",
            titleFallback: "In pubblico?",
            bodyKey: "guide_step_4_3_body",
            bodyFallback: "Tocca l'occhio, o tieni premuto il saldo (in Conti il patrimonio): le cifre girano e diventano puntini.",
            expectedGesture: .tapEye,
            preferredPlacement: .below,
            allowHoleInteraction: true
        ),
        GuideTourStep(
            id: "4.4",
            chapter: .accounts,
            host: .root,
            tab: 2,
            anchor: .statisticsPdfButton,
            titleKey: "guide_step_4_4_title",
            titleFallback: "Mese per mese",
            bodyKey: "guide_step_4_4_body",
            bodyFallback: "Tocca una barra del grafico: «Per categoria» mostra quel mese. Il PDF si esporta da qui.",
            preferredPlacement: .below
        ),

        // Capitolo 5 · Registrare senza aprire l'app (3)
        GuideTourStep(
            id: "5.1",
            chapter: .automations,
            host: .settingsSheet,
            anchor: .siriShortcutsCard,
            titleKey: "guide_step_5_1_title",
            titleFallback: "Con la voce",
            bodyKey: "guide_step_5_1_body",
            bodyFallback: "Siri conosce già «aggiungi spesa» e «aggiungi entrata». Per il saldo tocca + e aggiungi il comando.",
            preferredPlacement: .below,
            settingsSubroute: .siri
        ),
        GuideTourStep(
            id: "5.2",
            chapter: .automations,
            host: .settingsSheet,
            anchor: .backTapPreviewCard,
            titleKey: "guide_step_5_2_title",
            titleFallback: "Doppio tocco sul retro",
            bodyKey: "guide_step_5_2_body",
            bodyFallback: "Imposta Tocco posteriore in Comandi rapidi: due tocchi sul telefono e si apre «Nuova spesa».",
            preferredPlacement: .below,
            settingsSubroute: .backTap
        ),
        GuideTourStep(
            id: "5.3",
            chapter: .automations,
            host: .settingsSheet,
            anchor: .walletSettingsCard,
            titleKey: "guide_step_5_3_title",
            titleFallback: "Pagamenti con il telefono",
            bodyKey: "guide_step_5_3_body",
            bodyFallback: "Collega Wallet: i pagamenti arrivano come bozze, col conto riconosciuto dal nome della carta. Tu confermi.",
            preferredPlacement: .below,
            settingsSubroute: .wallet,
            requiresWalletFeature: true
        ),
    ]

    // MARK: Maps (10 maps across 8 areas)

    static func map(for id: GuideMapID) -> GuideMapDefinition {
        if let found = allMaps.first(where: { $0.id == id }) {
            return found
        }
        return GuideMapDefinition(
            id: id,
            titleKey: "guide_map_home1_title",
            titleFallback: "Home",
            subtitleKey: "guide_map_home1_subtitle",
            subtitleFallback: "",
            noteKey: nil,
            noteFallback: nil,
            scrollTarget: nil,
            pins: []
        )
    }

    static let allMaps: [GuideMapDefinition] = [
        GuideMapDefinition(
            id: .homeTop,
            titleKey: "guide_map_home1_title",
            titleFallback: "Home",
            subtitleKey: "guide_map_home1_subtitle",
            subtitleFallback: "Le icone e le zone della Home",
            noteKey: "guide_map_home1_note",
            noteFallback: "Tocca una riga della legenda per evidenziare il suo pallino.",
            scrollTarget: .homeHeroCard,
            pins: [
                GuideMapPin(number: 1, anchor: .tabBar, placement: .topLeading, titleKey: "guide_map_tabbar_t", titleFallback: "Barra", bodyKey: "guide_map_tabbar_b", bodyFallback: "Tieni premuta un'icona per le scorciatoie"),
                GuideMapPin(number: 2, anchor: .homeEyeButton, placement: .topTrailing, titleKey: "guide_map_home1_p2_t", titleFallback: "Occhio", bodyKey: "guide_map_home1_p2_b", bodyFallback: "Nasconde gli importi, come tenere premuto il saldo"),
                GuideMapPin(number: 3, anchor: .homeSettingsButton, placement: .topTrailing, titleKey: "guide_map_home1_p3_t", titleFallback: "Ingranaggio", bodyKey: "guide_map_home1_p3_b", bodyFallback: "Impostazioni e Guida"),
                GuideMapPin(number: 4, anchor: .homeTrailChart, placement: .center, titleKey: "guide_map_home1_p4_t", titleFallback: "Sentiero", bodyKey: "guide_map_home1_p4_b", bodyFallback: "Tocca o scorri per il saldo atteso; rosso = un conto va sotto zero"),
                GuideMapPin(number: 5, anchor: .homeHeroCreditsBadge, placement: .topTrailing, titleKey: "guide_map_home1_p5_t", titleFallback: "Da recuperare", bodyKey: "guide_map_home1_p5_b", bodyFallback: "Quanto ti devono gli altri"),
                GuideMapPin(number: 6, anchor: .homeAccountOrderButton, placement: .topTrailing, titleKey: "guide_map_home1_p6_t", titleFallback: "Ordina conti", bodyKey: "guide_map_home1_p6_b", bodyFallback: "Scegli quali conti vedere in Home e in che ordine"),
                GuideMapPin(number: 7, anchor: .fabButton, placement: .topLeading, titleKey: "guide_map_home1_p7_t", titleFallback: "«+»", bodyKey: "guide_map_home1_p7_b", bodyFallback: "Spesa, entrata o trasferimento"),
            ]
        ),
        GuideMapDefinition(
            id: .homeScroll,
            titleKey: "guide_map_home2_title",
            titleFallback: "Home, più giù",
            subtitleKey: "guide_map_home2_subtitle",
            subtitleFallback: "Le sezioni sotto il sentiero",
            noteKey: "guide_map_home2_note",
            noteFallback: "Da confermare compare solo quando ci sono spese pianificate scadute: ha il suo passo nel giro.",
            scrollTarget: .homeOpenCreditsCard,
            pins: [
                GuideMapPin(number: 1, anchor: .homeFixedSection, placement: .topLeading, titleKey: "guide_map_home2_p1_t", titleFallback: "Fissi del mese", bodyKey: "guide_map_home2_p1_b", bodyFallback: "Spese ed entrate fisse del mese, calcolate dalle ricorrenze"),
                GuideMapPin(number: 2, anchor: .homeRecentHeader, placement: .trailingCenter, titleKey: "guide_map_home2_p2_t", titleFallback: "Ultimi movimenti", bodyKey: "guide_map_home2_p2_b", bodyFallback: "«Vedi tutti» apre la lista; la freccia chiude la sezione"),
                GuideMapPin(number: 3, anchor: .homeOpenCreditsCard, placement: .topTrailing, titleKey: "guide_map_home2_p3_t", titleFallback: "Da recuperare", bodyKey: "guide_map_home2_p3_b", bodyFallback: "Tocca per aprire i crediti, «Per persona» o un promemoria"),
            ]
        ),
        GuideMapDefinition(
            id: .movements,
            titleKey: "guide_map_mov_title",
            titleFallback: "Movimenti",
            subtitleKey: "guide_map_mov_subtitle",
            subtitleFallback: "Ricerca, filtri e lista",
            noteKey: "guide_map_mov_note",
            noteFallback: "Qui il giro insegna solo le righe; il resto sta nella mappa.",
            scrollTarget: .movementsSearchField,
            pins: [
                GuideMapPin(number: 1, anchor: .tabBar, placement: .topLeading, titleKey: "guide_map_tabbar_t", titleFallback: "Barra", bodyKey: "guide_map_tabbar_b", bodyFallback: "Tieni premuta un'icona per le scorciatoie"),
                GuideMapPin(number: 2, anchor: .movementsSearchField, placement: .trailingCenter, titleKey: "guide_map_mov_p1_t", titleFallback: "Cerca per nome", bodyKey: "guide_map_mov_p1_b", bodyFallback: "Trova per nome o categoria"),
                GuideMapPin(number: 3, anchor: .movementsTypeChips, placement: .edgeTopTrailing, titleKey: "guide_map_mov_p2_t", titleFallback: "Chip tipo", bodyKey: "guide_map_mov_p2_b", bodyFallback: "Fisse, Trasf., Uscite, Entrate, Ricorrenti; «Da rimborsare» compare con le spese divise"),
                GuideMapPin(number: 4, anchor: .movementsSecondaryChips, placement: .trailingCenter, titleKey: "guide_map_mov_p3_t", titleFallback: "Mese · Categoria · Ordina", bodyKey: "guide_map_mov_p3_b", bodyFallback: "Cambia periodo, filtra, ordina per data, importo o nome"),
                GuideMapPin(number: 5, anchor: .movementsAdvancedFilter, placement: .topTrailing, titleKey: "guide_map_mov_p4_t", titleFallback: "Filtri avanzati", bodyKey: "guide_map_mov_p4_b", bodyFallback: "Importo, conto e altro: il numero dice quanti sono attivi"),
                GuideMapPin(number: 6, anchor: .movementsFirstRow, placement: .topTrailing, titleKey: "guide_map_mov_p5_t", titleFallback: "Riga", bodyKey: "guide_map_mov_p5_b", bodyFallback: "Tocca per modificare, scorri a sinistra per eliminare"),
            ]
        ),
        GuideMapDefinition(
            id: .addTxTop,
            titleKey: "guide_map_new1_title",
            titleFallback: "Nuovo movimento",
            subtitleKey: "guide_map_new1_subtitle",
            subtitleFallback: "Importo, categoria, tipo",
            noteKey: "guide_map_new1_note",
            noteFallback: "Uscita/Entrata si cambia in alto. Il trasferimento tra conti ha il suo foglio dal menu «+».",
            scrollTarget: .addTxAmountField,
            pins: [
                GuideMapPin(number: 1, anchor: .addTxAmountField, placement: .trailingCenter, titleKey: "guide_map_new1_p1_t", titleFallback: "Importo", bodyKey: "guide_map_new1_p1_b", bodyFallback: "La tastiera si apre già qui"),
                GuideMapPin(number: 2, anchor: .addTxCategoryRow, placement: .trailingCenter, titleKey: "guide_map_new1_p2_t", titleFallback: "Categoria", bodyKey: "guide_map_new1_p2_b", bodyFallback: "Bucktrail propone l'ultima usata per quel nome"),
                GuideMapPin(number: 3, anchor: .addTxTypeNormal, placement: .topTrailing, titleKey: "guide_map_new1_p3_t", titleFallback: "Normale", bodyKey: "guide_map_new1_p3_b", bodyFallback: "Una spesa o entrata singola"),
                GuideMapPin(number: 4, anchor: .addTxTypeRecurring, placement: .topTrailing, titleKey: "guide_map_new1_p4_t", titleFallback: "Ricorrente", bodyKey: "guide_map_new1_p4_b", bodyFallback: "Si ripete ogni giorno, settimana, mese…"),
                GuideMapPin(number: 5, anchor: .addTxTypeSplit, placement: .topTrailing, titleKey: "guide_map_new1_p5_t", titleFallback: "Diviso con altri", bodyKey: "guide_map_new1_p5_b", bodyFallback: "Persone e quote; nel saldo resta la tua parte"),
            ]
        ),
        GuideMapDefinition(
            id: .addTxOptions,
            titleKey: "guide_map_new2_title",
            titleFallback: "Nuovo movimento, più giù",
            subtitleKey: "guide_map_new2_subtitle",
            subtitleFallback: "Opzioni, data, note",
            noteKey: "guide_map_new2_note",
            noteFallback: "«Già effettuato» (sotto Spesa fissa) toglie la spunta a una spesa pianificata non ancora fatta.",
            scrollTarget: .addTxSaveButton,
            pins: [
                GuideMapPin(number: 1, anchor: .addTxFixedToggle, placement: .trailingCenter, titleKey: "guide_map_new2_p1_t", titleFallback: "Spesa fissa", bodyKey: "guide_map_new2_p1_b", bodyFallback: "Compare in «Fissi del mese» in Home"),
                GuideMapPin(number: 2, anchor: .addTxDateRow, placement: .trailingCenter, titleKey: "guide_map_new2_p2_t", titleFallback: "Data", bodyKey: "guide_map_new2_p2_b", bodyFallback: "Una data futura rende il movimento pianificato"),
                GuideMapPin(number: 3, anchor: .addTxNotesField, placement: .trailingCenter, titleKey: "guide_map_new2_p3_t", titleFallback: "Note", bodyKey: "guide_map_new2_p3_b", bodyFallback: "Testo libero"),
                GuideMapPin(number: 4, anchor: .addTxSaveButton, placement: .topTrailing, titleKey: "guide_map_new2_p4_t", titleFallback: "Salva movimento", bodyKey: "guide_map_new2_p4_b", bodyFallback: "Chiude il foglio e aggiorna subito il sentiero"),
            ]
        ),
        GuideMapDefinition(
            id: .planning,
            titleKey: "guide_map_plan_title",
            titleFallback: "Pianifica",
            subtitleKey: "guide_map_plan_subtitle",
            subtitleFallback: "Budget e obiettivi",
            noteKey: "guide_map_plan_note",
            noteFallback: "Negli Obiettivi: il «+» a destra di ogni obiettivo aggiunge un versamento.",
            scrollTarget: .planningSegmentPicker,
            pins: [
                GuideMapPin(number: 1, anchor: .tabBar, placement: .topLeading, titleKey: "guide_map_tabbar_t", titleFallback: "Barra", bodyKey: "guide_map_tabbar_b", bodyFallback: "Tieni premuta un'icona per le scorciatoie"),
                GuideMapPin(number: 2, anchor: .planningSegmentPicker, placement: .topLeading, titleKey: "guide_map_plan_p1_t", titleFallback: "Budget / Obiettivi", bodyKey: "guide_map_plan_p1_b", bodyFallback: "Due pagine nella stessa schermata"),
                GuideMapPin(number: 3, anchor: .planningSortButton, placement: .topTrailing, titleKey: "guide_map_plan_p2_t", titleFallback: "Ordina", bodyKey: "guide_map_plan_p2_b", bodyFallback: "Ordina i budget"),
                GuideMapPin(number: 4, anchor: .planningHeroCard, placement: .topTrailing, titleKey: "guide_map_plan_p4_t", titleFallback: "Riepilogo", bodyKey: "guide_map_plan_p4_b", bodyFallback: "Quanto hai speso rispetto ai tetti, e quando scatta l'avviso"),
                GuideMapPin(number: 5, anchor: .planningFirstBudgetCard, placement: .topTrailing, titleKey: "guide_map_plan_p5_t", titleFallback: "Barra categoria", bodyKey: "guide_map_plan_p5_b", bodyFallback: "Verde ok, ambra vicino alla soglia, rossa sforata"),
            ]
        ),
        GuideMapDefinition(
            id: .statistics,
            titleKey: "guide_map_stats_title",
            titleFallback: "Statistiche",
            subtitleKey: "guide_map_stats_subtitle",
            subtitleFallback: "Mese, grafico, categorie",
            noteKey: "guide_map_stats_note",
            noteFallback: "«Per categoria» e «Abitudini» sono scorrendo più giù.",
            scrollTarget: .statisticsMonthBar,
            pins: [
                GuideMapPin(number: 1, anchor: .tabBar, placement: .topLeading, titleKey: "guide_map_tabbar_t", titleFallback: "Barra", bodyKey: "guide_map_tabbar_b", bodyFallback: "Tieni premuta un'icona per le scorciatoie"),
                GuideMapPin(number: 2, anchor: .statisticsPdfButton, placement: .topTrailing, titleKey: "guide_map_stats_p1_t", titleFallback: "PDF", bodyKey: "guide_map_stats_p1_b", bodyFallback: "Esporta il report del mese"),
                GuideMapPin(number: 3, anchor: .statisticsRangeToggle, placement: .topTrailing, titleKey: "guide_map_stats_p2_t", titleFallback: "6 mesi · 12 mesi", bodyKey: "guide_map_stats_p2_b", bodyFallback: "Cambia l'intervallo; tocca un mese per le sue categorie"),
                GuideMapPin(number: 4, anchor: .statisticsMonthBar, placement: .leadingCenter, titleKey: "guide_map_stats_p3_t", titleFallback: "Frecce mese", bodyKey: "guide_map_stats_p3_b", bodyFallback: "Il mese mostrato (sopra il grafico)"),
            ]
        ),
        GuideMapDefinition(
            id: .accounts,
            titleKey: "guide_map_acc_title",
            titleFallback: "Conti",
            subtitleKey: "guide_map_acc_subtitle",
            subtitleFallback: "Patrimonio e gesti",
            noteKey: "guide_map_acc_note",
            noteFallback: "Un conto «escluso dal totale» resta visibile ma non conta nel patrimonio.",
            scrollTarget: .accountsHeroCard,
            pins: [
                GuideMapPin(number: 1, anchor: .tabBar, placement: .topLeading, titleKey: "guide_map_tabbar_t", titleFallback: "Barra", bodyKey: "guide_map_tabbar_b", bodyFallback: "Tieni premuta un'icona per le scorciatoie"),
                GuideMapPin(number: 2, anchor: .accountsOrderButton, placement: .topTrailing, titleKey: "guide_map_acc_p1_t", titleFallback: "Ordina", bodyKey: "guide_map_acc_p1_b", bodyFallback: "Per categoria o lista piatta"),
                GuideMapPin(number: 3, anchor: .accountsHeroCard, placement: .topTrailing, titleKey: "guide_map_acc_p2_t", titleFallback: "Patrimonio", bodyKey: "guide_map_acc_p2_b", bodyFallback: "Tutti i conti insieme; tienilo premuto per nascondere gli importi"),
                GuideMapPin(number: 4, anchor: .accountsFirstRow, placement: .topTrailing, titleKey: "guide_map_acc_p3_t", titleFallback: "Riga conto", bodyKey: "guide_map_acc_p3_b", bodyFallback: "Sinistra = elimina, tocca = modifica, tieni premuto = archivia ed escludi"),
            ]
        ),
        GuideMapDefinition(
            id: .settingsPart1,
            titleKey: "guide_map_set1_title",
            titleFallback: "Impostazioni, prima parte",
            subtitleKey: "guide_map_set1_subtitle",
            subtitleFallback: "Preferenze e sicurezza",
            noteKey: "guide_map_set1_note",
            noteFallback: "Blocco con Face ID richiede un metodo di sblocco configurato sul dispositivo.",
            scrollTarget: .settingsCurrencyRow,
            pins: [
                GuideMapPin(number: 1, anchor: .settingsCurrencyRow, placement: .trailingCenter, titleKey: "guide_map_set1_p1_t", titleFallback: "Valuta, avvisi, spese fisse", bodyKey: "guide_map_set1_p1_b", bodyFallback: "Quando compaiono le spese fisse da confermare"),
                GuideMapPin(number: 2, anchor: .settingsFaceIDRow, placement: .trailingCenter, titleKey: "guide_map_set1_p2_t", titleFallback: "Blocco Face ID", bodyKey: "guide_map_set1_p2_b", bodyFallback: "Richiede Face ID all'apertura"),
                GuideMapPin(number: 3, anchor: .settingsAuditLogRow, placement: .trailingCenter, titleKey: "guide_map_set1_p3_t", titleFallback: "Cronologia modifiche", bodyKey: "guide_map_set1_p3_b", bodyFallback: "Ripristina movimenti eliminati o cambiati"),
            ]
        ),
        GuideMapDefinition(
            id: .settingsPart2,
            titleKey: "guide_map_set2_title",
            titleFallback: "Impostazioni, seconda parte",
            subtitleKey: "guide_map_set2_subtitle",
            subtitleFallback: "Dati, demo, automazioni e cache",
            noteKey: "guide_map_set2_note",
            noteFallback: "Esporta CSV/JSON è subito sopra «Importa».",
            scrollTarget: .settingsDemoToggle,
            pins: [
                GuideMapPin(number: 1, anchor: .settingsImportSection, placement: .trailingCenter, titleKey: "guide_map_set2_p1_t", titleFallback: "Importa dati", bodyKey: "guide_map_set2_p1_b", bodyFallback: "Da backup JSON o CSV, con anteprima prima di cambiare qualcosa"),
                GuideMapPin(number: 2, anchor: .settingsDemoToggle, placement: .trailingCenter, titleKey: "guide_map_set2_p2_t", titleFallback: "Modalità demo", bodyKey: "guide_map_set2_p2_b", bodyFallback: "Dati finti per mostrare l'app senza esporre i tuoi"),
                GuideMapPin(number: 3, anchor: .settingsSiriRow, placement: .trailingCenter, titleKey: "guide_map_set2_p3_t", titleFallback: "Siri", bodyKey: "guide_map_set2_p3_b", bodyFallback: "Registra e chiedi il saldo con la voce"),
                GuideMapPin(number: 4, anchor: .settingsWalletRow, placement: .trailingCenter, titleKey: "guide_map_set2_p4_t", titleFallback: "Pagamenti con il telefono", bodyKey: "guide_map_set2_p4_b", bodyFallback: "Bozze da Wallet, cassetta e carte collegate"),
                GuideMapPin(number: 5, anchor: .settingsCacheSection, placement: .trailingCenter, titleKey: "guide_map_set2_p5_t", titleFallback: "Cache", bodyKey: "guide_map_set2_p5_b", bodyFallback: "Libera file temporanei ed export senza toccare i tuoi dati"),
            ]
        ),
    ]

    // MARK: Tips (12)

    static func tip(for id: GuideTipID) -> GuideTipDefinition {
        if let found = allTips.first(where: { $0.id == id }) {
            return found
        }
        return GuideTipDefinition(
            id: id,
            scope: .mainTab,
            titleKey: "guide_tip_t01_title",
            titleFallback: "",
            bodyKey: "guide_tip_t01_body",
            bodyFallback: "Tocca il sentiero: vedi il saldo atteso giorno per giorno. Rosso vuol dire conto sotto zero.",
            maxDisplays: 1,
            invalidatingAction: .interactedMovementRow
        )
    }

    static let allTips: [GuideTipDefinition] = [
        GuideTipDefinition(
            id: .t01Sentiero,
            scope: .mainTab,
            titleKey: "guide_tip_t01_title",
            titleFallback: "Il sentiero",
            bodyKey: "guide_tip_t01_body",
            bodyFallback: "Tocca il sentiero: vedi il saldo atteso giorno per giorno. Rosso vuol dire conto sotto zero.",
            maxDisplays: 2
        ),
        GuideTipDefinition(
            id: .t02WhatIf,
            scope: .mainTab,
            titleKey: "guide_tip_t02_title",
            titleFallback: "Una spesa grossa in vista?",
            bodyKey: "guide_tip_t02_body",
            bodyFallback: "Tocca ± e guarda il saldo futuro, senza salvare.",
            maxDisplays: 2,
            invalidatingAction: .openedWhatIf
        ),
        GuideTipDefinition(
            id: .t03Overdue,
            scope: .mainTab,
            titleKey: "guide_tip_t03_title",
            titleFallback: "Già pagata?",
            bodyKey: "guide_tip_t03_body",
            bodyFallback: "Tocca ✓ o scorri a sinistra per confermarla.",
            maxDisplays: 2,
            invalidatingAction: .confirmedOverdue
        ),
        GuideTipDefinition(
            id: .t04Movements,
            scope: .mainTab,
            titleKey: "guide_tip_t04_title",
            titleFallback: "Righe",
            bodyKey: "guide_tip_t04_body",
            bodyFallback: "Scorri a sinistra per eliminare, tocca una riga per modificarla.",
            maxDisplays: 2,
            invalidatingAction: .interactedMovementRow
        ),
        GuideTipDefinition(
            id: .t05Category,
            scope: .addTransactionSheet,
            titleKey: "guide_tip_t05_title",
            titleFallback: "Categoria ricordata",
            bodyKey: "guide_tip_t05_body",
            bodyFallback: "Bucktrail ricorda la categoria di ogni nome: controlla e salva.",
            maxDisplays: 1
        ),
        GuideTipDefinition(
            id: .t06FutureDate,
            scope: .addTransactionSheet,
            titleKey: "guide_tip_t06_title",
            titleFallback: "Spesa pianificata",
            bodyKey: "guide_tip_t06_body",
            bodyFallback: "Con una data futura la confermi quando la paghi.",
            maxDisplays: 1
        ),
        GuideTipDefinition(
            id: .t07Split,
            scope: .addTransactionSheet,
            titleKey: "guide_tip_t07_title",
            titleFallback: "Hai pagato per altri?",
            bodyKey: "guide_tip_t07_body",
            bodyFallback: "Scegli «Diviso con altri»: il saldo resta vero e sai chi ti deve.",
            maxDisplays: 2,
            invalidatingAction: .savedSplitExpense
        ),
        GuideTipDefinition(
            id: .t08Reconcile,
            scope: .editAccountSheet,
            titleKey: "guide_tip_t08_title",
            titleFallback: "Il saldo non torna?",
            bodyKey: "guide_tip_t08_body",
            bodyFallback: "Scrivi quello vero: la differenza la aggiunge Bucktrail.",
            maxDisplays: 2,
            invalidatingAction: .adjustedAccountBalance
        ),
        GuideTipDefinition(
            id: .t09Accounts,
            scope: .mainTab,
            titleKey: "guide_tip_t09_title",
            titleFallback: "Gesti",
            bodyKey: "guide_tip_t09_body",
            bodyFallback: "Sinistra = elimina, tocca per modificare. Tieni premuto per archiviare.",
            maxDisplays: 2,
            invalidatingAction: .interactedAccountRow
        ),
        GuideTipDefinition(
            id: .t10Habits,
            scope: .mainTab,
            titleKey: "guide_tip_t10_title",
            titleFallback: "Abitudini trovate",
            bodyKey: "guide_tip_t10_body",
            bodyFallback: "Abbiamo trovato spese che ripeti spesso: guarda le tue abitudini.",
            maxDisplays: 2,
            invalidatingAction: .openedHabits,
            pointsDownward: true
        ),
        GuideTipDefinition(
            id: .t11QuickAdd,
            scope: .mainTab,
            titleKey: "guide_tip_t11_title",
            titleFallback: "Registri spesso?",
            bodyKey: "guide_tip_t11_body",
            bodyFallback: "Con Siri o un doppio tocco sul retro dell'iPhone fai prima.",
            ctaKey: "guide_tip_t11_cta",
            ctaFallback: "Mostrami come",
            maxDisplays: 2,
            invalidatingAction: .openedQuickAddGuide
        ),
        GuideTipDefinition(
            id: .t12Wallet,
            scope: .mainTab,
            titleKey: "guide_tip_t12_title",
            titleFallback: "Paghi col telefono?",
            bodyKey: "guide_tip_t12_body",
            bodyFallback: "Collega Wallet: i pagamenti arrivano da soli come bozze.",
            ctaKey: "guide_tip_t12_cta",
            ctaFallback: "Collega",
            maxDisplays: 1,
            invalidatingAction: .openedWalletGuide,
            requiresWalletFeature: true
        ),
    ]
}
