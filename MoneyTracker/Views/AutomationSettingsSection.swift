import SwiftUI

struct AutomationSettingsSection: View {
    var onCloseSettingsForAction: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.m) {
            SectionLabel(text: "automation_title")

            VStack(spacing: 0) {
                NavigationLink {
                    SiriAutomationPage()
                } label: {
                    AutomationRow(icon: "mic", title: "Siri", subtitle: "automation_siri_subtitle", showsChevron: true)
                }
                .accessibilityIdentifier("btn_automationSiri")
                .guideAnchor(.settingsSiriRow, cornerRadius: 12, padding: 2)

                ThinDivider()
                NavigationLink {
                    GuideHubView(onCloseSettingsForAction: onCloseSettingsForAction)
                } label: {
                    AutomationRow(icon: "book", title: "guide_title", subtitle: "guide_settings_row_subtitle", showsChevron: true)
                }
                .accessibilityIdentifier("btn_openGuide")

                ThinDivider()
                NavigationLink {
                    AutomationPage(BankFeatureFlags.genericNotificationsEnabled ? "automation_bank_title" : "wallet_settings_title") {
                        Text(BankFeatureFlags.genericNotificationsEnabled ? "bank_notif_beta_caption" : "wallet_caption")
                            .font(DS.Typo.caption)
                            .foregroundStyle(DS.smoke)
                        BankSettingsSection()
                    }
                } label: {
                    AutomationRow(
                        icon: BankFeatureFlags.genericNotificationsEnabled ? "bell" : "wallet.bifold",
                        title: BankFeatureFlags.genericNotificationsEnabled ? "automation_bank_title" : "wallet_settings_title",
                        subtitle: BankFeatureFlags.genericNotificationsEnabled ? "automation_bank_subtitle" : "wallet_settings_subtitle",
                        showsChevron: true
                    )
                }
                .accessibilityIdentifier("btn_siriBankAutomation")
                .guideAnchor(.settingsWalletRow, cornerRadius: 12, padding: 2)

                if BankFeatureFlags.memoryPanelEnabled {
                    ThinDivider()
                    NavigationLink {
                        MemorySettingsView()
                    } label: {
                        AutomationRow(icon: "brain", title: "memory_panel_title", subtitle: "memory_panel_subtitle", showsChevron: true)
                    }
                    .accessibilityIdentifier("memory_open")
                }

                ThinDivider()
                NavigationLink {
                    AutomationPage("automation_shortcut_title") {
                        SectionLabel(text: "automation_movement_title")
                        BackTapSetupGuide()
                    }
                } label: {
                    AutomationRow(icon: "bolt", title: "automation_shortcut_title", subtitle: "automation_shortcut_subtitle", showsChevron: true)
                }
                .accessibilityIdentifier("btn_siriOpenShortcuts")
            }
            .padding(.horizontal, DS.Space.m)
            .background(DS.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(DS.divider, lineWidth: 1))
            .buttonStyle(.plain)
        }
    }
}

struct SiriAutomationPage: View {
    var body: some View {
        AutomationPage("automation_siri_title") {
            Text("automation_siri_setup")
                .font(DS.Typo.secondary)
                .foregroundStyle(DS.smoke)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 0) {
                AutomationRow(icon: "minus.circle.fill", title: "siri_shortcut_add_expense", subtitle: "siri_phrase_add_expense")
                ThinDivider()
                AutomationRow(icon: "plus.circle.fill", title: "siri_shortcut_add_income", subtitle: "siri_phrase_add_income")
                ThinDivider()
                HStack(spacing: DS.Space.xs) {
                    AutomationRow(icon: "creditcard.fill", title: "siri_shortcut_balance", subtitle: "siri_phrase_balance")
                    AutomationLink("automation_add_in_shortcuts", url: AutomationLinks.balance, compact: true)
                        .accessibilityIdentifier("btn_siriAddBalanceShortcut")
                }
            }
            .padding(.horizontal, DS.Space.m)
            .background(DS.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(DS.divider, lineWidth: 1))
            .guideAnchor(.siriShortcutsCard, cornerRadius: 16, padding: 6)
        }
    }
}

private struct AutomationRow: View {
    let icon: String
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    var showsChevron = false

