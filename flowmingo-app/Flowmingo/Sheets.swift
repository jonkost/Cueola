import SwiftUI
import FlowmingoCore

/// The same settings as the website's prompter Settings sheet. A look set
/// here stays on this device; the show's operator can change it too.
struct SettingsSheet: View {
    @Bindable var store: PrompterStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Look") {
                    Picker("Theme", selection: $store.look.theme) {
                        ForEach(TalentTheme.all, id: \.name) { t in Text(t.label).tag(t.name) }
                    }
                    LabeledContent("Text size") {
                        HStack {
                            Slider(value: $store.look.size, in: Look.sizeMin...Look.sizeMax, step: 4)
                            Text("\(Int(store.look.size))").monospacedDigit().frame(width: 40, alignment: .trailing)
                        }
                    }
                    Picker("Align", selection: $store.look.align) {
                        Text("Left").tag(Look.Align.left)
                        Text("Center").tag(Look.Align.center)
                        Text("Right").tag(Look.Align.right)
                    }
                    .pickerStyle(.segmented)
                    Picker("Width", selection: $store.look.width) {
                        Text("Narrow").tag(Look.Width.narrow)
                        Text("Normal").tag(Look.Width.normal)
                        Text("Wide").tag(Look.Width.wide)
                    }
                    .pickerStyle(.segmented)
                    Picker("Read line", selection: $store.look.readLine) {
                        Text("Center").tag(Look.ReadLine.center)
                        Text("High").tag(Look.ReadLine.high)
                    }
                    .pickerStyle(.segmented)
                    Toggle("Mirror for the glass", isOn: $store.look.mirror)
                    Toggle("Next and Holding at the bottom", isOn: $store.look.rowInfo)
                    Toggle("Outrangutan clip clock", isOn: $store.showPlaybackClock)
                }
                #if os(iOS)
                Section {
                    Text("Plug a display into the iPad. The talent screen fills the whole display, at its full resolution, and the controls stay here.")
                    Text("Mirrored display: the talent screen goes there by itself.")
                        .foregroundStyle(.secondary)
                    Text("Extended display: tap Talent Window at the top, drag the window onto the display, and make it full screen.")
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Display")
                }
                #else
                Section {
                    Toggle("Send the talent screen to a second display by itself", isOn: $store.autoExternal)
                } header: {
                    Text("Display")
                } footer: {
                    Text("Plug in a second display. The talent screen fills it and the controls stay on this Mac's screen.")
                }
                #endif
            }
            .formStyle(.grouped)
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .frame(minWidth: 480, minHeight: 520)
    }
}

/// Link to a show: sign in the way the website's front door does, then type
/// the show code. The script comes from the rundown by itself.
struct LinkSheet: View {
    let link: ShowLink
    @Environment(\.dismiss) private var dismiss

    @AppStorage("link.username") private var username = ""
    @AppStorage("link.instructor") private var instructor = false
    @AppStorage("flowmingo.lastShow") private var code = ""
    @State private var secret = ""
    @State private var working = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Sign in as", selection: $instructor) {
                        Text("Student").tag(false)
                        Text("Instructor").tag(true)
                    }
                    .pickerStyle(.segmented)
                    TextField("Username", text: $username)
                        .textContentType(.username)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                    SecureField(instructor ? "Password" : "4 digit PIN", text: $secret)
                    TextField("Show code", text: $code)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.characters)
                        #endif
                } footer: {
                    Text("The script comes from the rundown. The director's TAKE, the operator and KeyWi Bird drive this prompter through the show.")
                }
                if link.phase == .trouble {
                    Section {
                        Label(link.message, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                }
                if link.isLinked {
                    Section {
                        Button("Leave Show \(link.code)", role: .destructive) {
                            link.leave()
                            dismiss()
                        }
                    } footer: {
                        Text("The script stays. You run it from here.")
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Link a Show")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(working ? "Linking" : "Link") {
                        working = true
                        Task {
                            await link.link(username: username, secret: secret, instructor: instructor, code: code)
                            working = false
                            secret = ""
                            if link.isLinked { dismiss() }
                        }
                    }
                    .disabled(working || username.isEmpty || code.isEmpty || (secret.isEmpty && !link.cloud.isSignedIn))
                }
            }
        }
        .frame(minWidth: 440, minHeight: 420)
    }
}

/// The keyboard keys, the same as the website's prompter.
struct KeysSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(Control.groups, id: \.name) { group in
                    Section(group.name) {
                        ForEach(group.controls.filter { !$0.key.isEmpty }) { c in
                            HStack(alignment: .firstTextBaseline) {
                                Text(c.key)
                                    .font(.body.monospaced().weight(.semibold))
                                    .frame(width: 64, alignment: .leading)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(c.label)
                                    Text(c.does).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Keys")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .frame(minWidth: 420, minHeight: 520)
    }
}

/// A message for the talent: a big box to type in, the last few messages
/// one tap away, and what is on screen now.
struct MessageSheet: View {
    let store: PrompterStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @FocusState private var typing: Bool
    @AppStorage("recentMessages") private var recentRaw = ""

    private var recent: [String] { recentRaw.split(separator: "\n").map(String.init) }
    private var words: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("A few words", text: $draft, axis: .vertical)
                        .font(.title2.weight(.semibold))
                        .lineLimit(3...6)
                        .focused($typing)
                        .submitLabel(.send)
                        .onSubmit(send)
                        .padding(.vertical, 8)
                } footer: {
                    Text("It shows at the top right of the talent screen until you press Message or Clear.")
                }

                if !recent.isEmpty {
                    Section("Recent") {
                        ForEach(recent, id: \.self) { old in
                            Button { draft = old; send() } label: {
                                Label(old, systemImage: "arrow.uturn.backward.circle")
                                    .font(.body)
                                    .foregroundStyle(.primary)
                            }
                        }
                    }
                }

                if let now = store.message {
                    Section("On the talent screen now") {
                        Text(now).font(.body.weight(.semibold))
                        Button("Take It Down", role: .destructive) {
                            store.sendMessage("")
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle("Message for the Talent")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Send", action: send).disabled(words.isEmpty)
                }
            }
        }
        .frame(minWidth: 520, minHeight: 420)
        .task {
            // Once the window has slid up, the cursor goes in the box.
            try? await Task.sleep(for: .milliseconds(400))
            typing = true
        }
    }

    private func send() {
        guard !words.isEmpty else { return }
        store.sendMessage(words)
        var list = recent.filter { $0 != words }
        list.insert(words, at: 0)
        recentRaw = list.prefix(5).joined(separator: "\n")
        dismiss()
    }
}
