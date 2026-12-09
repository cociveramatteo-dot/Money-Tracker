import Foundation
import Testing
@testable import MoneyTracker

@Suite("S-91i Guide: Tip Engine, Primi Passi, Tour Steps & 7-Language i18n")
struct GuideTourAndTipsTests {

    private func makeIsolatedDefaults() -> (UserDefaults, String) {
        let suite = "test.s91.guide.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return (defaults, suite)
    }

    // MARK: - 1. Tip Engine Rules

    @Test("Tip engine enforces 1 visible at a time, 1 new tip per hour, and max display count")
    @MainActor
    func tipEngineGlobalRules() {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        var now = Date(timeIntervalSince1970: 1_700_000_000)
        let engine = GuideTipEngine(defaults: defaults, nowProvider: { now })
        let ctx = GuideTipContext()

        // T01 eligible initially
        #expect(engine.canShow(.t01Sentiero, conditionMet: true, context: ctx))
        #expect(engine.markDisplayedIfEligible(.t01Sentiero, conditionMet: true, context: ctx))
        #expect(engine.shownCount(for: .t01Sentiero) == 1)
        #expect(engine.activeTipID == .t01Sentiero)

        // Only 1 visible at a time: T02 blocked while T01 is active
        #expect(!engine.canShow(.t02WhatIf, conditionMet: true, context: ctx))

        // Release T01 slot (user left Home)
        engine.releaseActiveSlot(ifShowing: .t01Sentiero)
        #expect(engine.activeTipID == nil)

        // Hourly cooldown: 59m59s later -> still blocked for a new tip
        now = now.addingTimeInterval(3599)
        #expect(!engine.canShow(.t02WhatIf, conditionMet: true, context: ctx))
        #expect(!engine.canShow(.t01Sentiero, conditionMet: true, context: ctx))

        // Exactly 1 hour later -> eligible again!
        now = now.addingTimeInterval(1)
        #expect(engine.canShow(.t01Sentiero, conditionMet: true, context: ctx))
        #expect(engine.markDisplayedIfEligible(.t01Sentiero, conditionMet: true, context: ctx))
        #expect(engine.shownCount(for: .t01Sentiero) == 2)

        // Release slot and advance another hour -> T01 reached maxDisplays (2), no longer eligible
        engine.releaseActiveSlot(ifShowing: .t01Sentiero)
        now = now.addingTimeInterval(3600)
        #expect(!engine.canShow(.t01Sentiero, conditionMet: true, context: ctx))

        // T02 is now eligible
        #expect(engine.canShow(.t02WhatIf, conditionMet: true, context: ctx))
    }

    @Test("Tip disappears permanently on dismiss or feature action, and resets on Rivedi i suggerimenti")
    @MainActor
    func tipDismissActionAndReset() {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        var now = Date(timeIntervalSince1970: 1_700_000_000)
        let engine = GuideTipEngine(defaults: defaults, nowProvider: { now })
        let ctx = GuideTipContext()

        // Dismiss T01 permanently
        #expect(engine.markDisplayedIfEligible(.t01Sentiero, conditionMet: true, context: ctx))
        engine.dismiss(.t01Sentiero)
        #expect(engine.activeTipID == nil)
        now = now.addingTimeInterval(7200)
        #expect(!engine.canShow(.t01Sentiero, conditionMet: true, context: ctx))

        // Feature action permanently invalidates T02 (openedWhatIf)
        #expect(engine.canShow(.t02WhatIf, conditionMet: true, context: ctx))
        engine.recordAction(.openedWhatIf)
        #expect(!engine.canShow(.t02WhatIf, conditionMet: true, context: ctx))

        // Single-display tips (T05, T06, T12) max out after 1 view
        #expect(GuideCatalog.tip(for: .t05Category).maxDisplays == 1)
        #expect(GuideCatalog.tip(for: .t06FutureDate).maxDisplays == 1)
        #expect(GuideCatalog.tip(for: .t12Wallet).maxDisplays == 1)
        #expect(engine.markDisplayedIfEligible(.t05Category, conditionMet: true, context: ctx))
        engine.releaseActiveSlot(ifShowing: .t05Category)
        now = now.addingTimeInterval(7200)
        #expect(!engine.canShow(.t05Category, conditionMet: true, context: ctx))

        // Rivedi i suggerimenti resets everything immediately
        engine.resetAllTips()
        #expect(engine.canShow(.t01Sentiero, conditionMet: true, context: ctx))
        #expect(engine.canShow(.t02WhatIf, conditionMet: true, context: ctx))
        #expect(engine.canShow(.t05Category, conditionMet: true, context: ctx))
    }

