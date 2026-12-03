import AppIntents
import SwiftUI

struct BackTapSetupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var showQuickAdd = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.m) {
                    Text("siri_backtap_step_create")
                    Text("siri_backtap_step_assign")

                    Button {
                        if let url = URL(string: "shortcuts://create-shortcut") {
                            openURL(url)
                        }
                    } label: {
                        Text("siri_backtap_create")
                            .font(DS.Typo.rowName.weight(.semibold))
                            .foregroundStyle(DS.onAccent)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(DS.accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("btn_backtapCreate")

                    Button {
                        FullAccessGate.run { showQuickAdd = true }
                    } label: {
                        Text("siri_backtap_try")
                            .font(DS.Typo.rowName.weight(.semibold))
                            .foregroundStyle(DS.accent)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("btn_backtapTry")

                    #if !targetEnvironment(simulator)
                    ShortcutsLink()
                    #endif
                }
                .font(DS.Typo.rowName)
                .foregroundStyle(DS.ink)
                .padding(DS.Layout.margin)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(DS.paper)
            .navigationTitle("siri_backtap_title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Chiudi") { dismiss() }
                }
            }
        }
        .sheet(isPresented: $showQuickAdd) { AddTransactionView() }
    }
}
