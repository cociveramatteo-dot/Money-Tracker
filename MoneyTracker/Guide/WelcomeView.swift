import SwiftUI

/// Schermata di benvenuto in 4 pagine (S-91i, tavola `Benvenuto.png`).
/// Compare una sola volta per installazione prima dell'accesso, oppure da Guida → «Rivedi il benvenuto».
struct WelcomeView: View {
    let onFinish: () -> Void

    @State private var pageIndex: Int = 0
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct PageData: Identifiable {
        let id: Int
        let titleKey: String
        let titleFallback: String
        let bodyKey: String
        let bodyFallback: String
    }

    private let pages: [PageData] = [
        PageData(
            id: 0,
            titleKey: "guide_welcome_w1_title",
            titleFallback: "Il sentiero dei tuoi soldi",
            bodyKey: "guide_welcome_w1_body",
            bodyFallback: "Vedi quanto hai oggi e dove arrivi a fine mese: la linea verde è reale, il tratto ambra è la previsione."
        ),
        PageData(
            id: 1,
            titleKey: "guide_welcome_w2_title",
            titleFallback: "Registra in un attimo",
            bodyKey: "guide_welcome_w2_body",
            bodyFallback: "Nome e importo: la categoria la ricorda Bucktrail. Spese fisse e ricorrenze si ripetono da sole. Anche con Siri o un doppio tocco sul retro."
        ),
        PageData(
            id: 2,
            titleKey: "guide_welcome_w3_title",
            titleFallback: "Sai prima se puoi permettertelo",
            bodyKey: "guide_welcome_w3_body",
            bodyFallback: "Con «E se…?» provi una spesa senza salvarla. Dividi i conti con gli amici e tieni traccia di chi ti deve."
        ),
        PageData(
            id: 3,
            titleKey: "guide_welcome_w4_title",
            titleFallback: "Tuoi, per sempre",
            bodyKey: "guide_welcome_w4_body",
            bodyFallback: "Una volta sola, niente abbonamento. I dati restano sul telefono, li esporti quando vuoi e puoi cifrarli."
        ),
    ]

