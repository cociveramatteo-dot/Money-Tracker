import SwiftUI
import SafariServices

// MARK: - AuthWelcomeView (S-89d, §5.1, §5.2, §12.1–§12.3)
//
// Variante colore scelta in S-89m: **Variante C (Adattiva Sentiero)**.
// - Sfondo: `DS.paper` (#F3F4EF light / #0E1210 dark)
// - Pulsante Apple: HIG adattivo (nero in light, bianco in dark)
// - Pulsante Google: Branding ufficiale Google (chiaro in light #FFFFFF/#747775, scuro in dark #131314/#8E918F)
// - Pulsante Email: capsula `DS.surface` con bordo `DS.fog` e testo `DS.ink`
// - Badge «Ultimo usato»: pillola `DS.accentSoft` con testo/bordo `DS.accent`

struct AuthWelcomeView: View {
    @Environment(\.colorScheme) private var colorScheme

    private let signInService: SocialSignInService
    private let lastMethodStore: LastLoginMethodStore

    @State private var loadingMethod: LoginMethod? = nil
    @State private var errorMessage: String? = nil
    @State private var showEmailLogin = false
    @State private var safariURL: URL? = nil
    @State private var lastMethod: LoginMethod?

    init(
        signInService: SocialSignInService = .shared,
        lastMethodStore: LastLoginMethodStore = LastLoginMethodStore()
    ) {
        self.signInService = signInService
        self.lastMethodStore = lastMethodStore
        _lastMethod = State(initialValue: lastMethodStore.get())
    }