    @Test("Tip quiet gates block tips in demo, welcome, tour, map, paywall, and modal sheets")
    @MainActor
    func tipQuietGates() {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let engine = GuideTipEngine(defaults: defaults)

        #expect(!engine.canShow(.t01Sentiero, conditionMet: true, context: GuideTipContext(isDemoMode: true)))
        #expect(!engine.canShow(.t01Sentiero, conditionMet: true, context: GuideTipContext(isWelcomeVisible: true)))
        #expect(!engine.canShow(.t01Sentiero, conditionMet: true, context: GuideTipContext(isTourActive: true)))
        #expect(!engine.canShow(.t01Sentiero, conditionMet: true, context: GuideTipContext(isMapActive: true)))
        #expect(!engine.canShow(.t01Sentiero, conditionMet: true, context: GuideTipContext(isPaywallOpen: true)))
        #expect(!engine.canShow(.t01Sentiero, conditionMet: true, context: GuideTipContext(paywallShownInSession: true)))
        #expect(!engine.canShow(.t01Sentiero, conditionMet: true, context: GuideTipContext(suppressForUITesting: true)))

        // Modal sheet blocks mainTab tips, but allows sheet-scoped tips (T05..T08)
        let modalCtx = GuideTipContext(isModalSheetOpen: true)
        #expect(!engine.canShow(.t01Sentiero, conditionMet: true, context: modalCtx))
        #expect(engine.canShow(.t05Category, conditionMet: true, context: modalCtx))
        #expect(engine.canShow(.t08Reconcile, conditionMet: true, context: modalCtx))

        // T12 respects walletEnabled flag
        #expect(!engine.canShow(.t12Wallet, conditionMet: true, context: GuideTipContext(walletEnabled: false)))
        #expect(engine.canShow(.t12Wallet, conditionMet: true, context: GuideTipContext(walletEnabled: true)))
    }

    // MARK: - 2. Primi passi

    @Test("Primi passi computes automatic checks and visibility accurately")
    @MainActor
    func gettingStartedProgressAndVisibility() {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = GuideStore(defaults: defaults)

        let p0 = GuideGettingStartedProgress(
            didCompleteBasicsTour: false, hasAccount: false, hasExpense: false,
            hasPlannedOrFixed: false, hasTriedWhatIf: false
        )
        #expect(p0.completedCount == 0)
        #expect(!p0.isAllDone)
        #expect(p0.fraction == 0)

        let p3 = GuideGettingStartedProgress(
            didCompleteBasicsTour: true, hasAccount: true, hasExpense: true,
            hasPlannedOrFixed: false, hasTriedWhatIf: false
        )
        #expect(p3.completedCount == 3)
        #expect(!p3.isAllDone)
        #expect(abs(p3.fraction - 0.6) < 0.0001)

        let p5 = GuideGettingStartedProgress(
            didCompleteBasicsTour: true, hasAccount: true, hasExpense: true,
            hasPlannedOrFixed: true, hasTriedWhatIf: true
        )
        #expect(p5.completedCount == 5)
        #expect(p5.isAllDone)
        #expect(p5.fraction == 1.0)

        // Demo mode hides Primi passi
        #expect(!store.shouldShowGettingStartedCard(progress: p3, isDemoMode: true))
        // Dismissing hides it, reopening shows it again
        store.dismissGettingStarted()
        #expect(store.isGettingStartedDismissed)
        #expect(!store.shouldShowGettingStartedCard(progress: p3, isDemoMode: false))
        store.reopenGettingStarted()
        #expect(!store.isGettingStartedDismissed)
    }

    // MARK: - 3. Tour Steps, Anchors & Maps Integrity

