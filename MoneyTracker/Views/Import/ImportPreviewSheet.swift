import SwiftUI
import UIKit

/// Foglio di anteprima dell'import (§6.2) con lettura, esito ed errori (§6.3).
struct ImportPreviewSheet: View {
    @Bindable var model: ImportFlowModel
    @State private var showReplaceConfirm = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.xl) {
                    switch model.phase {
                    case .idle, .reading:
                        readingView
                    case .failed(let failure):
                        ImportFailureView(failure: failure) { model.cancel() }
                    case .preview, .applying, .undoing:
                        if let file = model.file, let plan = model.plan {
                            previewContent(file: file, plan: plan)
                        }
                    }
                }
                .padding(.horizontal, DS.Layout.margin)
                .padding(.vertical, DS.Space.l)
            }
            .scrollIndicators(.hidden)
            .background(DS.paper)
            .safeAreaInset(edge: .bottom) {
                if model.phase == .preview || model.phase == .applying, let plan = model.plan {
                    applyButton(plan: plan)
                }
            }
            .navigationTitle("Importa dati")
            .navigationBarTitleDisplayMode(.inline)
            .themedNavBar()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    GhostButton(title: "Annulla") { model.cancel() }
                        .disabled(model.isBusy)
                        .accessibilityIdentifier("import_cancel")
                }
            }
        }
        .overlay {
            if model.phase == .applying { applyingOverlay }
        }
        .alert("Sostituire tutti i dati?", isPresented: $showReplaceConfirm) {
            Button("Sostituisci tutto", role: .destructive) {
                Task { await model.apply() }
            }
            Button("Indietro", role: .cancel) {}
        } message: {
            if let plan = model.plan {
                Text(verbatim: ImportFlowModel.replaceConfirmationMessage(for: plan))
            }
        }
    }

    // MARK: Stati

    private var readingView: some View {
        VStack(spacing: DS.Space.m) {
            ProgressView().tint(DS.ink)
            Text("Lettura del file…")
                .scaledFont(size: 15)
                .foregroundStyle(DS.smoke)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, DS.Space.xxl)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("import_reading")
    }

    private var applyingOverlay: some View {
        ZStack {
            DS.paper.opacity(0.85).ignoresSafeArea()
            VStack(spacing: DS.Space.m) {
                ProgressView().tint(DS.ink)
                Text("Importazione in corso…")
                    .scaledFont(size: 17, weight: .semibold)
                    .foregroundStyle(DS.ink)
                Text("Non chiudere l'app.")
                    .scaledFont(size: 13)
                    .foregroundStyle(DS.smoke)
            }
            .multilineTextAlignment(.center)
            .padding(DS.Space.xl)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("import_applying")
    }

    // MARK: Anteprima

    @ViewBuilder
    private func previewContent(file: ImportFile, plan: ImportPlan) -> some View {
        header(file: file)

        let warnings = plan.warnings
        if !warnings.isEmpty {
            VStack(alignment: .leading, spacing: DS.Space.s) {
                ForEach(Array(warnings.enumerated()), id: \.offset) { _, warning in
                    ImportWarningBox(text: ImportFlowModel.warningText(warning))
                }
            }
        }

        if !model.isAppEmpty {
            modePicker(file: file)
        }

        ImportCountsSection(title: "Entreranno", counts: incomingCounts(plan), identifier: "import_incoming")

        skippedSection(plan: plan)

        if plan.mode == .add, !model.isAppEmpty {
            ImportAccountChoices(model: model, file: file, plan: plan)
        }

        if plan.mode == .replace, plan.totalToDelete > 0 {
            ImportDeletionSection(plan: plan, app: model.appSnapshot)
        }
    }

    private func header(file: ImportFile) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.xs) {
            Text(verbatim: model.fileName)
                .scaledFont(size: 17, weight: .semibold)
                .foregroundStyle(DS.ink)
                .lineLimit(2)
                .truncationMode(.middle)
            Text(verbatim: headerSubtitle(file: file))
                .scaledFont(size: 13)
                .foregroundStyle(DS.smoke)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("import_header")
    }

    private func headerSubtitle(file: ImportFile) -> String {
        let format: String
        switch file.format {
        case .backupV2: format = NSLocalizedString("Backup completo", comment: "")
        case .legacyV1: format = NSLocalizedString("Backup di una versione precedente", comment: "")
        case .csv: format = NSLocalizedString("File CSV", comment: "")
        }
        guard let date = file.exportedAt else { return format }
        return format + " · " + date.formatted(date: .numeric, time: .omitted)
    }

    private func modePicker(file: ImportFile) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            SectionLabel(text: "Cosa vuoi fare?")
            ImportModeRow(
                title: "Aggiungi ai dati esistenti",
                subtitle: nil,
                isSelected: model.options.mode == .add,
                isEnabled: !model.isPlanning
            ) { model.setMode(.add) }
                .accessibilityIdentifier("import_mode_add")
            ImportModeRow(
                title: "Sostituisci tutto",
                subtitle: "Anche sul cloud e sugli altri dispositivi",
                isSelected: model.options.mode == .replace,
                isEnabled: model.canChooseReplace && !model.isPlanning
            ) { model.setMode(.replace) }
                .accessibilityIdentifier("import_mode_replace")
            if !model.canChooseReplace {
                Text("Con un file CSV puoi solo aggiungere ai dati esistenti.")
                    .scaledFont(size: 12)
                    .foregroundStyle(DS.smoke)
            }
        }
    }

    @ViewBuilder
    private func skippedSection(plan: ImportPlan) -> some View {
        let present = plan.alreadyPresent.total
        let duplicates = plan.possibleDuplicates.total
        let invalid = plan.invalidRows.count
        if present + duplicates + invalid > 0 || model.options.importPossibleDuplicates {
            VStack(alignment: .leading, spacing: DS.Space.s) {
                SectionLabel(text: "Saltati")
                if present > 0 {
                    ImportCountRow(label: "Già presenti", value: present)
                        .accessibilityIdentifier("import_alreadyPresent")
                }
                if duplicates > 0 || model.options.importPossibleDuplicates {
                    ImportCountRow(label: "Possibili doppioni", value: duplicates)
                    Toggle(isOn: Binding(
                        get: { model.options.importPossibleDuplicates },
                        set: { model.setImportPossibleDuplicates($0) }
                    )) {
                        Text("Importa comunque i possibili doppioni")
                            .scaledFont(size: 15)
                            .foregroundStyle(DS.ink)
                    }
                    .tint(DS.accent)
                    .disabled(model.isPlanning)
                    .accessibilityIdentifier("import_toggleDuplicates")
                }
                if invalid > 0 {
                    ImportCountRow(label: "Non validi", value: invalid)
                    DisclosureGroup {
                        VStack(alignment: .leading, spacing: DS.Space.xs) {
                            ForEach(Array(plan.invalidRows.prefix(100).enumerated()), id: \.offset) { _, row in
                                Text(verbatim: ImportFlowModel.invalidRowText(row))
                                    .scaledFont(size: 12)
                                    .foregroundStyle(DS.smoke)
                                    .textSelection(.enabled)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    } label: {
                        Text("Dettagli")
                            .scaledFont(size: 13)
                            .foregroundStyle(DS.ink)
                    }
                    .tint(DS.smoke)
                }
            }
        }
    }

    private func incomingCounts(_ plan: ImportPlan) -> [ImportCountsSection.Item] {
        [
            .init(label: "Movimenti", value: plan.transactionsToCreate.count + plan.transactionsToUpdate.count),
            .init(label: "Conti", value: plan.accountsToCreate.count + plan.accountsToUpdate.count),
            .init(label: "Categorie", value: plan.categoriesToCreate.count + plan.categoriesToUpdate.count),
            .init(label: "Budget", value: plan.budgetsToCreate.count + plan.budgetsToUpdate.count),
            .init(label: "Obiettivi", value: plan.goalsToCreate.count + plan.goalsToUpdate.count),
            .init(label: "Ricorrenze", value: plan.recurringRulesToCreate.count + plan.recurringRulesToUpdate.count),
            .init(label: "Spese divise", value: plan.splitsToCreate.count + plan.splitsToUpdate.count),
            .init(label: "Incassi", value: plan.splitPaymentsToCreate.count)
        ]
    }

    // MARK: Pulsante

    private func applyButton(plan: ImportPlan) -> some View {
        let count = model.transactionsToImportCount
        let title: String
        if !plan.hasAnyChanges {
            title = NSLocalizedString("Niente da importare", comment: "")
        } else if count > 0 {
            title = String.localizedStringWithFormat(NSLocalizedString("Importa %lld movimenti", comment: ""), count)
        } else {
            title = NSLocalizedString("Importa", comment: "")
        }
        return Button {
            if plan.mode == .replace {
                showReplaceConfirm = true
            } else {
                Task { await model.apply() }
            }
        } label: {
            HStack(spacing: DS.Space.s) {
                if model.isPlanning { ProgressView().tint(DS.paper) }
                Text(verbatim: title)
                    .scaledFont(size: 17, weight: .semibold)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(DS.paper)
            .frame(maxWidth: .infinity)
            .frame(minHeight: DS.Layout.buttonHeight)
            .padding(.vertical, DS.Space.xs)
            .background(DS.ink.opacity(model.canApply ? 1 : 0.3))
            .clipShape(RoundedRectangle(cornerRadius: DS.Layout.buttonRadius))
        }
        .disabled(!model.canApply)
        .accessibilityIdentifier("import_apply")
        .padding(.horizontal, DS.Layout.margin)
        .padding(.vertical, DS.Space.m)
        .background(DS.paper)
    }
}

// MARK: - Componenti

private struct ImportModeRow: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey?
    let isSelected: Bool
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: DS.Space.m) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .scaledFont(size: 20)
                    .foregroundStyle(isSelected ? DS.accent : DS.smoke)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .scaledFont(size: 15, weight: .medium)
                        .foregroundStyle(DS.ink)
                    if let subtitle {
                        Text(subtitle)
                            .scaledFont(size: 12)
                            .foregroundStyle(DS.smoke)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(DS.Space.m)
            .background(DS.surface)
            .clipShape(RoundedRectangle(cornerRadius: DS.Layout.cardRadius))
            .overlay(
                RoundedRectangle(cornerRadius: DS.Layout.cardRadius)
                    .stroke(isSelected ? DS.accent : DS.divider, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.5)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

/// Riga etichetta → valore; nelle taglie di accessibilità va in colonna (AX-XL, nessun numero troncato).
private struct ImportCountRow: View {
    let label: LocalizedStringKey
    let value: Int
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: DS.Space.s))
        layout {
            Text(label)
                .scaledFont(size: 15)
                .foregroundStyle(DS.ink)
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: DS.Space.s) }
            Text(value, format: .number)
                .scaledFont(size: 15, weight: .semibold)
                .monospacedDigit()
                .foregroundStyle(DS.ink)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ImportCountsSection: View {
    struct Item {
        let label: LocalizedStringKey
        let value: Int
    }

    let title: LocalizedStringKey
    let counts: [Item]
    let identifier: String

    var body: some View {
        let visible = counts.filter { $0.value > 0 }
        VStack(alignment: .leading, spacing: DS.Space.s) {
            SectionLabel(text: title)
            if visible.isEmpty {
                Text("Nessun dato nuovo da importare.")
                    .scaledFont(size: 15)
                    .foregroundStyle(DS.smoke)
            } else {
                ForEach(Array(visible.enumerated()), id: \.offset) { index, item in
                    ImportCountRow(label: item.label, value: item.value)
                        .accessibilityIdentifier("\(identifier)_\(index)")
                }
            }
        }
    }
}

private struct ImportWarningBox: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: DS.Space.s) {
            Image(systemName: "exclamationmark.triangle.fill")
                .scaledFont(size: 13)
                .foregroundStyle(DS.planned)
                .accessibilityHidden(true)
            Text(verbatim: text)
                .scaledFont(size: 13)
                .foregroundStyle(DS.plannedText)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(DS.Space.m)
        .background(DS.plannedSoft)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }
}