    var body: some View {
        VStack(spacing: 0) {
            // Top bar con «Salta»
            HStack {
                Spacer()
                Button {
                    haptic(.soft)
                    onFinish()
                } label: {
                    Text(GuideL10n.string("guide_skip", fallback: "Salta"))
                        .font(DS.Typo.rowName.weight(.semibold))
                        .foregroundStyle(DS.smoke)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("welcome_skip")
            }
            .padding(.horizontal, 14)
            .padding(.top, 4)

            // 4 pagine scorrevoli
            TabView(selection: $pageIndex) {
                ForEach(pages) { page in
                    welcomePage(page)
                        .tag(page.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .animation(reduceMotion ? .none : .easeInOut(duration: 0.25), value: pageIndex)

            // Puntini + pulsante Avanti/Inizia
            VStack(spacing: 18) {
                HStack(spacing: 6) {
                    ForEach(0..<pages.count, id: \.self) { idx in
                        Capsule()
                            .fill(idx == pageIndex ? DS.ink : DS.fog)
                            .frame(width: idx == pageIndex ? 18 : 6, height: 6)
                            .animation(reduceMotion ? .none : .spring(response: 0.28, dampingFraction: 0.8), value: pageIndex)
                    }
                }
                .accessibilityHidden(true)

                let isLast = pageIndex == pages.count - 1
                Button {
                    haptic(.soft)
                    if isLast {
                        onFinish()
                    } else {
                        if reduceMotion {
                            pageIndex += 1
                        } else {
                            withAnimation(.easeInOut(duration: 0.25)) {
                                pageIndex += 1
                            }
                        }
                    }
                } label: {
                    Text(isLast
                         ? GuideL10n.string("guide_welcome_start", fallback: "Inizia")
                         : GuideL10n.string("guide_next", fallback: "Avanti"))
                        .font(DS.Typo.rowName.weight(.semibold))
                        .foregroundStyle(DS.paper)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: DS.Layout.buttonHeight)
                        .background(DS.ink, in: RoundedRectangle(cornerRadius: DS.Layout.buttonRadius))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(isLast ? "welcome_start" : "welcome_next")
            }
            .padding(.horizontal, 28)
            .padding(.top, 12)
            .padding(.bottom, 20)
        }
        .background(DS.paper.ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("welcome_screen")
    }

    private func welcomePage(_ page: PageData) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !dynamicTypeSize.isAccessibilitySize {
                    WelcomeIllustrationCard(pageIndex: page.id)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 24)
                        .padding(.top, 6)
                        .padding(.bottom, 24)
                        .accessibilityHidden(true)
                } else {
                    WelcomeIllustrationCard(pageIndex: page.id)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 20)
                        .padding(.top, 4)
                        .padding(.bottom, 18)
                        .accessibilityHidden(true)
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text(GuideL10n.string(page.titleKey, fallback: page.titleFallback))
                        .font(DS.Typo.screenTitle)
                        .tracking(DS.Typo.screenTitleTracking)
                        .foregroundStyle(DS.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("welcome_title_\(page.id)")

                    Text(GuideL10n.string(page.bodyKey, fallback: page.bodyFallback))
                        .font(DS.Typo.rowName)
                        .foregroundStyle(DS.smoke)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("welcome_body_\(page.id)")
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 16)
            }
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
    }
}

// MARK: - Native Adaptive Illustrations (Light/Dark + 7 languages, faithful to Benvenuto.png)

private struct WelcomeIllustrationCard: View {
    let pageIndex: Int

    var body: some View {
        Group {
            switch pageIndex {
            case 0:  trailPreview
            case 1:  quickAddPreview
            case 2:  whatIfPreview
            default: privacyPreview
            }
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: 300)
        .background(DS.paper, in: RoundedRectangle(cornerRadius: 26))
        .overlay(
            RoundedRectangle(cornerRadius: 26)
                .strokeBorder(DS.fog, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 26))
        .allowsHitTesting(false)
        .dynamicTypeSize(...DynamicTypeSize.large)
    }

    // W1: Home Hero card con curva Sentiero + Conti
    private var trailPreview: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Saldo attuale")
                    .font(DS.Typo.caption)
                    .foregroundStyle(DS.heroSecondary)
                Text(verbatim: "22.289,81 €")
                    .font(DS.Typo.heroAmountSm)
                    .tracking(DS.Typo.heroAmountSmTracking)
                    .foregroundStyle(DS.heroText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                // Curva Sentiero stilizzata (verde reale + punto Oggi + ambra tratteggiato)
                GeometryReader { geo in
                    let w = geo.size.width
                    let h = geo.size.height
                    let midX = w * 0.42
                    ZStack {
                        // Tratto reale verde
                        Path { p in
                            p.move(to: CGPoint(x: 4, y: h * 0.26))
                            p.addCurve(
                                to: CGPoint(x: midX, y: h * 0.54),
                                control1: CGPoint(x: w * 0.16, y: h * 0.56),
                                control2: CGPoint(x: w * 0.28, y: h * 0.44)
                            )
                        }
                        .stroke(DS.heroAccent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))

                        // Tratto previsione ambra tratteggiato
                        Path { p in
                            p.move(to: CGPoint(x: midX, y: h * 0.54))
                            p.addLine(to: CGPoint(x: w - 6, y: h * 0.62))
                        }
                        .stroke(DS.heroPlanned, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [3, 5]))

                        // Punto Oggi
                        Circle()
                            .fill(DS.heroAccent.opacity(0.28))
                            .frame(width: 18, height: 18)
                            .position(x: midX, y: h * 0.54)
                        Circle()
                            .fill(DS.heroAccent)
                            .frame(width: 9, height: 9)
                            .position(x: midX, y: h * 0.54)

                        // Pallini pianificati ambra
                        ForEach([0.52, 0.72, 0.96], id: \.self) { frac in
                            Circle()
                                .fill(DS.hero)
                                .overlay(Circle().stroke(DS.heroPlanned, lineWidth: 1.5))
                                .frame(width: 7, height: 7)
                                .position(x: w * frac, y: h * (0.54 + (frac - 0.42) * 0.14))
                        }
                    }
                }
                .frame(height: 56)

                HStack {
                    Text(verbatim: "1")
                        .font(DS.Typo.caption).foregroundStyle(DS.heroSecondary)
                    Spacer()
                    Text("Oggi")
                        .font(DS.Typo.caption.weight(.semibold)).foregroundStyle(DS.heroAccent)
                    Spacer()
                    Text(verbatim: "31")
                        .font(DS.Typo.caption).foregroundStyle(DS.heroSecondary)
                }

                Rectangle().fill(DS.heroDivider).frame(height: 1)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Saldo atteso a fine mese")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(DS.heroSecondary)
                        Text(verbatim: "21.685,08 €")
                            .font(DS.Typo.rowAmount)
                            .foregroundStyle(DS.heroPlanned)
                    }
                    Spacer()
                    HStack(spacing: 5) {
                        Image(systemName: "person.2.fill")
                            .font(.system(size: 11, weight: .semibold))
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Da recuperare")
                                .font(.system(size: 9, weight: .medium))
                            Text(verbatim: "+26,66 €")
                                .font(.system(size: 12, weight: .semibold))
                        }
                    }
                    .foregroundStyle(DS.heroPlanned)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(DS.heroPlanned.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(DS.heroPlanned.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                    )
                }
            }
            .padding(16)
            .background(DS.hero, in: RoundedRectangle(cornerRadius: 20))

            // Mini conti sotto la hero
            HStack(spacing: 8) {
                miniAccountCard(color: DS.accent, name: "demo.account.conto", amount: "13.420,66 €", expected: "→ 13.000,26 €")
                miniAccountCard(color: DS.transfer, name: "demo.account.risparmi", amount: "7.662,00 €", expected: nil)
            }
        }
        .padding(14)
    }

    private func miniAccountCard(color: Color, name: String, amount: String, expected: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 2.5).fill(color).frame(width: 8, height: 8)
                Text(LocalizedStringKey(name))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(DS.smoke)
                    .lineLimit(1)
            }
            Text(verbatim: amount)
                .font(.system(size: 13, weight: .semibold)).monospacedDigit()
                .foregroundStyle(DS.ink)
                .lineLimit(1)
            if let expected {
                Text(verbatim: expected)
                    .font(.system(size: 10, weight: .medium)).monospacedDigit()
                    .foregroundStyle(DS.plannedText)
                    .lineLimit(1)
            } else {
                Text("nessun movimento")
                    .font(.system(size: 10))
                    .foregroundStyle(DS.smoke)
                    .lineLimit(1)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 14))
    }

    // W2: Form Nuovo movimento con importo, descrizione, categoria suggerita
    private var quickAddPreview: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                SectionLabel(text: "Importo")
                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    Text(verbatim: "−€")
                        .font(.system(size: 22, weight: .light))
                        .foregroundStyle(DS.smoke)
                    Text(verbatim: "0")
                        .font(.system(size: 40, weight: .black))
                        .foregroundStyle(DS.fog)
                }
                ThinDivider()
            }

            VStack(alignment: .leading, spacing: 4) {
                SectionLabel(text: "Descrizione")
                Text("es. Affitto, Netflix, Pizza...")
                    .font(.system(size: 16, weight: .light))
                    .foregroundStyle(DS.smoke.opacity(0.6))
                ThinDivider()
            }

            VStack(alignment: .leading, spacing: 6) {
                SectionLabel(text: "Categoria")
                HStack {
                    Image(systemName: "fork.knife")
                        .font(.system(size: 13))
                        .foregroundStyle(DS.accent)
                    Text("Cibo")
                        .font(DS.Typo.rowName)
                        .foregroundStyle(DS.ink)
                    Text("· suggerita")
                        .font(DS.Typo.caption)
                        .foregroundStyle(DS.accent)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11))
                        .foregroundStyle(DS.smoke)
                }
                ThinDivider()
            }

            VStack(alignment: .leading, spacing: 6) {
                SectionLabel(text: "Conto")
                HStack(spacing: 14) {
                    VStack(spacing: 3) {
                        Text(LocalizedStringKey("demo.account.conto"))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(DS.ink)
                        Rectangle().fill(DS.ink).frame(height: 1.5)
                    }
                    .fixedSize()
                    Text(LocalizedStringKey("demo.account.carta"))
                        .font(.system(size: 12))
                        .foregroundStyle(DS.smoke)
                        .lineLimit(1)
                    Text(LocalizedStringKey("demo.account.risparmi"))
                        .font(.system(size: 12))
                        .foregroundStyle(DS.smoke)
                        .lineLimit(1)
                }
            }
        }
        .padding(18)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 20))
        .padding(14)
    }

    // W3: Schermata «E se…?» con due ipotesi
    private var whatIfPreview: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Text("Tutti")
                    .font(DS.Typo.secondary.weight(.medium))
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(DS.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(DS.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(DS.fog, lineWidth: 1))

            VStack(spacing: 10) {
                whatIfRow(isIncome: false, amount: "350", label: GuideL10n.string("guide_demo_whatif_expense", fallback: "Weekend fuori"))
                ThinDivider()
                whatIfRow(isIncome: true, amount: "120", label: GuideL10n.string("guide_demo_whatif_income", fallback: "Rimborso amici"))
            }
            .padding(14)
            .background(DS.surface, in: RoundedRectangle(cornerRadius: 18))

            HStack(spacing: 6) {
                Image(systemName: "plus")
                Text("Aggiungi ipotesi")
            }
            .font(DS.Typo.secondary.weight(.semibold))
            .foregroundStyle(DS.accent)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DS.surface, in: RoundedRectangle(cornerRadius: 14))

            HStack {
                Text("Differenza totale")
                    .font(DS.Typo.caption)
                    .foregroundStyle(DS.smoke)
                Spacer()
                Text(verbatim: "−230,00 €")
                    .font(DS.Typo.rowAmount)
                    .foregroundStyle(DS.danger)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(DS.surface, in: RoundedRectangle(cornerRadius: 14))
        }
        .padding(16)
    }

    private func whatIfRow(isIncome: Bool, amount: String, label: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: isIncome ? "plus" : "minus")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(isIncome ? DS.accent : DS.danger)
                .frame(width: 28, height: 28)
                .background(isIncome ? DS.accentSoft : DS.dangerSoft, in: Circle())

            Text(verbatim: amount)
                .font(DS.Typo.rowAmount)
                .foregroundStyle(DS.ink)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(DS.paper, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(DS.fog, lineWidth: 1))

            Text(label)
                .font(DS.Typo.secondary)
                .foregroundStyle(DS.ink)
                .lineLimit(1)

            Spacer(minLength: 4)

            Capsule()
                .fill(DS.accent)
                .frame(width: 38, height: 22)
                .overlay(alignment: .trailing) {
                    Circle()
                        .fill(DS.surface)
                        .frame(width: 18, height: 18)
                        .padding(2)
                }
        }
    }

    // W4: Protezione avanzata + esportazione dati
    private var privacyPreview: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(DS.accent)
                    .frame(width: 38, height: 38)
                    .background(DS.accentSoft, in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 2) {
                    Text(GuideL10n.string("guide_hub_e2e_title", fallback: "Protezione avanzata"))
                        .font(DS.Typo.rowName.weight(.semibold))
                        .foregroundStyle(DS.ink)
                    Text(GuideL10n.string("guide_welcome_w4_card_sub", fallback: "Cifratura end-to-end sul dispositivo"))
                        .font(DS.Typo.caption)
                        .foregroundStyle(DS.smoke)
                }
            }

            Text(GuideL10n.string("guide_welcome_w4_card_body", fallback: "I tuoi dati vengono cifrati prima di uscire dal telefono. Esporta CSV o backup JSON quando vuoi."))
                .font(DS.Typo.secondary)
                .foregroundStyle(DS.smoke)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.shield")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(DS.danger)
                Text(GuideL10n.string("guide_welcome_w4_card_warn", fallback: "Solo tu hai la frase di sicurezza e la chiave di recupero."))
                    .font(DS.Typo.caption)
                    .foregroundStyle(DS.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DS.dangerSoft, in: RoundedRectangle(cornerRadius: 12))

            HStack(spacing: 8) {
                Label("CSV", systemImage: "tablecells")
                Spacer()
                Label("JSON", systemImage: "doc.text")
                Spacer()
                Label("PDF", systemImage: "doc.richtext")
            }
            .font(DS.Typo.caption.weight(.semibold))
            .foregroundStyle(DS.paper)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(DS.ink, in: RoundedRectangle(cornerRadius: 12))
        }
        .padding(18)
        .background(DS.surface, in: RoundedRectangle(cornerRadius: 20))
        .padding(14)
    }
}
