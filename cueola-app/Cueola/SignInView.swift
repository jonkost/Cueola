import SwiftUI
import CueolaCore

/// The front door: a student signs in with a username and PIN, an
/// instructor with a username and password, the same as cueola.live.
struct SignInView: View {
    @Bindable var model: AppModel
    @State private var role: AppModel.Role = .student
    @State private var username = ""
    @State private var secret = ""
    @FocusState private var focus: Field?

    enum Field { case username, secret }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                VStack(spacing: 10) {
                    Image(systemName: "list.bullet.rectangle.portrait.fill")
                        .font(.system(size: 52))
                        .foregroundStyle(.red)
                        .accessibilityHidden(true)
                    Text("Cueola")
                        .font(.largeTitle.bold())
                    Text("Sign in to see your shows.")
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 40)

                VStack(alignment: .leading, spacing: 16) {
                    Picker("I am", selection: $role) {
                        ForEach(AppModel.Role.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                    .onChange(of: role) { secret = ""; model.problem = nil }

                    VStack(spacing: 0) {
                        TextField("Username", text: $username)
                            .textContentType(.username)
                            .autocorrectionDisabled()
                            #if os(iOS)
                            .textInputAutocapitalization(.never)
                            #endif
                            .focused($focus, equals: .username)
                            .submitLabel(.next)
                            .onSubmit { focus = .secret }
                            .fieldRow()
                        Divider().padding(.leading, 14)
                        SecureField(role == .student ? "PIN" : "Password", text: $secret)
                            .textContentType(.password)
                            #if os(iOS)
                            .keyboardType(role == .student ? .numberPad : .default)
                            #endif
                            .focused($focus, equals: .secret)
                            .submitLabel(.go)
                            .onSubmit(signIn)
                            .fieldRow()
                    }
                    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10))

                    if let problem = model.problem {
                        Label(problem, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                            .font(.callout)
                    }

                    Button(action: signIn) {
                        Group {
                            if model.signingIn { ProgressView().controlSize(.small) } else { Text("Sign In") }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.roundedRectangle)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.signingIn || username.isEmpty || secret.isEmpty)

                    Text(role == .student
                         ? "Use the username and 4 number PIN you made on cueola.live."
                         : "Use your instructor username and password.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .multilineTextAlignment(.center)

                    if model.pretend {
                        Label("Test mode: a pretend class. Any username, PIN 1234.", systemImage: "testtube.2")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
                .frame(maxWidth: 380)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .onAppear { focus = .username }
        // Signed in: put the keyboard away so it does not stay over the show.
        .onDisappear { focus = nil }
    }

    private func signIn() {
        guard !model.signingIn, !username.isEmpty, !secret.isEmpty else { return }
        Task { await model.signIn(role: role, username: username, secret: secret) }
    }
}

private extension View {
    /// One row of the grouped sign-in box, the size of a Settings row.
    func fieldRow() -> some View {
        self
            .textFieldStyle(.plain)
            .font(.body)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
    }
}