/// Associazione dei conti del file e conto per i movimenti senza conto (solo «Aggiungi», §5.1).
private struct ImportAccountChoices: View {
    let model: ImportFlowModel
    let file: ImportFile
    let plan: ImportPlan

    var body: some View {
        let appAccounts = (model.appSnapshot?.accounts ?? []).filter { !$0.isArchived }
        let needsFallback = plan.fallbackAccountId != nil && file.transactions.contains { $0.accountId == nil }
        if !plan.accountMappings.isEmpty || needsFallback {
            VStack(alignment: .leading, spacing: DS.Space.s) {
                SectionLabel(text: "Conti")
                ForEach(plan.accountMappings, id: \.fileAccountId) { mapping in
                    pickerRow(label: Text(verbatim: mapping.fileAccountName)) {
                        Picker(selection: Binding(
                            get: { mapping.createsNewAccount ? ImportAccountMappingTarget.createNew : .existing(mapping.targetAccountId) },
                            set: { model.setAccountTarget($0, forFileAccount: mapping.fileAccountId) }
                        )) {
                            ForEach(appAccounts, id: \.id) { account in
                                Text(verbatim: account.name).tag(ImportAccountMappingTarget.existing(account.id))
                            }
                            Text("Crea nuovo").tag(ImportAccountMappingTarget.createNew)
                        } label: {
                            Text(verbatim: mapping.fileAccountName)
                        }
                    }
                }
                if needsFallback, let fallbackId = plan.fallbackAccountId {
                    let choices = appAccounts + plan.accountsToCreate.filter { candidate in
                        !appAccounts.contains { $0.id == candidate.id }
                    }
                    pickerRow(label: Text("Movimenti senza conto")) {
                        Picker(selection: Binding(
                            get: { fallbackId },
                            set: { model.setFallbackAccount($0) }
                        )) {
                            ForEach(choices, id: \.id) { account in
                                Text(verbatim: account.name).tag(account.id)
                            }
                        } label: {
                            Text("Movimenti senza conto")
                        }
                    }
                }
            }
            .disabled(model.isPlanning)
        }
    }