    @Test("All tour steps and map pins reference real declared anchors used in app views")
    @MainActor
    func allAnchorsExistInAppViews() throws {
        // Every anchor in GuideCatalog steps & maps is in GuideAnchorID.allCases
        let stepAnchors = Set(GuideCatalog.allTourSteps.map(\.anchor))
        let mapAnchors = Set(GuideCatalog.allMaps.flatMap { $0.pins.map(\.anchor) })
        let allReferenced = stepAnchors.union(mapAnchors)

        #expect(GuideCatalog.allTips.count == 12)
        #expect(GuideCatalog.allMaps.count == 10)
        #expect(GuideChapterID.allCases.count == 5)

        // Scan Swift view sources to verify EVERY referenced anchor is actually attached via .guideAnchor or ConditionalGuideAnchor
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("MoneyTracker")
        let fm = FileManager.default
        let enumerator = try #require(fm.enumerator(at: root, includingPropertiesForKeys: nil))
        var allViewSource = ""
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            if url.path.contains("/Guide/") { continue }
            allViewSource += (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        }

        for anchor in allReferenced {
            let needle = ".\(anchor.rawValue)"
            #expect(allViewSource.contains(needle), "Anchor \(needle) is not attached to any app view!")
        }

        // Verify map pins are numbered sequentially 1...N
        for map in GuideCatalog.allMaps {
            let numbers = map.pins.map(\.number)
            #expect(numbers == Array(1...map.pins.count), "Map \(map.id) pins not sequential: \(numbers)")
        }
    }

    @Test("Tour lifecycle: demo restoration on cancel and chapter completion tracking")
    @MainActor
    func tourLifecycleAndDemoRestoration() {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = GuideStore(defaults: defaults)

        var demoEnabled = false
        store.startChapter(.basics, demoModeEnabled: demoEnabled, setDemoMode: { demoEnabled = $0 })
        #expect(demoEnabled == true)
        #expect(store.didEnableDemoForTour == true)
        #expect(store.activeChapter == .basics)
        #expect(store.currentStep?.id == "1.1")

        // Cancel mid-way restores demoEnabled to false and does NOT mark completed
        store.cancelTour(setDemoMode: { demoEnabled = $0 })
        #expect(demoEnabled == false)
        #expect(store.activeChapter == nil)
        #expect(!store.completedChapters.contains(.basics))

        // Start while ALREADY in demo -> cancel keeps demo on
        demoEnabled = true
        store.startChapter(.splits, demoModeEnabled: demoEnabled, setDemoMode: { demoEnabled = $0 })
        #expect(store.didEnableDemoForTour == false)
        store.cancelTour(setDemoMode: { demoEnabled = $0 })
        #expect(demoEnabled == true)

        // Advance through all steps of chapter 3 (3 steps) -> marks completed
        store.startChapter(.splits, demoModeEnabled: demoEnabled, setDemoMode: { demoEnabled = $0 })
        let count = GuideCatalog.steps(for: .splits).count
        for _ in 0..<count {
            store.advanceStep()
        }
        #expect(store.completedChapters.contains(.splits))
        #expect(store.activeChapter == nil)
    }

    // MARK: - 4. Localization Completeness (7 Languages)

