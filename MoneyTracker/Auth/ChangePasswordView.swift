import SwiftUI

/// «Cambia password» dentro Impostazioni: password attuale, due volte la nuova, criteri in tempo reale,
/// «Conferma» grigio finché tutto è a posto (poi nero). Per gli account entrati solo con Apple/Google
/// (nessuna password Bucktrail) mostra invece «Imposta una password» via email.
struct ChangePasswordView: View {
    var service: PasswordChanging? = nil          // nil = reale
    var fixtureEmail: String? = nil                // solo per i test e i mockup

    enum Phase { case form, saving, done }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var auth = SupabaseManager.shared

    @State private var current = ""
    @State private var newPassword = ""
    @State private var repeatPassword = ""
    @State private var phase: Phase = .form
    @State private var errorKey: LocalizedStringKey? = nil
    @State private var showReset = false
    @State private var resetEmail = ""
    @State private var resetSent = false
    @State private var socialSent = false

    private var accountEmail: String { auth.userEmail ?? fixtureEmail ?? "" }
    private var hasPassword: Bool { fixtureEmail != nil || auth.userIdentityProviders.isEmpty || auth.userIdentityProviders.contains("email") }
    private var criteria: [Bool] { PasswordPolicy.evaluate(newPassword) }
    private var mismatch: Bool { !repeatPassword.isEmpty && repeatPassword != newPassword }
    private var canConfirm: Bool {
        !current.isEmpty && PasswordPolicy.isValid(newPassword) && newPassword == repeatPassword && phase == .form
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    switch phase {
                    case .done: doneView.transition(.opacity.combined(with: .scale(scale: 0.96)))
                    default: if hasPassword { formView } else { socialView }
                    }
                }
                .padding(.horizontal, DS.Layout.margin)
                .padding(.top, DS.Space.l)
                .padding(.bottom, DS.Space.xxl)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(DS.paper)
            .navigationTitle(Text(hasPassword ? "pwd_title" : "pwd_set_title"))
            .navigationBarTitleDisplayMode(.inline)
            .themedNavBar()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Text("pwd_close") }
                        .accessibilityIdentifier("btn_changePwdClose")
                }
            }
        }
        .alert(Text("pwd_forgot_title"), isPresented: $showReset) {
            if !resetSent {
                TextField("Email", text: $resetEmail)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button { Task { await sendReset() } } label: { Text("pwd_forgot_send") }
                Button(role: .cancel) { } label: { Text("pwd_cancel") }
            } else {
                Button(role: .cancel) { } label: { Text("pwd_close") }
            }
        } message: {
            Text(resetSent ? "pwd_forgot_sent" : "pwd_forgot_msg")
        }
    }

    // MARK: - Form

    private var formView: some View {
        VStack(alignment: .leading, spacing: DS.Space.l) {
            // Password attuale + «Password dimenticata?»
            VStack(alignment: .leading, spacing: DS.Space.xs) {
                label("pwd_current")
                RevealableSecureField(placeholder: "••••••••", text: $current, style: .auth,
                                      accessibilityIdentifier: "field_changePwdCurrent")
                    .onChange(of: current) { _, _ in errorKey = nil }
                Button {
                    resetEmail = accountEmail; resetSent = false; showReset = true
                } label: {
                    Text("pwd_forgot")
                        .scaledFont(size: 13)
                        .italic()
                        .foregroundStyle(DS.smoke)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("btn_changePwdForgot")
            }

            // Nuova password + criteri
            VStack(alignment: .leading, spacing: DS.Space.s) {
                label("pwd_new")
                RevealableSecureField(placeholder: "••••••••", text: $newPassword, style: .auth,
                                      accessibilityIdentifier: "field_changePwdNew")
                    .onChange(of: newPassword) { _, _ in errorKey = nil }
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(PasswordPolicy.criteriaKeys.enumerated()), id: \.offset) { i, key in
                        criterionRow(key: key, ok: criteria[i])
                    }
                }
                .padding(.top, DS.Space.xs)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("changePwd_criteria")
            }

            // Ripeti
            VStack(alignment: .leading, spacing: DS.Space.xs) {
                label("pwd_repeat")
                RevealableSecureField(placeholder: "••••••••", text: $repeatPassword, style: .auth,
                                      accessibilityIdentifier: "field_changePwdRepeat")
                    .overlay(RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(DS.danger.opacity(mismatch ? 0.6 : 0), lineWidth: 1.5)
                        .allowsHitTesting(false))
                    .onChange(of: repeatPassword) { _, _ in errorKey = nil }
                if mismatch {
                    Text("pwd_mismatch").scaledFont(size: 13).foregroundStyle(DS.danger)
                        .transition(.opacity)
                        .accessibilityIdentifier("changePwd_mismatch")
                }
            }

            if let errorKey {
                Text(errorKey).scaledFont(size: 13).foregroundStyle(DS.danger)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("changePwd_error")
            }

            confirmButton
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: mismatch)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: errorKey == nil)
    }

    private func label(_ key: LocalizedStringKey) -> some View {
        Text(key).scaledFont(size: 12, weight: .medium).foregroundStyle(DS.smoke)
    }

    private func criterionRow(key: String, ok: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                .scaledFont(size: 14)
                .symbolEffect(.bounce, options: .nonRepeating, value: ok)
            Text(LocalizedStringKey(key)).scaledFont(size: 13)
            Spacer(minLength: 0)
        }
        .foregroundStyle(ok ? DS.accent : DS.danger)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: ok)
        .accessibilityElement(children: .combine)
        .accessibilityValue(ok ? "✓" : "✕")
    }

    private var confirmButton: some View {
        Button { Task { await save() } } label: {
            ZStack {
                if phase == .saving { ProgressView().tint(DS.paper) }
                else {
                    Text("pwd_confirm").scaledFont(size: 16, weight: .semibold)
                        .foregroundStyle(canConfirm ? DS.paper : DS.smoke)
                }
            }
            .frame(maxWidth: .infinity).frame(height: 50)
            .background(canConfirm || phase == .saving ? DS.ink : DS.fog)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .disabled(!canConfirm)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: canConfirm)
        .accessibilityIdentifier("btn_changePwdConfirm")
    }

    // MARK: - Fatto

    private var doneView: some View {
        VStack(spacing: DS.Space.m) {
            DrawnCheck(reduceMotion: reduceMotion)
                .frame(width: 96, height: 96)
                .padding(.top, DS.Space.xxl)
            Text("pwd_done_title").scaledFont(size: 26, weight: .bold).foregroundStyle(DS.ink)
            Text("pwd_done_body").scaledFont(size: 15).foregroundStyle(DS.smoke).multilineTextAlignment(.center)
            Button { dismiss() } label: {
                Text("pwd_close").scaledFont(size: 16, weight: .semibold).foregroundStyle(DS.paper)
                    .frame(maxWidth: .infinity).frame(height: 50)
                    .background(DS.ink).clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .padding(.top, DS.Space.l)
            .accessibilityIdentifier("btn_changePwdDone")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("changePwd_done")
    }

    // MARK: - Account senza password (Apple / Google)

    private var socialView: some View {
        VStack(spacing: DS.Space.l) {
            Image(systemName: "key.fill").scaledFont(size: 34).foregroundStyle(DS.accent).padding(.top, DS.Space.xl)
            Text("pwd_social_info").scaledFont(size: 15).foregroundStyle(DS.smoke).multilineTextAlignment(.center)
            if socialSent {
                Text("pwd_forgot_sent").scaledFont(size: 14).foregroundStyle(DS.accent).multilineTextAlignment(.center)
            } else {
                Button { Task { try? await auth.resetPassword(email: accountEmail); socialSent = true } } label: {
                    Text("pwd_social_send").scaledFont(size: 16, weight: .semibold).foregroundStyle(DS.paper)
                        .frame(maxWidth: .infinity).frame(height: 50)
                        .background(DS.ink).clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("btn_changePwdSocialSend")
            }
        }
    }

    // MARK: - Azioni

    private func save() async {
        guard canConfirm else { return }
        phase = .saving; errorKey = nil
        do {
            if let service {
                try await service.change(email: accountEmail, current: current, new: newPassword)
            } else {
                try await auth.changePassword(current: current, new: newPassword)
            }
            haptic(.success)
            withAnimation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.8)) { phase = .done }
        } catch {
            phase = .form
            switch (error as? PasswordChangeError) ?? .generic {
            case .wrongCurrent: errorKey = "pwd_wrong_current"
            case .sameAsCurrent: errorKey = "pwd_same_as_old"
            case .network: errorKey = "pwd_error_network"
            case .generic: errorKey = "pwd_error_generic"
            }
        }
    }

    private func sendReset() async {
        guard !resetEmail.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        // Come al login: l'esito è sempre lo stesso, esista o no l'indirizzo (non si rivela chi è iscritto).
        try? await auth.resetPassword(email: resetEmail.trimmingCharacters(in: .whitespaces))
        resetSent = true
        showReset = true
    }
}