    private func pickerRow<P: View>(label: Text, @ViewBuilder picker: () -> P) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: DS.Space.s) {
                label.scaledFont(size: 15).foregroundStyle(DS.ink)
                Spacer(minLength: DS.Space.s)
                picker().pickerStyle(.menu).tint(DS.ink)
            }
            VStack(alignment: .leading, spacing: 2) {
                label.scaledFont(size: 15).foregroundStyle(DS.ink)
                picker().pickerStyle(.menu).tint(DS.ink)
            }
        }
    }
}

/// «Verranno eliminati» con elenco consultabile (solo «Sostituisci»).
private struct ImportDeletionSection: View {
    let plan: ImportPlan
    let app: ImportAppSnapshot?

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            SectionLabel(text: "Verranno eliminati")
            if !plan.transactionsToDelete.isEmpty {
                ImportCountRow(label: "Movimenti", value: plan.transactionsToDelete.count)
            }
            if !plan.accountsToDelete.isEmpty {
                ImportCountRow(label: "Conti", value: plan.accountsToDelete.count)
            }
            if !plan.categoriesToDelete.isEmpty {
                ImportCountRow(label: "Categorie", value: plan.categoriesToDelete.count)
            }
            if !plan.budgetsToDelete.isEmpty {
                ImportCountRow(label: "Budget", value: plan.budgetsToDelete.count)
            }
            if !plan.goalsToDelete.isEmpty {
                ImportCountRow(label: "Obiettivi", value: plan.goalsToDelete.count)
            }
            if !plan.recurringRulesToDelete.isEmpty {
                ImportCountRow(label: "Ricorrenze", value: plan.recurringRulesToDelete.count)
            }
            if !plan.splitsToDelete.isEmpty {
                ImportCountRow(label: "Spese divise", value: plan.splitsToDelete.count)
                    .accessibilityIdentifier("import_deletions_splits")
            }
            if !plan.splitPaymentsToDelete.isEmpty {
                ImportCountRow(label: "Incassi", value: plan.splitPaymentsToDelete.count)
            }
            let names = deletedTransactionLines
            if !names.isEmpty {
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: DS.Space.xs) {
                        ForEach(Array(names.enumerated()), id: \.offset) { _, line in
                            Text(verbatim: line)
                                .scaledFont(size: 12)
                                .foregroundStyle(DS.smoke)
                        }
                        if plan.transactionsToDelete.count > names.count {
                            Text(verbatim: "+ \((plan.transactionsToDelete.count - names.count).formatted())")
                                .scaledFont(size: 12)
                                .foregroundStyle(DS.smoke)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } label: {
                    Text("Vedi")
                        .scaledFont(size: 13)
                        .foregroundStyle(DS.ink)
                }
                .tint(DS.smoke)
            }
        }
        .padding(DS.Space.m)
        .background(DS.dangerSoft)
        .clipShape(RoundedRectangle(cornerRadius: DS.Layout.cardRadius))
        .accessibilityIdentifier("import_deletions")
    }

    private var deletedTransactionLines: [String] {
        guard let app else { return [] }
        let ids = Set(plan.transactionsToDelete)
        return app.transactions
            .filter { ids.contains($0.id) }
            .sorted { $0.date > $1.date }
            .prefix(50)
            .map { "\($0.date.formatted(date: .numeric, time: .omitted)) · \($0.name)" }
    }
}

