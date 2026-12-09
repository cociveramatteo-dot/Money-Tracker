import SwiftUI

/// Sezione «Cache» in Impostazioni (S-93b), posizionata tra «Info» e «Account».
/// Pulsante primario Sentiero nero/bianco adattivo (`DS.ink` / `DS.paper`) con peso reale calcolato,
/// disabilitato se 0 byte («Niente da pulire»), nessun alert di conferma, spiegazione in grigio (`DS.smoke`).
struct CacheSettingsSection: View {
    let cleaner: AppCacheCleaner
    let onCleaned: (Int64) -> Void

    @State private var cacheBytes: Int64? = nil
    @State private var isCleaning = false

    init(
        cleaner: AppCacheCleaner = .shared,
        onCleaned: @escaping (Int64) -> Void
    ) {
        self.cleaner = cleaner
        self.onCleaned = onCleaned
    }

    private var canClean: Bool {
        !isCleaning && (cacheBytes ?? 0) > 0
    }

    private var buttonLabel: String {
        if isCleaning {
            return Bundle.main.localizedString(
                forKey: "cache_cleaning_progress",
                value: "Pulizia in corso…",
                table: nil
            )
        }
        guard let bytes = cacheBytes, bytes > 0 else {
            return Bundle.main.localizedString(
                forKey: "cache_clean_empty",
                value: "Niente da pulire",
                table: nil
            )
        }
        let format = Bundle.main.localizedString(
            forKey: "cache_clean_button_format",
            value: "Libera %@",
            table: nil
        )
        return String(format: format, AppCacheCleaner.formattedSize(bytes))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.m) {
            SectionLabel(text: LocalizedStringKey("cache_section_title"))

            Button {
                guard canClean else { return }
                Task { @MainActor in
                    await performClean()
                }
            } label: {
                HStack(spacing: DS.Space.s) {
                    if isCleaning {
                        ProgressView()
                            .tint(DS.paper)
                    }
                    Text(buttonLabel)
                        .scaledFont(size: 17, weight: .semibold)
                        .foregroundStyle(isCleaning || canClean ? DS.paper : DS.smoke)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, DS.Space.l)
                .padding(.vertical, DS.Space.m)
                .frame(maxWidth: .infinity, minHeight: DS.Layout.buttonHeight)
                .background(
                    isCleaning ? DS.ink.opacity(0.6) : (canClean ? DS.ink : DS.fog)
                )
                .clipShape(RoundedRectangle(cornerRadius: DS.Layout.buttonRadius))
            }
            .buttonStyle(.plain)
            .disabled(!canClean)
            .accessibilityIdentifier("btn_cleanCache")

            Text(Bundle.main.localizedString(
                forKey: "cache_clean_explanation",
                value: "Rimuove file temporanei, cache ed export. Conti, movimenti, budget, obiettivi, impostazioni e backup sono salvi.",
                table: nil
            ))
            .scaledFont(size: 12)
            .foregroundStyle(DS.smoke)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("label_cleanCacheExplanation")
        }
        .task {
            await refreshSize()
        }
    }

    @MainActor
    private func refreshSize() async {
        cacheBytes = await cleaner.calculateSizeAsync()
    }

    @MainActor
    private func performClean() async {
        isCleaning = true
        let result = await cleaner.cleanAsync()
        withAnimation(.easeInOut(duration: 0.2)) {
            cacheBytes = result.remainingBytes
            isCleaning = false
        }
        haptic(.success)
        onCleaned(result.freedBytes)
    }
}
