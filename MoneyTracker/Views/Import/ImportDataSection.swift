import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Impostazioni › Dati: riga «Importa dati…», banner di esito e «Annulla ultima importazione» (§6.1, §6.3).
struct ImportDataSection: View {
    @Environment(\.modelContext) private var context
    @State private var model: ImportFlowModel?

    var body: some View {
        Group {
            if let model {
                ImportDataSectionContent(model: model)
            } else {
                // Segnaposto: un Group vuoto non riceve `onAppear`.
                Color.clear.frame(height: 1)
            }
        }
        .onAppear {
            if model == nil { model = makeModel() }
            model?.refresh()
        }
    }

    private func makeModel() -> ImportFlowModel {
        let applier: ImportApplier
        #if DEBUG
        if ImportUITestHarness.isActive, let harness = ImportUITestHarness.makeApplier() {
            applier = harness
        } else {
            applier = ImportApplier(modelContainer: context.container)
        }
        #else
        applier = ImportApplier(modelContainer: context.container)
        #endif
        return ImportFlowModel(
            applier: applier,
            userEmail: { SupabaseManager.shared.userEmail },
            currencyCode: { UserDefaults.standard.string(forKey: "currencyCode") ?? "EUR" }
        )
    }
}

private struct ImportDataSectionContent: View {
    @Bindable var model: ImportFlowModel
    @Environment(\.modelContext) private var context
    @State private var showFilePicker = false
    @State private var isBannerDismissalDeferred = false
    #if DEBUG
    @State private var showHarnessFiles = false
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.l) {
            Text("Importa un backup JSON o un CSV esportato da quest'app. Prima di cambiare qualcosa vedrai un'anteprima.")
                .scaledFont(size: 13)
                .foregroundStyle(DS.smoke)

            Button(action: { FullAccessGate.run { openPicker() } }) {
                HStack(spacing: DS.Space.s) {
                    Image(systemName: "square.and.arrow.down")
                        .scaledFont(size: 15)
                    Text("Importa dati…")
                        .scaledFont(size: 15, weight: .medium)
                }
                .foregroundStyle(DS.ink)
                .frame(maxWidth: .infinity)
                .frame(minHeight: DS.Layout.buttonHeight)
                .background(DS.fog)
                .clipShape(RoundedRectangle(cornerRadius: DS.Layout.buttonRadius))
            }
            .disabled(model.unavailableReason != nil || model.isBusy)
            .opacity(model.unavailableReason != nil ? 0.5 : 1)
            .accessibilityIdentifier("settings_importData")

            if let reason = model.unavailableReason {
                infoBox(reason, icon: "lock.fill")
                    .accessibilityIdentifier("import_unavailableReason")
            }

            if let result = model.bannerResult {
                banner(result)
            } else if let journal = model.activeJournal {
                Button {
                    Task { await model.prepareUndo() }
                } label: {
                    Text(String(
                        format: NSLocalizedString("Annulla ultima importazione (%@)", comment: ""),
                        journal.appliedAt.formatted(.dateTime.day().month(.twoDigits))
                    ))
                    .scaledFont(size: 15)
                    .foregroundStyle(DS.ink)
                    .underline()
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .disabled(model.isBusy || model.unavailableReason != nil)
                .accessibilityIdentifier("settings_undoImport")
            }

            if model.phase == .undoing {
                HStack(spacing: DS.Space.s) {
                    ProgressView().tint(DS.ink)
                    Text("Annullamento in corso…")
                        .scaledFont(size: 13)
                        .foregroundStyle(DS.smoke)
                }
                .accessibilityElement(children: .combine)
            }
            if let message = model.sectionMessage {
                Text(message)
                    .scaledFont(size: 13)
                    .foregroundStyle(DS.positive)
                    .accessibilityIdentifier("import_sectionMessage")
            }
            if let failure = model.sectionFailure {
                Text(failure.message)
                    .scaledFont(size: 13)
                    .foregroundStyle(DS.negative)
                    .accessibilityIdentifier("import_sectionFailure")
            }
        }
        .fileImporter(
            isPresented: $showFilePicker,
            allowedContentTypes: [.json, .commaSeparatedText],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first { model.load(url: url) }
            case .failure:
                model.showFailure(ImportFileAccessError.unreadable)
            }
        }
        .sheet(isPresented: $model.isPreviewPresented, onDismiss: { model.cancel() }) {
            ImportPreviewSheet(model: model)
                .interactiveDismissDisabled(model.isBusy)
                .presentationBackground(DS.paper)
        }
        .alert(
            "Annullare l'importazione?",
            isPresented: Binding(
                get: { model.undoPreview != nil },
                set: { if !$0 { model.cancelUndo() } }
            )
        ) {
            Button("Annulla importazione", role: .destructive) {
                Task { await model.confirmUndo() }
            }
            Button("Indietro", role: .cancel) { model.cancelUndo() }
        } message: {
            if let preview = model.undoPreview {
                Text(verbatim: ImportFlowModel.undoConfirmationMessage(for: preview))
            }
        }
        .onChange(of: model.undoPreview != nil) { _, isPresented in
            guard !isPresented, isBannerDismissalDeferred else { return }
            isBannerDismissalDeferred = false
            withAnimation { model.dismissBanner() }
        }
        #if DEBUG
        .confirmationDialog(Text(verbatim: "UI test"), isPresented: $showHarnessFiles) {
            Button(action: { loadDemoBackup(dropping: 0) }) { Text(verbatim: "Backup demo") }
            Button(action: { loadDemoBackup(dropping: 3) }) { Text(verbatim: "Backup demo ridotto") }
            Button(action: { model.load(data: ImportUITestHarness.invalidFileData, fileName: "rotto.json") }) {
                Text(verbatim: "File non valido")
            }
        }
        #endif
    }

    private func openPicker() {
        #if DEBUG
        if ImportUITestHarness.isActive {
            showHarnessFiles = true
            return
        }
        #endif
        showFilePicker = true
    }

    #if DEBUG
    private func loadDemoBackup(dropping: Int) {
        let container = context.container
        Task {
            let data = (try? await ImportUITestHarness.demoBackupData(
                from: container,
                droppingTransactions: dropping
            )) ?? Data()
            model.load(data: data, fileName: "i-miei-dati-bucktrail.json")
        }
    }
    #endif

    private func banner(_ result: ImportApplyResult) -> some View {
        HStack(spacing: DS.Space.m) {
            Image(systemName: "checkmark.circle.fill")
                .scaledFont(size: 17)
                .foregroundStyle(DS.positive)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DS.Space.xs) {
                Text(ImportFlowModel.bannerText(for: result))
                    .scaledFont(size: 15, weight: .medium)
                    .foregroundStyle(DS.ink)
                    .accessibilityIdentifier("import_bannerText")
                if let warning = ImportFlowModel.noUndoWarning(for: result) {
                    Text(warning)
                        .scaledFont(size: 12)
                        .foregroundStyle(DS.ink)
                        .accessibilityIdentifier("import_bannerNoUndo")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if result.journal != nil {
                Button {
                    Task { await model.prepareUndo() }
                } label: {
                    Text("Annulla")
                        .scaledFont(size: 15, weight: .semibold)
                        .foregroundStyle(DS.accent)
                }
                .disabled(model.isBusy)
                .accessibilityIdentifier("import_bannerUndo")
            }
        }
        .padding(DS.Space.m)
        .background(DS.accentSoft)
        .clipShape(RoundedRectangle(cornerRadius: DS.Layout.cardRadius))
        .transition(.opacity)
        .task(id: result.journal?.id) {
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled else { return }
            if model.undoPreview != nil {
                isBannerDismissalDeferred = true
            } else {
                withAnimation { model.dismissBanner() }
            }
        }
    }

    private func infoBox(_ text: String, icon: String) -> some View {
        HStack(alignment: .top, spacing: DS.Space.s) {
            Image(systemName: icon)
                .scaledFont(size: 13)
                .foregroundStyle(DS.smoke)
                .accessibilityHidden(true)
            Text(text)
                .scaledFont(size: 12)
                .foregroundStyle(DS.smoke)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(DS.Space.m)
        .background(DS.infoBackground)
        .clipShape(RoundedRectangle(cornerRadius: DS.Layout.infoRadius))
        .accessibilityElement(children: .combine)
    }
}