    private var isBusy: Bool { loadingMethod != nil }

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        Spacer(minLength: DS.Space.xxl)
                        heroSection
                        Spacer(minLength: DS.Space.xxl)
                        buttonsSection
                        errorSection
                        legalLinksSection
                    }
                    .frame(minHeight: proxy.size.height)
                    .padding(.horizontal, DS.Layout.margin)
                    .padding(.bottom, DS.Space.xl)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .background(DS.paper.ignoresSafeArea())
            .navigationDestination(isPresented: $showEmailLogin) {
                LoginView(embeddedInNavigationStack: true)
            }
            .sheet(item: $safariURL) { url in
                AuthSafariSheet(url: url)
                    .ignoresSafeArea()
            }
            .onAppear {
                lastMethod = lastMethodStore.get()
            }
        }
    }

    // MARK: - Hero

    private var heroSection: some View {
        VStack(spacing: DS.Space.m) {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(DS.accent)
                    .frame(width: 68, height: 68)
                Image(systemName: "chart.pie.fill")
                    .scaledFont(size: 32, weight: .semibold)
                    .foregroundStyle(DS.onAccent)
            }
            .accessibilityHidden(true)

            Text("Bucktrail")
                .font(DS.Typo.screenTitle)
                .tracking(DS.Typo.screenTitleTracking)
                .foregroundStyle(DS.ink)

            Text(Self.l("auth_welcome_subtitle", fallback: "I tuoi soldi, al sicuro e sempre in ordine."))
                .font(DS.Typo.secondary)
                .foregroundStyle(DS.smoke)
                .multilineTextAlignment(.center)
        }
        .padding(.top, DS.Space.xl)
    }

    // MARK: - Buttons

    private var buttonsSection: some View {
        VStack(spacing: DS.Space.m) {
            // 1. Continua con Apple (in cima per HIG 4.8)
            capsuleButton(
                method: .apple,
                title: Self.l("auth_continue_apple", fallback: "Continua con Apple"),
                accessibilityID: "btn_authApple",
                background: colorScheme == .dark ? Color.white : Color.black,
                foreground: colorScheme == .dark ? Color.black : Color.white,
                border: Color.clear,
                icon: {
                    Image(systemName: "apple.logo")
                        .font(.system(size: 19, weight: .semibold))
                        .accessibilityHidden(true)
                },
                action: { Task { await handleAppleSignIn() } }
            )

            // 2. Continua con Google (branding ufficiale adattivo chiaro/scuro)
            capsuleButton(
                method: .google,
                title: Self.l("auth_continue_google", fallback: "Continua con Google"),
                accessibilityID: "btn_authGoogle",
                background: AuthBrandColors.googleBackground,
                foreground: AuthBrandColors.googleForeground,
                border: AuthBrandColors.googleBorder,
                icon: {
                    GoogleGMark()
                        .frame(width: 18, height: 18)
                        .accessibilityHidden(true)
                },
                action: { Task { await handleGoogleSignIn() } }
            )

            // 3. Continua con email
            capsuleButton(
                method: .email,
                title: Self.l("auth_continue_email", fallback: "Continua con email"),
                accessibilityID: "btn_authEmail",
                background: DS.surface,
                foreground: DS.ink,
                border: DS.fog,
                icon: {
                    Image(systemName: "envelope")
                        .font(.system(size: 17, weight: .medium))
                        .accessibilityHidden(true)
                },
                action: { showEmailLogin = true }
            )
        }
    }

    private func capsuleButton<Icon: View>(
        method: LoginMethod,
        title: String,
        accessibilityID: String,
        background: Color,
        foreground: Color,
        border: Color,
        @ViewBuilder icon: () -> Icon,
        action: @escaping () -> Void
    ) -> some View {
        let isLastUsed = (lastMethod == method)
        let isThisLoading = (loadingMethod == method)
        let lastUsedText = Self.l("auth_last_used", fallback: "Ultimo usato")
        let fullA11yLabel = isLastUsed ? "\(title), \(lastUsedText)" : title

        return Button(action: action) {
            HStack(spacing: 10) {
                if isThisLoading {
                    ProgressView()
                        .tint(foreground)
                } else {
                    icon()
                }
                Text(title)
                    .font(DS.Typo.rowName.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, minHeight: DS.Layout.buttonHeight)
            .padding(.horizontal, DS.Space.l)
            .padding(.vertical, 12)
            .background(Capsule().fill(background))
            .overlay(Capsule().strokeBorder(border, lineWidth: 1))
            .opacity(isBusy && !isThisLoading ? 0.5 : 1.0)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(fullA11yLabel)
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .accessibilityLabel(fullA11yLabel)
        .accessibilityIdentifier(accessibilityID)
        .overlay(alignment: .topTrailing) {
            if isLastUsed {
                Text(lastUsedText)
                    .font(DS.Typo.caption.weight(.semibold))
                    .foregroundStyle(DS.accent)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(DS.accentSoft))
                    .overlay(Capsule().strokeBorder(DS.accent.opacity(0.6), lineWidth: 1))
                    .offset(x: -14, y: -10)
                    .accessibilityIdentifier("badge_lastUsed")
                    .accessibilityHidden(true)
            }
        }
    }

    // MARK: - Error

    @ViewBuilder
    private var errorSection: some View {
        if let msg = errorMessage {
            Text(msg)
                .font(DS.Typo.secondary)
                .foregroundStyle(DS.danger)
                .multilineTextAlignment(.center)
                .padding(.top, DS.Space.m)
                .accessibilityIdentifier("auth_welcome_error")
        }
    }

    // MARK: - Legal links

    private var legalLinksSection: some View {
        HStack(spacing: DS.Space.l) {
            Button(Self.l("auth_legal_privacy", fallback: "Privacy")) {
                safariURL = SocialLogin.privacyURL()
            }
            .accessibilityIdentifier("link_privacy")

            Text("·")
                .foregroundStyle(DS.smoke)
                .accessibilityHidden(true)

            Button(Self.l("auth_legal_terms", fallback: "Termini")) {
                safariURL = SocialLogin.termsURL()
            }
            .accessibilityIdentifier("link_terms")
        }
        .font(DS.Typo.caption)
        .foregroundStyle(DS.smoke)
        .buttonStyle(.plain)
        .padding(.top, DS.Space.xl)
    }

    // MARK: - Actions

    private func handleAppleSignIn() async {
        guard loadingMethod == nil else { return } // doppio tap: un solo login alla volta
        errorMessage = nil
        loadingMethod = .apple
        defer { loadingMethod = nil }
        do {
            try await signInService.signInWithApple()
            lastMethod = lastMethodStore.get()
        } catch {
            errorMessage = SocialAuthErrorMapper.localizedMessage(for: error)
        }
    }

    private func handleGoogleSignIn() async {
        guard loadingMethod == nil else { return } // doppio tap: un solo login alla volta
        errorMessage = nil
        loadingMethod = .google
        defer { loadingMethod = nil }
        do {
            try await signInService.signInWithGoogle()
            lastMethod = lastMethodStore.get()
        } catch {
            errorMessage = SocialAuthErrorMapper.localizedMessage(for: error)
        }
    }

    private static func l(_ key: String, fallback: String) -> String {
        Bundle.main.localizedString(forKey: key, value: fallback, table: nil)
    }
}

