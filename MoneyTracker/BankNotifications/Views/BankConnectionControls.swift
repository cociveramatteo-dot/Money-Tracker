import SwiftUI

struct BankConnectionStatusLabel: View {
    let status: BankNotificationConnectionStatus

    var body: some View {
        let title: LocalizedStringKey = switch status {
        case .off: "bank_connection_off"
        case .waiting: "bank_connection_waiting"
        case .connected: "bank_connection_connected"
        }
        Text(title)
            .font(DS.Typo.caption.weight(.semibold))
            .foregroundStyle(status == .connected ? DS.accent : status == .waiting ? DS.plannedText : DS.smoke)
            .accessibilityIdentifier("bank_connection_status")
    }
}

struct BankConnectionControls: View {
    let connection: BankNotificationConnection
    let onChange: (BankNotificationConnection) -> Void
    @State private var showReception = false
    @State private var showGuide = false
    @State private var showOtherBank = false
    @State private var otherBank = ""
    private var vm: BankInboxViewModel { .shared }

    private var banks: [String] {
        let candidates = ["UniCredit", "Intesa Sanpaolo", "Isybank", "Fineco", "Revolut", "BancoPosta",
                          "PostePay", "N26", "BBVA", "Hype", "ING", "Nexi Pay"] +
            BankNotificationEngine.loadBundledProfiles().flatMap(\.sources.iosAppNames) +
            vm.snapshot.sourceHealth.map(\.sourceLabel) + [connection.bank]
        return candidates.reduce(into: [String: String]()) { names, label in
            let candidate = BankNotificationConnection(bank: label)
            if candidate.hasBank && names[candidate.source] == nil { names[candidate.source] = label }
        }.values.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    var body: some View {
        let status = vm.snapshot.connectionStatus(connection)
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Toggle(isOn: Binding(
                get: { vm.snapshot.enabled && connection.enabled },
                set: { enabled in
                    guard vm.snapshot.enabled else { return }
                    onChange(BankNotificationConnection(enabled: enabled, bank: connection.bank))
                }
            )) {
                Text("account_bank_notif_toggle").font(DS.Typo.rowName)
            }
            .tint(DS.accent)
            .disabled(!vm.snapshot.enabled)
            .accessibilityIdentifier("toggle_accountBankNotif")
            BankConnectionStatusLabel(status: status)
            if !vm.snapshot.enabled {
                Button { showReception = true } label: {
                    Label("bank_connection_enable_hint", systemImage: "gearshape")
                        .font(DS.Typo.secondary)
                }
                .accessibilityIdentifier("bank_connection_open_reception")
            } else if connection.enabled {
                Menu {
                    ForEach(banks, id: \.self) { bank in
                        Button(bank) { onChange(BankNotificationConnection(enabled: true, bank: bank)) }
                    }
                    Button("bank_connection_other") {
                        otherBank = ""
                        showOtherBank = true
                    }
                } label: {
                    let title = connection.hasBank ? Text(connection.bank) : Text("bank_connection_choose")
                    HStack {
                        title
                        Image(systemName: "chevron.up.chevron.down").accessibilityHidden(true)
                    }
                    .font(DS.Typo.secondary)
                }
                .accessibilityIdentifier("bank_connection_bank")
                if status == .waiting && connection.hasBank {
                    Button { showGuide = true } label: {
                        Label("bank_notif_open_guide_cta", systemImage: "bolt")
                            .font(DS.Typo.secondary)
                    }
                    .accessibilityIdentifier("btn_accountBankNotifActivate")
                }
            }
        }
        .tint(DS.accent)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("account_bankNotifCard")
        .sheet(isPresented: $showReception) {
            NavigationStack {
                AutomationPage("bank_notif_settings_section") { BankReceptionToggle() }
                    .themedNavBar()
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Chiudi") { showReception = false }
                        }
                    }
            }
        }
        .sheet(isPresented: $showGuide) { BankSetupGuideSheet(bank: connection.bank) }
        .alert("bank_connection_other", isPresented: $showOtherBank) {
            TextField("bank_accounts_source", text: $otherBank)
            Button("Annulla", role: .cancel) {}
            Button("Salva") {
                let bank = otherBank.trimmingCharacters(in: .whitespacesAndNewlines)
                let candidate = BankNotificationConnection(enabled: true, bank: bank)
                if vm.snapshot.enabled && candidate.hasBank { onChange(candidate) }
            }
            .disabled(!BankNotificationConnection(bank: otherBank).hasBank)
        }
    }
}