/// Cerchio verde con spunta che si disegna da solo.
private struct DrawnCheck: View {
    let reduceMotion: Bool
    @State private var progress: CGFloat = 0
    var body: some View {
        ZStack {
            Circle().fill(DS.accent.opacity(0.12)).scaleEffect(progress == 0 && !reduceMotion ? 0.5 : 1)
            Circle().trim(from: 0, to: progress).stroke(DS.accent, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90)).padding(3)
            CheckShape().trim(from: 0, to: max(0, (progress - 0.45) / 0.55))
                .stroke(DS.accent, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round)).padding(26)
        }
        .onAppear { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.9)) { progress = 1 } }
        .accessibilityHidden(true)
    }
}

private nonisolated struct CheckShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + r.width * 0.05, y: r.minY + r.height * 0.55))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.38, y: r.minY + r.height * 0.88))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.95, y: r.minY + r.height * 0.14))
        return p
    }
}

#if DEBUG
/// Solo per test e mockup (`-UIChangePassword`): password attuale giusta = «Vecchia-1», nessuna rete.
enum ChangePasswordFixture {
    static var isActive: Bool { MoneyTrackerApp.isUITesting && ProcessInfo.processInfo.arguments.contains("-UIChangePassword") }
    static let email = "matteo@esempio.it"
    struct Fake: PasswordChanging {
        func change(email: String, current: String, new: String) async throws {
            try await Task.sleep(for: .milliseconds(400))
            if current != "Vecchia-1" { throw PasswordChangeError.wrongCurrent }
            if new == current { throw PasswordChangeError.sameAsCurrent }
        }
    }
}
#endif