// MARK: - Official Google Branding Colors (adaptive light/dark per §12.2)

private enum AuthBrandColors {
    static let googleBackground = Color(lightHex: 0xFFFFFF, darkHex: 0x131314)
    static let googleForeground = Color(lightHex: 0x1F1F1F, darkHex: 0xE3E3E3)
    static let googleBorder     = Color(lightHex: 0x747775, darkHex: 0x8E918F)
    static let googleBlue       = Color(lightHex: 0x4285F4, darkHex: 0x4285F4)
    static let googleGreen      = Color(lightHex: 0x34A853, darkHex: 0x34A853)
    static let googleYellow     = Color(lightHex: 0xFBBC05, darkHex: 0xFBBC05)
    static let googleRed        = Color(lightHex: 0xEA4335, darkHex: 0xEA4335)
}

/// Marchio ufficiale "G" Google a 4 colori (geometria standard 24x24, non modificata).
private struct GoogleGMark: View {
    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height) / 24.0
            ZStack {
                // Blue right bar + arc
                Path { p in
                    p.move(to: CGPoint(x: 23.52 * s, y: 12.27 * s))
                    p.addCurve(to: CGPoint(x: 23.32 * s, y: 9.82 * s), control1: CGPoint(x: 23.52 * s, y: 11.42 * s), control2: CGPoint(x: 23.45 * s, y: 10.60 * s))
                    p.addLine(to: CGPoint(x: 12.0 * s, y: 9.82 * s))
                    p.addLine(to: CGPoint(x: 12.0 * s, y: 14.46 * s))
                    p.addLine(to: CGPoint(x: 18.47 * s, y: 14.46 * s))
                    p.addCurve(to: CGPoint(x: 16.08 * s, y: 18.08 * s), control1: CGPoint(x: 18.19 * s, y: 15.96 * s), control2: CGPoint(x: 17.34 * s, y: 17.23 * s))
                    p.addLine(to: CGPoint(x: 16.08 * s, y: 21.09 * s))
                    p.addLine(to: CGPoint(x: 19.95 * s, y: 21.09 * s))
                    p.addCurve(to: CGPoint(x: 23.52 * s, y: 12.27 * s), control1: CGPoint(x: 22.21 * s, y: 19.01 * s), control2: CGPoint(x: 23.52 * s, y: 15.93 * s))
                    p.closeSubpath()
                }
                .fill(AuthBrandColors.googleBlue)

                // Green bottom arc
                Path { p in
                    p.move(to: CGPoint(x: 12.0 * s, y: 24.0 * s))
                    p.addCurve(to: CGPoint(x: 19.95 * s, y: 21.09 * s), control1: CGPoint(x: 15.24 * s, y: 24.0 * s), control2: CGPoint(x: 17.96 * s, y: 22.92 * s))
                    p.addLine(to: CGPoint(x: 16.08 * s, y: 18.08 * s))
                    p.addCurve(to: CGPoint(x: 12.0 * s, y: 19.24 * s), control1: CGPoint(x: 15.0 * s, y: 18.80 * s), control2: CGPoint(x: 13.62 * s, y: 19.24 * s))
                    p.addCurve(to: CGPoint(x: 5.19 * s, y: 14.29 * s), control1: CGPoint(x: 8.86 * s, y: 19.24 * s), control2: CGPoint(x: 6.20 * s, y: 17.12 * s))
                    p.addLine(to: CGPoint(x: 1.19 * s, y: 14.29 * s))
                    p.addLine(to: CGPoint(x: 1.19 * s, y: 17.39 * s))
                    p.addCurve(to: CGPoint(x: 12.0 * s, y: 24.0 * s), control1: CGPoint(x: 3.17 * s, y: 21.32 * s), control2: CGPoint(x: 7.26 * s, y: 24.0 * s))
                    p.closeSubpath()
                }
                .fill(AuthBrandColors.googleGreen)

                // Yellow left arc
                Path { p in
                    p.move(to: CGPoint(x: 5.19 * s, y: 14.29 * s))
                    p.addCurve(to: CGPoint(x: 4.82 * s, y: 12.0 * s), control1: CGPoint(x: 4.95 * s, y: 13.57 * s), control2: CGPoint(x: 4.82 * s, y: 12.80 * s))
                    p.addCurve(to: CGPoint(x: 5.19 * s, y: 9.71 * s), control1: CGPoint(x: 4.82 * s, y: 11.20 * s), control2: CGPoint(x: 4.95 * s, y: 10.43 * s))
                    p.addLine(to: CGPoint(x: 5.19 * s, y: 6.61 * s))
                    p.addLine(to: CGPoint(x: 1.19 * s, y: 6.61 * s))
                    p.addCurve(to: CGPoint(x: 0.0 * s, y: 12.0 * s), control1: CGPoint(x: 0.43 * s, y: 8.23 * s), control2: CGPoint(x: 0.0 * s, y: 10.06 * s))
                    p.addCurve(to: CGPoint(x: 1.19 * s, y: 17.39 * s), control1: CGPoint(x: 0.0 * s, y: 13.94 * s), control2: CGPoint(x: 0.43 * s, y: 15.77 * s))
                    p.addLine(to: CGPoint(x: 5.19 * s, y: 14.29 * s))
                    p.closeSubpath()
                }
                .fill(AuthBrandColors.googleYellow)

                // Red top arc
                Path { p in
                    p.move(to: CGPoint(x: 12.0 * s, y: 4.76 * s))
                    p.addCurve(to: CGPoint(x: 16.59 * s, y: 6.55 * s), control1: CGPoint(x: 13.76 * s, y: 4.76 * s), control2: CGPoint(x: 15.34 * s, y: 5.37 * s))
                    p.addLine(to: CGPoint(x: 20.03 * s, y: 3.11 * s))
                    p.addCurve(to: CGPoint(x: 12.0 * s, y: 0.0 * s), control1: CGPoint(x: 17.95 * s, y: 1.18 * s), control2: CGPoint(x: 15.23 * s, y: 0.0 * s))
                    p.addCurve(to: CGPoint(x: 1.19 * s, y: 6.61 * s), control1: CGPoint(x: 7.26 * s, y: 0.0 * s), control2: CGPoint(x: 3.17 * s, y: 2.68 * s))
                    p.addLine(to: CGPoint(x: 5.19 * s, y: 9.71 * s))
                    p.addCurve(to: CGPoint(x: 12.0 * s, y: 4.76 * s), control1: CGPoint(x: 6.20 * s, y: 6.88 * s), control2: CGPoint(x: 8.86 * s, y: 4.76 * s))
                    p.closeSubpath()
                }
                .fill(AuthBrandColors.googleRed)
            }
        }
    }
}

private struct AuthSafariSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }

    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}

extension URL: @retroactive Identifiable {
    public var id: String { absoluteString }
}
