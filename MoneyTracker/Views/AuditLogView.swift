import SwiftUI
import SwiftData

// MARK: - AuditLogView (PROP-02 + R-06)
//
// Vista sul registro immutabile delle modifiche con pulsante «Ripristina» (R-06)
// sulle voci ripristinabili in modo sicuro (modifiche e cancellazioni con snapshot).

struct AuditLogView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @AppStorage("demoModeEnabled") private var demoModeEnabled = false

    @State private var entries: [AuditLogger.Entry] = []
    @State private var pendingRestore: AuditLogger.Entry?
    @State private var errorMessage: String?
    @State private var restoredBanner = false

    var body: some View {
        NavigationStack {
            Group {
                if entries.isEmpty {
                    EmptyStateView(
                        icon: "clock.arrow.circlepath",
                        title: "Nessuna modifica registrata",
                        subtitle: "Ogni modifica ai tuoi dati finanziari apparirà qui."
                    )
                } else {
                    List {
                        if restoredBanner {
                            HStack(spacing: DS.Space.s) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(DS.positive)
                                Text("Ripristino completato")
                                    .scaledFont(size: 13, weight: .medium)
                                    .foregroundStyle(DS.ink)
                                Spacer()
                            }
                            .padding(.vertical, DS.Space.xs)
                            .listRowBackground(DS.accentSoft)
                            .listRowSeparatorTint(DS.fog)
                            .accessibilityIdentifier("audit_restored_banner")
                        }

                        ForEach(entries) { entry in
                            entryRow(entry)
                                .listRowBackground(DS.paper)
                                .listRowSeparatorTint(DS.fog)
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .background(DS.paper)
            .navigationTitle("Cronologia modifiche")
            .navigationBarTitleDisplayMode(.inline)
            .themedNavBar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    GhostButton(title: "Chiudi") { dismiss() }
                }
            }
            .onAppear {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("--uitest-seed-audit"),
                   AuditLogger.shared.readAll().isEmpty {
                    let demoTx = Transaction(name: "Spesa supermercato", amount: Decimal(string: "54.20")!, type: .uscita, category: "Cibo")
                    let snap = AuditLogger.snapshot(of: demoTx)
                    AuditLogger.shared.append(AuditLogger.Entry(
                        entityType: "Transaction",
                        action: "updated",
                        summary: "Spesa supermercato — 72.00 (Uscita)",
                        restoreSnapshot: snap
                    ))
                    AuditLogger.shared.append(AuditLogger.Entry(
                        entityType: "Transaction",
                        action: "deleted",
                        summary: snap.summary,
                        restoreSnapshot: snap
                    ))
                }
                #endif
                entries = AuditLogger.shared.readAll()
            }
            .alert(
                "Ripristina",
                isPresented: Binding(
                    get: { pendingRestore != nil },
                    set: { if !$0 { pendingRestore = nil } }
                ),
                presenting: pendingRestore
            ) { entry in
                Button("Annulla", role: .cancel) { pendingRestore = nil }
                Button("Ripristina") { performRestore(entry) }
            } message: { entry in
                Text(restoreConfirmationMessage(for: entry))
            }
            .alert(
                "Impossibile ripristinare",
                isPresented: Binding(
                    get: { errorMessage != nil },
                    set: { if !$0 { errorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    @ViewBuilder
    private func entryRow(_ entry: AuditLogger.Entry) -> some View {
        let titleText = entry.summary == "—" ? entityLabel(entry.entityType) : entry.summary
        let metaText = "\(actionLabel(entry.action)) · \(entry.timestamp.formatted(date: .abbreviated, time: .shortened))"

        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: DS.Space.m) {
                entryIcon(entry)
                VStack(alignment: .leading, spacing: 2) {
                    Text(titleText)
                        .scaledFont(size: 14)
                        .foregroundStyle(DS.ink)
                    Text(metaText)
                        .scaledFont(size: 11)
                        .foregroundStyle(DS.smoke)
                }
                Spacer(minLength: DS.Space.s)
                if entry.isRestorable {
                    restoreButton(for: entry)
                }
            }

            VStack(alignment: .leading, spacing: DS.Space.s) {
                HStack(alignment: .top, spacing: DS.Space.m) {
                    entryIcon(entry)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(titleText)
                            .scaledFont(size: 14)
                            .foregroundStyle(DS.ink)
                        Text(metaText)
                            .scaledFont(size: 11)
                            .foregroundStyle(DS.smoke)
                    }
                }
                if entry.isRestorable {
                    restoreButton(for: entry)
                        .padding(.leading, 32)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private func entryIcon(_ entry: AuditLogger.Entry) -> some View {
        Image(systemName: icon(for: entry.action))
            .scaledFont(size: 14)
            .foregroundStyle(entry.action == "restored" ? DS.positive : DS.smoke)
            .frame(width: 20)
    }

    private func restoreButton(for entry: AuditLogger.Entry) -> some View {
        Button {
            guard FullAccessGate.allowWrite() else { return }
            if demoModeEnabled {
                errorMessage = NSLocalizedString(
                    "Disattiva la modalità demo per ripristinare una modifica.",
                    comment: "Audit restore blocked in demo mode"
                )
                return
            }
            pendingRestore = entry
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "arrow.uturn.backward")
                Text("Ripristina")
                    .lineLimit(1)
            }
            .scaledFont(size: 12, weight: .medium)
            .foregroundStyle(DS.ink)
            .padding(.horizontal, DS.Space.m)
            .padding(.vertical, 6)
            .background(DS.fog)
            .clipShape(Capsule())
            .fixedSize()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("audit_restore_\(entry.id.uuidString)")
    }

    private func performRestore(_ entry: AuditLogger.Entry) {
        pendingRestore = nil
        do {
            try AuditLogger.shared.restore(entry, in: context)
            AccountBalanceCache.shared.invalidateAll()
            entries = AuditLogger.shared.readAll()
            restoredBanner = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func restoreConfirmationMessage(for entry: AuditLogger.Entry) -> String {
        let label = entry.restoreSnapshot?.summary ?? (entry.summary == "—" ? entityLabel(entry.entityType) : entry.summary)
        if entry.action == "deleted" {
            return String(
                format: NSLocalizedString("Vuoi ricreare «%@»?", comment: "Audit restore deleted confirm"),
                label
            )
        }
        return String(
            format: NSLocalizedString("Vuoi ripristinare i valori precedenti di «%@»?", comment: "Audit restore updated confirm"),
            label
        )
    }

    private func icon(for action: String) -> String {
        switch action {
        case "created":  return "plus.circle"
        case "deleted":  return "trash"
        case "restored": return "arrow.uturn.backward.circle"
        default:         return "pencil.circle"
        }
    }

    private func actionLabel(_ action: String) -> String {
        switch action {
        case "created":  return String(localized: "Creato")
        case "deleted":  return String(localized: "Eliminato")
        case "restored": return String(localized: "Ripristinato")
        default:         return String(localized: "Modificato")
        }
    }

    private func entityLabel(_ entityType: String) -> String {
        switch entityType {
        case "Transaction": return String(localized: "Movimento")
        case "Account":     return String(localized: "Conto")
        case "Budget":      return String(localized: "Budget")
        case "Goal":        return String(localized: "Obiettivo")
        default:            return entityType
        }
    }
}