    var body: some View {
        HStack(spacing: DS.Space.m) {
            Image(systemName: icon)
                .font(DS.Typo.rowName.weight(.semibold))
                .foregroundStyle(DS.accent)
                .frame(minWidth: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(DS.Typo.rowName).foregroundStyle(DS.ink)
                Text(subtitle)
                    .font(DS.Typo.caption)
                    .foregroundStyle(DS.smoke)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(DS.Typo.caption.weight(.semibold))
                    .foregroundStyle(DS.smoke)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, DS.Space.s)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct AutomationPage<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let title: LocalizedStringKey
    @ViewBuilder let content: Content

    init(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Space.m) {
                if dynamicTypeSize.isAccessibilitySize {
                    Text(title)
                        .font(DS.Typo.sectionTitle)
                        .foregroundStyle(DS.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("automationPageTitle")
                }
                content
            }
            .padding(DS.Layout.margin)
            .frame(maxWidth: 580)
            .frame(maxWidth: .infinity)
        }
        .background(DS.paper)
        .navigationTitle(dynamicTypeSize.isAccessibilitySize ? Text(verbatim: "") : Text(title))
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct AutomationCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.m) {
            content
        }
        .padding(DS.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(DS.divider, lineWidth: 1))
    }
}

struct AutomationStep<Actions: View>: View {
    let number: Int
    let text: LocalizedStringKey
    let image: String?
    let actions: Actions
    @State private var showsImage = false

    init(_ number: Int, _ text: LocalizedStringKey, image: String? = nil, @ViewBuilder actions: () -> Actions) {
        self.number = number
        self.text = text
        self.image = image
        self.actions = actions()
    }

    var body: some View {
        AutomationCard {
            HStack(alignment: .top, spacing: DS.Space.s) {
                Text(number.formatted())
                    .font(DS.Typo.caption.weight(.bold))
                    .foregroundStyle(DS.onAccent)
                    .padding(6)
                    .frame(minWidth: 26, minHeight: 26)
                    .background(DS.accent, in: Circle())
                Text(text)
                    .font(DS.Typo.rowName)
                    .foregroundStyle(DS.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            if let image {
                Button {
                    showsImage = true
                } label: {
                    AutomationPhonePreview(image: image)
                        .frame(maxWidth: 154)
                        .frame(maxWidth: .infinity)
                        .modifier(ConditionalGuideAnchor(
                            enabled: number == 1 && image == "automation-movement",
                            id: .backTapPreviewCard,
                            cornerRadius: 24,
                            padding: 5
                        ))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("automation_enlarge_image"))
                .accessibilityHint(Text(text))
                .accessibilityIdentifier("automationPreview_\(image)")
                .sheet(isPresented: $showsImage) {
                    AutomationPreviewSheet(image: image, caption: text)
                }
            }
            actions
        }
    }
}

extension AutomationStep where Actions == EmptyView {
    init(_ number: Int, _ text: LocalizedStringKey, image: String? = nil) {
        self.init(number, text, image: image) { EmptyView() }
    }
}

private struct AutomationPhonePreview: View {
    let image: String
    private let bezel = Color(lightHex: 0x111312, darkHex: 0x080A09)
    private let rim = Color(lightHex: 0x777D79, darkHex: 0x5C665F)

    var body: some View {
        Image(image)
            .resizable()
            .scaledToFit()
            .clipShape(RoundedRectangle(cornerRadius: 19))
            .padding(5)
            .background(bezel, in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(rim, lineWidth: 1))
            .accessibilityHidden(true)
    }
}

private struct AutomationPreviewSheet: View {
    let image: String
    let caption: LocalizedStringKey
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            AutomationPage("automation_preview_title") {
                Text(caption)
                    .font(DS.Typo.secondary)
                    .foregroundStyle(DS.ink)
                AutomationPhonePreview(image: image)
                    .frame(maxWidth: 370)
                    .frame(maxWidth: .infinity)
            }
            .themedNavBar()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Chiudi") { dismiss() }
                        .accessibilityIdentifier("btn_automationPreviewClose")
                }
            }
        }
    }
}

struct AutomationLink: View {
    let title: LocalizedStringKey
    let url: URL
    var enableBankInbox = false
    let compact: Bool
    @Environment(\.openURL) private var openURL
    @State private var showsError = false

    init(_ title: LocalizedStringKey, url: URL, enableBankInbox: Bool = false, compact: Bool = false) {
        self.title = title
        self.url = url
        self.enableBankInbox = enableBankInbox
        self.compact = compact
    }