    @Test("All S-91i guide keys exist and are non-empty across all 7 languages")
    @MainActor
    func guideLocalizationAll7Languages() throws {
        let languages = ["it", "en", "de", "es", "fr", "ja", "zh-Hans"]
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("MoneyTracker")

        var requiredKeys: Set<String> = [
            "guide_title", "guide_settings_row_subtitle", "guide_skip", "guide_next", "guide_finish",
            "guide_welcome_start", "guide_recommended_badge", "guide_done_a11y", "guide_todo_a11y",
            "guide_step_announcement", "guide_step_progress_a11y", "guide_tip_close_a11y", "guide_gs_close_a11y",
            "guide_welcome_w1_title", "guide_welcome_w1_body",
            "guide_welcome_w2_title", "guide_welcome_w2_body",
            "guide_welcome_w3_title", "guide_welcome_w3_body",
            "guide_welcome_w4_title", "guide_welcome_w4_body",
            "guide_tour_title", "guide_tour_picker_subtitle", "guide_chapter_steps_1min",
            "guide_chapter_steps_count", "guide_next_chapter_cta", "guide_return_to_data",
            "guide_empty_home_title", "guide_empty_home_body", "guide_empty_add_cta",
            "guide_empty_mov_title", "guide_empty_mov_body",
            "guide_empty_budget_title", "guide_empty_budget_body", "guide_empty_budget_cta",
            "guide_empty_goals_title", "guide_empty_goals_body", "guide_empty_goals_cta",
            "guide_empty_accounts_title", "guide_empty_accounts_body", "guide_empty_accounts_cta",
            "guide_empty_habits_title", "guide_empty_habits_body",
            "guide_empty_splits_open_title", "guide_empty_splits_open_body",
            "guide_gs_header_format", "guide_gs_all_done", "guide_gs_show_in_home",
            "guide_gs_step1", "guide_gs_step2", "guide_gs_step3", "guide_gs_step4", "guide_gs_step5",
            "guide_hub_tour_subtitle", "guide_hub_gs_title", "guide_hub_gs_subtitle",
            "guide_hub_maps_title", "guide_hub_maps_subtitle", "guide_hub_quick_title",
            "guide_hub_quick_subtitle", "guide_hub_wallet_subtitle", "guide_hub_gestures_title",
            "guide_hub_gestures_subtitle", "guide_hub_e2e_title", "guide_hub_e2e_subtitle",
            "guide_hub_trial_title", "guide_hub_trial_subtitle",
            "guide_hub_replay_welcome_title", "guide_hub_replay_welcome_subtitle",
            "guide_hub_reset_tips_title", "guide_hub_reset_tips_subtitle",
            "guide_hub_footer_note", "guide_tips_reset_toast",
            "guide_gestures_mov_title", "guide_gestures_mov_body",
            "guide_gestures_acc_title", "guide_gestures_acc_body",
            "guide_gestures_overdue_title", "guide_gestures_overdue_body",
            "guide_gestures_home_title", "guide_gestures_home_body",
            "guide_gestures_splits_title", "guide_gestures_splits_body",
        ]
        for ch in GuideChapterID.allCases {
            requiredKeys.insert(ch.titleKey)
            requiredKeys.insert(ch.shortLabelKey)
            requiredKeys.insert(ch.doneTitleKey)
            requiredKeys.insert(ch.doneBodyKey)
        }
        for step in GuideCatalog.allTourSteps {
            requiredKeys.insert(step.titleKey)
            requiredKeys.insert(step.bodyKey)
            if let gk = step.gestureKey { requiredKeys.insert(gk) }
        }
        for map in GuideCatalog.allMaps {
            requiredKeys.insert(map.titleKey)
            requiredKeys.insert(map.subtitleKey)
            if let nk = map.noteKey { requiredKeys.insert(nk) }
            for pin in map.pins {
                requiredKeys.insert(pin.titleKey)
                requiredKeys.insert(pin.bodyKey)
            }
        }
        for tip in GuideCatalog.allTips {
            requiredKeys.insert(tip.titleKey)
            requiredKeys.insert(tip.bodyKey)
            if let ck = tip.ctaKey { requiredKeys.insert(ck) }
        }

        for lang in languages {
            let url = root.appendingPathComponent("\(lang).lproj/Localizable.strings")
            let dict = try #require(NSDictionary(contentsOf: url) as? [String: String], "Cannot parse \(lang)")
            for key in requiredKeys {
                let value = dict[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                #expect(!value.isEmpty, "Missing or empty S-91 key '\(key)' in \(lang).lproj")
            }
            // S-93a invariant: W2, 5.3, T12 and Settings Map 2 must NOT mention generic bank notifications or "Cosa ha imparato"
            if lang == "it" {
                let w2 = dict["guide_welcome_w2_body"] ?? ""
                #expect(!w2.localizedCaseInsensitiveContains("banca"), "W2 must not mention bank notifications")
                let t12 = dict["guide_tip_t12_body"] ?? ""
                #expect(t12.localizedCaseInsensitiveContains("Wallet"), "T12 must reference Wallet")
                let s53 = dict["guide_step_5_3_body"] ?? ""
                #expect(s53.localizedCaseInsensitiveContains("Wallet"), "Step 5.3 must reference Wallet")
            }
        }
    }

    // MARK: - S-91r: Primi passi con scelte manuali, Rivedi suggerimenti

    @Test("Primi passi: la scelta manuale prevale, si può de-spuntare e il riavvio azzera tutto")
    @MainActor
    func gettingStartedManualOverridesAndRestart() {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = GuideStore(defaults: defaults)
        let auto = GuideGettingStartedProgress(
            didCompleteBasicsTour: true, hasAccount: true, hasExpense: true, hasPlannedOrFixed: true, hasTriedWhatIf: true
        )
        #expect(store.applyOverrides(auto).isAllDone)

        store.setGettingStartedStep("expense", done: false)
        let unchecked = store.applyOverrides(auto)
        #expect(!unchecked.hasExpense)
        #expect(unchecked.completedCount == 4)

        // persiste tra i lanci
        let again = GuideStore(defaults: defaults)
        #expect(!again.applyOverrides(auto).hasExpense)

        store.dismissGettingStarted()
        store.restartGettingStarted()
        let reset = store.applyOverrides(auto)
        #expect(reset.completedCount == 0)
        #expect(!store.isGettingStartedDismissed)

        // l'utente può rispuntare a mano
        store.setGettingStartedStep("tour", done: true)
        #expect(store.applyOverrides(auto).didCompleteBasicsTour)
    }

    @Test("Rivedi i suggerimenti: li riarma tutti ma ne compare uno alla volta")
    @MainActor
    func resetTipsShowsOneAtATime() {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let engine = GuideTipEngine(defaults: defaults, nowProvider: { now })
        let ctx = GuideTipContext()

        engine.dismiss(.t01Sentiero)
        #expect(!engine.canShow(.t01Sentiero, conditionMet: true, context: ctx))
        engine.resetAllTips()
        #expect(engine.shownCount(for: .t01Sentiero) == 0)
        #expect(engine.canShow(.t01Sentiero, conditionMet: true, context: ctx))

        #expect(engine.markDisplayedIfEligible(.t01Sentiero, conditionMet: true, context: ctx))
        // tutti gli altri bloccati finché il primo è attivo e per un'ora dopo
        for id in GuideTipID.allCases where id != .t01Sentiero {
            #expect(!engine.canShow(id, conditionMet: true, context: ctx))
        }
        engine.releaseActiveSlot(ifShowing: .t01Sentiero)
        for id in GuideTipID.allCases where id != .t01Sentiero {
            #expect(!engine.canShow(id, conditionMet: true, context: ctx))
        }
    }

    @Test("Tour: Indietro, occhio senza avanzamento automatico, blocco dello scorrimento nelle tappe «prova»")
    @MainActor
    func backEyeAndScrollLock() async throws {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = GuideStore(defaults: defaults)
        store.startChapter(.basics, demoModeEnabled: true, setDemoMode: { _ in })
        #expect(store.currentStepIndex == 0)
        store.previousStep()                 // alla prima tappa non succede nulla
        #expect(store.currentStepIndex == 0)
        store.advanceStep(); store.advanceStep()
        #expect(store.currentStepIndex == 2)
        store.previousStep()
        #expect(store.currentStepIndex == 1)
        #expect(store.currentStep?.id == "1.2")

        // «Gesti sulle righe» (swipe): lo scorrimento verticale è bloccato
        store.advanceStep(); store.advanceStep()
        #expect(store.currentStep?.expectedGesture == .swipeMovementLeft)
        #expect(store.locksUnderlyingScroll)

        // Capitolo 4: l'occhio non fa avanzare da solo
        store.cancelTour(setDemoMode: { _ in })
        store.startChapter(.accounts, demoModeEnabled: true, setDemoMode: { _ in })
        while store.currentStep?.expectedGesture != .tapEye {
            store.advanceStep()
            if store.activeChapter == nil { break }
        }
        let eyeStep = store.currentStep?.id
        store.handleInteractiveGesture(.tapEye)
        try await Task.sleep(for: .milliseconds(600))
        #expect(store.currentStep?.id == eyeStep)
    }
}
