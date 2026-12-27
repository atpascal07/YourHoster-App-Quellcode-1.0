import SwiftUI

/// Login-Screen: E-Mail + Passwort, zweite Stufe für den 2FA-Code
/// (HTTP 202), Links zu „Passwort vergessen“/„Konto erstellen“ –
/// Logik identisch zum Login der Flutter-App.
struct LoginView: View {
    @ObservedObject var session: Session

    @State private var email = ""
    @State private var password = ""
    @State private var code = ""
    @FocusState private var focused: Field?

    private enum Field { case email, password, code }

    private var webOriginBase: String { webOrigin(of: session.api.baseUrl) }

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 20) {
                    Spacer(minLength: 40)

                    VStack(spacing: 6) {
                        Image(systemName: "server.rack")
                            .scaledFont(44, weight: .semibold)
                            .foregroundStyle(Brand.accent)
                        Text("Your Hoster")
                            .font(.title.bold())
                        Text("Melde dich mit deinem Konto an")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.bottom, 12)

                    VStack(spacing: 14) {
                        TextField("E-Mail", text: $email)
                            .textContentType(.username)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($focused, equals: .email)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 48)
                            .background(Color(.secondarySystemBackground),
                                        in: RoundedRectangle(cornerRadius: Brand.radiusField))

                        SecureField("Passwort", text: $password)
                            .textContentType(.password)
                            .focused($focused, equals: .password)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 48)
                            .background(Color(.secondarySystemBackground),
                                        in: RoundedRectangle(cornerRadius: Brand.radiusField))

                        if session.twoFactorPending {
                            TextField("2FA-Code", text: $code)
                                .textContentType(.oneTimeCode)
                                .keyboardType(.numberPad)
                                .focused($focused, equals: .code)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 48)
                                .background(Color(.secondarySystemBackground),
                                            in: RoundedRectangle(cornerRadius: Brand.radiusField))
                            Text("Das Panel hat einen Bestätigungscode angefordert.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        if let error = session.error {
                            Text(error)
                                .font(.footnote)
                                .foregroundStyle(Brand.error)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        Button {
                            Task { await submit() }
                        } label: {
                            HStack {
                                if session.loading {
                                    ProgressView().tint(.white)
                                } else {
                                    Text(session.twoFactorPending ? "Bestätigen" : "Anmelden")
                                        .fontWeight(.semibold)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 48)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Brand.accent)
                        .controlSize(.large)
                        .disabled(session.loading
                            || email.isEmpty || password.isEmpty
                            || (session.twoFactorPending && code.isEmpty))
                    }

                    VStack(spacing: 10) {
                        HStack {
                            Rectangle().fill(Color(.separator)).frame(height: 1)
                            Text("oder").font(.footnote).foregroundStyle(.secondary)
                            Rectangle().fill(Color(.separator)).frame(height: 1)
                        }
                        ssoButton("google", "Mit Google anmelden", system: "g.circle.fill")
                        ssoButton("discord", "Mit Discord anmelden", system: "message.circle.fill")
                        ssoButton("apple", "Mit Apple anmelden", system: "apple.logo")
                        Text("Öffnet kurz den Browser, danach geht es zurück in die App.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    HStack(spacing: 24) {
                        Button("Passwort vergessen?") {
                            openWeb("/forgot-password")
                        }
                        Button("Konto erstellen") {
                            openWeb("/register")
                        }
                    }
                    .font(.footnote)
                    .tint(Brand.accentText)

                    Spacer(minLength: 40)
                }
                .padding(.horizontal, 24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .onSubmit { Task { await submit() } }
    }

    private func submit() async {
        // die Return-Taste umgeht .disabled: nicht doppelt anmelden, nicht leer abschicken
        guard !session.loading, !email.isEmpty, !password.isEmpty,
              !(session.twoFactorPending && code.isEmpty) else { return }
        focused = nil
        let ok = await session.login(
            email: email,
            password: password,
            code: session.twoFactorPending ? code : nil
        )
        if ok {
            email = ""
            password = ""
            code = ""
        }
    }

    private func ssoButton(_ provider: String, _ title: String, system: String) -> some View {
        Button {
            Task { _ = await session.loginWithBrowser(provider: provider) }
        } label: {
            Label(title, systemImage: system)
                .fontWeight(.semibold)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 48)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .disabled(session.loading)
    }

    private func openWeb(_ path: String) {
        guard let url = URL(string: webOriginBase + path) else { return }
        UIApplication.shared.open(url)
    }
}
