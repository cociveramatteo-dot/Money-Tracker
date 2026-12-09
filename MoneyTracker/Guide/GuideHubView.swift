import SwiftUI
import SwiftData

/// Centro «Guida» in Impostazioni → Automazioni → Guida (S-91i, tavola `Guida.png` pannello 2).
struct GuideHubView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("demoModeEnabled") private var demoModeEnabled = false
    @Query private var accounts: [Account]
    @Query private var transactions: [Transaction]

    var onCloseSettingsForAction: (() -> Void)? = nil

    @State private var tipsResetToastVisible = false
    @State private var showReplayWelcome = false

    private var guide: GuideStore { .shared }

    private var gettingStartedProgress: GuideGettingStartedProgress {
        guide.applyOverrides(GuideGettingStartedProgress(
            didCompleteBasicsTour: guide.completedChapters.contains(.basics),
            hasAccount: accounts.contains { !$0.isArchived },
            hasExpense: transactions.contains { $0.transactionType == .uscita && !$0.isTransfer },
            hasPlannedOrFixed: transactions.contains { !$0.isDone || $0.isFixed || !$0.recurringFrequency.isEmpty || !$0.templateId.isEmpty },
            hasTriedWhatIf: guide.hasTriedWhatIf
        ))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Card 1: Giro, Primi passi, Mappe, Automazioni, Gesti, Protezione, Prova
                VStack(spacing: 0) {
                    Button {
                        haptic(.soft)
                        onCloseSettingsForAction?()
                        guide.openTourChapterPicker(
                            demoModeEnabled: demoModeEnabled,
                            setDemoMode: { demoModeEnabled = $0 }
                        )
                    } label: {
                        guideRow(
                            icon: "book",
                            title: GuideL10n.string("guide_tour_title", fallback: "Giro guidato"),
                            subtitle: GuideL10n.format(
                                "guide_hub_tour_subtitle",
                                fallback: "%lld capitoli · %lld fatti",
                                Int64(GuideChapterID.allCases.count),
                                Int64(guide.completedChapters.count)
                            )
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("guide_hub_tour")

                    ThinDivider().padding(.leading, 62)

                    NavigationLink {
                        GuideGettingStartedDetailView(
                            progress: gettingStartedProgress,
                            onStartTour: {
                                onCloseSettingsForAction?()
                                guide.startChapter(.basics, demoModeEnabled: demoModeEnabled, setDemoMode: { demoModeEnabled = $0 })
                            },
                            onShowInHome: {
                                guide.reopenGettingStarted()
                                onCloseSettingsForAction?()
                            }
                        )
                    } label: {
                        guideRow(
                            icon: "checkmark.circle",
                            title: GuideL10n.string("guide_hub_gs_title", fallback: "Primi passi"),
                            subtitle: GuideL10n.format(
                                "guide_hub_gs_subtitle",
                                fallback: "%lld di %lld fatti",
                                Int64(gettingStartedProgress.completedCount),
                                Int64(gettingStartedProgress.totalCount)
                            )
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("guide_hub_primiPassi")

                    ThinDivider().padding(.leading, 62)

                    NavigationLink {
                        GuideMapsHubView(onOpenMap: { mapID in
                            if mapID.host == .settingsSheet {
                                dismiss()
                                Task { @MainActor in
                                    try? await Task.sleep(for: .milliseconds(240))
                                    guide.openMap(mapID)
                                }
                            } else {
                                onCloseSettingsForAction?()
                                Task { @MainActor in
                                    try? await Task.sleep(for: .milliseconds(260))
                                    guide.openMap(mapID)
                                }
                            }
                        })
                    } label: {
                        guideRow(
                            icon: "map",
                            title: GuideL10n.string("guide_hub_maps_title", fallback: "Mappe"),
                            subtitle: GuideL10n.string("guide_hub_maps_subtitle", fallback: "Tutte le zone spiegate in una schermata")
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("guide_hub_maps")

                    ThinDivider().padding(.leading, 62)

                    NavigationLink {
                        GuideQuickAddInfoView()
                    } label: {
                        guideRow(
                            icon: "mic",
                            title: GuideL10n.string("guide_hub_quick_title", fallback: "Registrare senza aprire l'app"),
                            subtitle: GuideL10n.string("guide_hub_quick_subtitle", fallback: "Siri, tocco sul retro")
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("guide_hub_quickAdd")

                    if GuideFeatures.isWalletFeatureEnabled {
                        ThinDivider().padding(.leading, 62)

                        NavigationLink {
                            AutomationPage("wallet_settings_title") {
                                Text("wallet_caption")
                                    .font(DS.Typo.caption)
                                    .foregroundStyle(DS.smoke)
                                BankSettingsSection()
                            }
                        } label: {
                            guideRow(
                                icon: "wallet.bifold",
                                title: GuideL10n.string("wallet_settings_title", fallback: "Pagamenti con il telefono"),
                                subtitle: GuideL10n.string("guide_hub_wallet_subtitle", fallback: "Wallet, bozze, carte collegate")
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("guide_hub_wallet")
                    }

                    ThinDivider().padding(.leading, 62)

                    NavigationLink {
                        GuideUsefulGesturesView()
                    } label: {
                        guideRow(
                            icon: "hand.draw",
                            title: GuideL10n.string("guide_hub_gestures_title", fallback: "Gesti utili"),
                            subtitle: GuideL10n.string("guide_hub_gestures_subtitle", fallback: "Scorri, tieni premuto, tocca")
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("guide_hub_gestures")

                    ThinDivider().padding(.leading, 62)

                    NavigationLink {
                        GuideE2EInfoView()
                    } label: {
                        guideRow(
                            icon: "lock.shield",
                            title: GuideL10n.string("guide_hub_e2e_title", fallback: "Protezione avanzata"),
                            subtitle: GuideL10n.string("guide_hub_e2e_subtitle", fallback: "Cos'è e perché conservare la frase")
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("guide_hub_e2e")

                    if GuideFeatures.isTrialPurchaseEnabled {
                        ThinDivider().padding(.leading, 62)

                        NavigationLink {
                            GuideTrialInfoView()
                        } label: {
                            guideRow(
                                icon: "arrow.down.circle",
                                title: GuideL10n.string("guide_hub_trial_title", fallback: "Prova e acquisto"),
                                subtitle: GuideL10n.string("guide_hub_trial_subtitle", fallback: "Cosa succede dopo 7 giorni")
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("guide_hub_trial")
                    }
                }
                .background(DS.surface, in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(DS.divider, lineWidth: 1))

                // Card 2: Rivedi il benvenuto & Rivedi i suggerimenti
                VStack(spacing: 0) {
                    Button {
                        haptic(.soft)
                        showReplayWelcome = true
                    } label: {
                        guideRow(
                            icon: "arrow.counterclockwise",
                            title: GuideL10n.string("guide_hub_replay_welcome_title", fallback: "Rivedi il benvenuto"),
                            subtitle: GuideL10n.string("guide_hub_replay_welcome_subtitle", fallback: "Le 4 schermate iniziali")
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("guide_hub_replayWelcome")

                    ThinDivider().padding(.leading, 62)

                    Button {
                        haptic(.success)
                        guide.tips.resetAllTips()
                        withAnimation(.easeInOut(duration: 0.2)) {
                            tipsResetToastVisible = true
                        }
                        Task { @MainActor in
                            try? await Task.sleep(for: .seconds(2.4))
                            withAnimation(.easeInOut(duration: 0.2)) {
                                tipsResetToastVisible = false
                            }
                        }
                    } label: {
                        guideRow(
                            icon: "lightbulb",
                            title: GuideL10n.string("guide_hub_reset_tips_title", fallback: "Rivedi i suggerimenti"),
                            subtitle: GuideL10n.string("guide_hub_reset_tips_subtitle", fallback: "Li riaccende tutti")
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("guide_hub_resetTips")
                }
                .background(DS.surface, in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(DS.divider, lineWidth: 1))

                Text(GuideL10n.string("guide_hub_footer_note", fallback: "Le voci su Wallet e acquisto compaiono solo quando quelle funzioni sono accese."))
                    .font(DS.Typo.caption)
                    .foregroundStyle(DS.smoke)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 36)
        }
        .background(DS.paper)
        .scrollIndicators(.hidden)
        .navigationTitle(GuideL10n.string("guide_title", fallback: "Guida"))
        .navigationBarTitleDisplayMode(.large)
        .fullScreenCover(isPresented: $showReplayWelcome) {
            WelcomeView(onFinish: {
                showReplayWelcome = false
                guide.markWelcomeSeen()
            })
        }
        .overlay(alignment: .bottom) {
            if tipsResetToastVisible {
                HStack(spacing: DS.Space.s) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(DS.heroAccent)
                    Text(GuideL10n.string("guide_tips_reset_toast", fallback: "Suggerimenti riattivati"))
                        .font(DS.Typo.secondary.weight(.medium))
                        .foregroundStyle(DS.heroText)
                }
                .padding(.horizontal, DS.Space.l)
                .padding(.vertical, DS.Space.m)
                .background(DS.hero, in: Capsule())
                .shadow(color: Color.black.opacity(0.18), radius: 10, y: 4)
                .padding(.bottom, DS.Space.l)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .accessibilityIdentifier("toast_tipsReset")
            }
        }
    }

    private func guideRow(icon: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(DS.accent)
                .frame(width: 36, height: 36)
                .background(DS.accentSoft, in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(DS.Typo.rowName.weight(.semibold))
                    .foregroundStyle(DS.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(subtitle)
                    .font(DS.Typo.caption)
                    .foregroundStyle(DS.smoke)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(DS.smoke)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(minHeight: 58)
        .contentShape(Rectangle())
    }
}

// MARK: - Gesti utili (Guida.png panel 3)

struct GuideUsefulGesturesView: View {
    private struct GestureItem: Identifiable {
        let id: String
        let icon: String
        let titleKey: String
        let titleFallback: String
        let bodyKey: String
        let bodyFallback: String
    }

    private let items: [GestureItem] = [
        GestureItem(
            id: "movements",
            icon: "hand.draw",
            titleKey: "guide_gestures_mov_title",
            titleFallback: "Movimenti e Conti",
            bodyKey: "guide_gestures_mov_body",
            bodyFallback: "Scorri a sinistra per eliminare, tocca per modificare."
        ),
        GestureItem(
            id: "accounts",
            icon: "hand.tap",
            titleKey: "guide_gestures_acc_title",
            titleFallback: "Conti",
            bodyKey: "guide_gestures_acc_body",
            bodyFallback: "Tieni premuto su un conto per archiviare o escludere dal totale."
        ),
        GestureItem(
            id: "overdue",
            icon: "checkmark",
            titleKey: "guide_gestures_overdue_title",
            titleFallback: "Da confermare",
            bodyKey: "guide_gestures_overdue_body",
            bodyFallback: "Tocca ✓ o scorri a sinistra per dire «pagata», oppure usa Rimanda."
        ),
        GestureItem(
            id: "home",
            icon: "eye",
            titleKey: "guide_gestures_home_title",
            titleFallback: "Home",
            bodyKey: "guide_gestures_home_body",
            bodyFallback: "Tocca l'occhio per nascondere gli importi, ± per «E se…?»."
        ),
        GestureItem(
            id: "splits",
            icon: "person.2",
            titleKey: "guide_gestures_splits_title",
            titleFallback: "Spese divise",
            bodyKey: "guide_gestures_splits_body",
            bodyFallback: "«Registra incasso» quando ti pagano, «Promemoria» per sollecitare."
        ),
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: item.icon)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(DS.accent)
                            .frame(width: 36, height: 36)
                            .background(DS.accentSoft, in: RoundedRectangle(cornerRadius: 12))
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(GuideL10n.string(item.titleKey, fallback: item.titleFallback))
                                .font(DS.Typo.rowName.weight(.bold))
                                .foregroundStyle(DS.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(GuideL10n.string(item.bodyKey, fallback: item.bodyFallback))
                                .font(DS.Typo.secondary)
                                .foregroundStyle(DS.smoke)
                                .lineSpacing(1.5)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(14)

                    if idx < items.count - 1 {
                        ThinDivider().padding(.leading, 62)
                    }
                }
            }
            .background(DS.surface, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(DS.divider, lineWidth: 1))
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 32)
        }
        .background(DS.paper)
        .scrollIndicators(.hidden)
        .navigationTitle(GuideL10n.string("guide_hub_gestures_title", fallback: "Gesti utili"))
        .navigationBarTitleDisplayMode(.large)
        .accessibilityIdentifier("guide_gestures_screen")
    }
}

// MARK: - Mappe Hub (tutti i 10 fogli mappa)

struct GuideMapsHubView: View {
    let onOpenMap: (GuideMapID) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(GuideL10n.string("guide_maps_hub_intro", fallback: "Scegli una schermata per vedere i pallini numerati sulle sue funzioni principali."))
                    .font(DS.Typo.secondary)
                    .foregroundStyle(DS.smoke)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)

                VStack(spacing: 0) {
                    ForEach(Array(GuideCatalog.allMaps.enumerated()), id: \.element.id) { idx, map in
                        Button {
                            haptic(.soft)
                            onOpenMap(map.id)
                        } label: {
                            HStack(spacing: 12) {
                                Text("\(map.pins.count)")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(DS.accent)
                                    .frame(width: 34, height: 34)
                                    .background(DS.accentSoft, in: Circle())
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(GuideL10n.string(map.titleKey, fallback: map.titleFallback))
                                        .font(DS.Typo.rowName.weight(.semibold))
                                        .foregroundStyle(DS.ink)
                                    Text(GuideL10n.string(map.subtitleKey, fallback: map.subtitleFallback))
                                        .font(DS.Typo.caption)
                                        .foregroundStyle(DS.smoke)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(DS.smoke)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .frame(minHeight: 56)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("guide_maps_row_\(map.id.rawValue)")

                        if idx < GuideCatalog.allMaps.count - 1 {
                            ThinDivider().padding(.leading, 60)
                        }
                    }
                }
                .background(DS.surface, in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(DS.divider, lineWidth: 1))
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 32)
        }
        .background(DS.paper)
        .scrollIndicators(.hidden)
        .navigationTitle(GuideL10n.string("guide_hub_maps_title", fallback: "Mappe"))
        .navigationBarTitleDisplayMode(.large)
    }
}

// MARK: - Primi passi detail (from Guida)

private struct GuideGettingStartedDetailView: View {
    let progress: GuideGettingStartedProgress
    let onStartTour: () -> Void
    let onShowInHome: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                GuideGettingStartedCard(
                    progress: GuideStore.shared.applyOverrides(progress),
                    style: .settingsList,
                    onToggle: { id, done in GuideStore.shared.setGettingStartedStep(id, done: done) },
                    onRestart: { GuideStore.shared.restartGettingStarted() },
                    onDismiss: {},
                    onStartTour: onStartTour,
                    onAddAccount: {},
                    onAddExpense: {},
                    onAddPlanned: {},
                    onOpenWhatIf: {}
                )

                if GuideStore.shared.isGettingStartedDismissed && !progress.isAllDone {
                    PrimaryButton(title: LocalizedStringKey("guide_gs_show_in_home")) {
                        onShowInHome()
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .background(DS.paper)
        .scrollIndicators(.hidden)
        .navigationTitle(GuideL10n.string("guide_hub_gs_title", fallback: "Primi passi"))
        .navigationBarTitleDisplayMode(.large)
    }
}

// MARK: - Registrare senza aprire l'app (links directly to Siri & Back Tap guides)

struct GuideQuickAddInfoView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(GuideL10n.string("guide_quick_intro", fallback: "Puoi registrare spese, entrate e controllare il saldo senza nemmeno aprire Bucktrail."))
                    .font(DS.Typo.secondary)
                    .foregroundStyle(DS.smoke)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)

                VStack(spacing: 0) {
                    NavigationLink {
                        SiriAutomationPage()
                    } label: {
                        quickRow(
                            icon: "mic",
                            title: GuideL10n.string("Siri", fallback: "Siri"),
                            subtitle: GuideL10n.string("automation_siri_subtitle", fallback: "Registra movimenti e chiedi il saldo con la voce")
                        )
                    }
                    .buttonStyle(.plain)

                    ThinDivider().padding(.leading, 62)

                    NavigationLink {
                        AutomationPage("automation_shortcut_title") {
                            SectionLabel(text: "automation_movement_title")
                            BackTapSetupGuide()
                        }
                    } label: {
                        quickRow(
                            icon: "bolt",
                            title: GuideL10n.string("automation_shortcut_title", fallback: "Comando rapido"),
                            subtitle: GuideL10n.string("automation_shortcut_subtitle", fallback: "Aggiungi una spesa con un gesto")
                        )
                    }
                    .buttonStyle(.plain)
                }
                .background(DS.surface, in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(DS.divider, lineWidth: 1))
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 32)
        }
        .background(DS.paper)
        .scrollIndicators(.hidden)
        .navigationTitle(GuideL10n.string("guide_hub_quick_title", fallback: "Registrare senza aprire l'app"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func quickRow(icon: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(DS.accent)
                .frame(width: 36, height: 36)
                .background(DS.accentSoft, in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(DS.Typo.rowName.weight(.semibold)).foregroundStyle(DS.ink)
                Text(subtitle).font(DS.Typo.caption).foregroundStyle(DS.smoke)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(DS.smoke)
        }
        .padding(14)
        .contentShape(Rectangle())
    }
}

// MARK: - Protezione avanzata info page

private struct GuideE2EInfoView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(GuideL10n.string("guide_e2e_what_title", fallback: "Come funziona"))
                        .font(DS.Typo.sectionTitle)
                        .foregroundStyle(DS.ink)
                    Text(GuideL10n.string("guide_e2e_what_body", fallback: "Con la Protezione avanzata i tuoi dati vengono cifrati sul dispositivo prima di raggiungere il cloud. Solo tu, con la tua frase segreta o la chiave di recupero, puoi leggerli."))
                        .font(DS.Typo.secondary)
                        .foregroundStyle(DS.smoke)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DS.surface, in: RoundedRectangle(cornerRadius: 18))

                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(DS.danger)
                    Text(GuideL10n.string("guide_e2e_warning", fallback: "Conserva la frase segreta e la chiave di recupero in un posto sicuro: se le perdi entrambe nessuno può recuperare i dati cifrati sul cloud."))
                        .font(DS.Typo.secondary)
                        .foregroundStyle(DS.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DS.dangerSoft, in: RoundedRectangle(cornerRadius: 16))
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .background(DS.paper)
        .scrollIndicators(.hidden)
        .navigationTitle(GuideL10n.string("guide_hub_e2e_title", fallback: "Protezione avanzata"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Prova e acquisto info page (solo se StoreConfig.isPaywallEnabled)

private struct GuideTrialInfoView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(GuideL10n.string("store_p1_title", fallback: "Prova Bucktrail gratis per 7 giorni"))
                        .font(DS.Typo.sectionTitle)
                        .foregroundStyle(DS.ink)
                    Text(GuideL10n.string("store_value_2", fallback: "Paghi una volta sola, niente abbonamento."))
                        .font(DS.Typo.rowName.weight(.semibold))
                        .foregroundStyle(DS.accent)
                    Text(GuideL10n.string("store_after_trial_disclosure", fallback: "Dopo 7 giorni potrai sempre vedere ed esportare i tuoi dati; per aggiungerli o modificarli serve l'acquisto."))
                        .font(DS.Typo.secondary)
                        .foregroundStyle(DS.smoke)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DS.surface, in: RoundedRectangle(cornerRadius: 18))
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .background(DS.paper)
        .scrollIndicators(.hidden)
        .navigationTitle(GuideL10n.string("guide_hub_trial_title", fallback: "Prova e acquisto"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