    var body: some View {
        Button {
            Task {
                if enableBankInbox { await BankInboxViewModel.shared.setEnabled(true) }
                openURL(url) { accepted in showsError = !accepted }
            }
        } label: {
            Group {
                if compact {
                    Image(systemName: "plus")
                        .font(.body.weight(.semibold))
                        .frame(width: 44, height: 44)
                        .accessibilityLabel(Text(title))
                } else {
                    Label(title, systemImage: "arrow.up.right.square")
                        .font(DS.Typo.rowName.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .padding(DS.Space.s)
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
            }
            .foregroundStyle(DS.onAccent)
            .background(DS.accent, in: Capsule())
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .alert("automation_shortcuts_unavailable", isPresented: $showsError) {
            Button("OK", role: .cancel) {}
        }
    }
}

enum AutomationLinks {
    static let movement = URL(string: "https://www.icloud.com/shortcuts/8b5cf7ec6eb54c9eacdd837f7f0b201c")!
    static let bank = URL(string: "https://www.icloud.com/shortcuts/14981392f9454301bbfbbd954852d401")!
    static let balance = URL(string: "https://www.icloud.com/shortcuts/87d76df26f7641d59ebb7a9b4fbf522b")!
    static let shortcuts = URL(string: "shortcuts://")!
}

struct BankAutomationGuide: View {
    var bank: String? = nil

    var body: some View {
        if !BankFeatureFlags.genericNotificationsEnabled, #available(iOS 27, *) {
            // Comando già pronto (lo stesso modello a notifica): resta solo da scegliere Wallet come app.
            AutomationStep(1, "wallet_guide_ready_step1", image: "automation-bank-model") {
                AutomationLink("automation_add_in_shortcuts", url: AutomationLinks.bank, enableBankInbox: true)
                    .accessibilityIdentifier("btn_bankGuideOpenShortcuts")
            }
            AutomationStep(2, "wallet_guide_ready_step2")
            AutomationStep(3, "wallet_guide_ready_step3")
            Text("wallet_guide_privacy_note")
                .font(DS.Typo.caption)
                .foregroundStyle(DS.smoke)
                .fixedSize(horizontal: false, vertical: true)
        } else if !BankFeatureFlags.genericNotificationsEnabled {
            AutomationStep(1, "wallet_guide_ios_step1") {
                AutomationLink("bank_notif_open_shortcuts", url: AutomationLinks.shortcuts, enableBankInbox: true)
                    .accessibilityIdentifier("btn_bankGuideOpenShortcuts")
            }
            AutomationStep(2, "wallet_guide_ios_step2")
            AutomationStep(3, "wallet_guide_ios_step3")
            AutomationStep(4, "wallet_guide_ios_step4")
            Text("wallet_guide_privacy_note")
                .font(DS.Typo.caption)
                .foregroundStyle(DS.smoke)
                .fixedSize(horizontal: false, vertical: true)
        } else if #available(iOS 27, *) {
            AutomationStep(1, "automation_bank_import", image: "automation-bank-model") {
                AutomationLink("automation_add_in_shortcuts", url: AutomationLinks.bank, enableBankInbox: bank == nil)
                    .accessibilityIdentifier("btn_bankGuideOpenShortcuts")
            }
            if let bank {
                AutomationStep(2, "bank_connection_guide_app \(bank)", image: "automation-bank-app")
                AutomationStep(3, "bank_connection_guide_action \(bank)", image: "automation-bank-model")
            } else {
                AutomationStep(2, "automation_bank_app", image: "automation-bank-app")
                AutomationStep(3, "automation_bank_name", image: "automation-bank-model")
            }
            Text("bank_notif_guide_verify")
                .font(DS.Typo.secondary)
                .foregroundStyle(DS.smoke)
                .fixedSize(horizontal: false, vertical: true)
            Text("bank_notif_guide_other_triggers")
                .font(DS.Typo.caption)
                .foregroundStyle(DS.smoke)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            AutomationStep(1, "account_bank_notif_step1")
            AutomationStep(2, "bank_notif_guide_legacy") {
                AutomationLink("bank_notif_open_shortcuts", url: AutomationLinks.shortcuts, enableBankInbox: bank == nil)
                    .accessibilityIdentifier("btn_bankGuideOpenShortcuts")
            }
            AutomationStep(3, "bank_notif_guide_verify")
        }
    }
}