/// Errore umano + dettagli copiabili senza dati personali (§6.3).
private struct ImportFailureView: View {
    let failure: ImportFailure
    let onClose: () -> Void
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.l) {
            HStack(alignment: .top, spacing: DS.Space.s) {
                Image(systemName: "exclamationmark.circle.fill")
                    .scaledFont(size: 17)
                    .foregroundStyle(DS.negative)
                    .accessibilityHidden(true)
                Text(verbatim: failure.message)
                    .scaledFont(size: 15, weight: .medium)
                    .foregroundStyle(DS.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("import_failureMessage")
            }
            DisclosureGroup {
                VStack(alignment: .leading, spacing: DS.Space.s) {
                    Text(verbatim: failure.code)
                        .scaledFont(size: 12)
                        .foregroundStyle(DS.smoke)
                        .textSelection(.enabled)
                    Button {
                        UIPasteboard.general.string = failure.code
                        copied = true
                    } label: {
                        Text(copied ? "Copiato" : "Copia dettagli")
                            .scaledFont(size: 13, weight: .medium)
                            .foregroundStyle(DS.ink)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } label: {
                Text("Dettagli")
                    .scaledFont(size: 13)
                    .foregroundStyle(DS.ink)
            }
            .tint(DS.smoke)
            PrimaryButton(title: "Chiudi", action: onClose)
                .accessibilityIdentifier("import_failureClose")
        }
    }
}
