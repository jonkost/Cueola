import SwiftUI
import FlowmingoCore

/// Type or paste the script.
struct ScriptSheet: View {
    let store: PrompterStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 10) {
                Text("A line like [3] Weather starts row 3. Words in [square brackets] are directions: the talent sees them small and does not read them.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                TextEditor(text: $draft)
                    .font(.body)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                Text("\(Script.rows(draft).count) rows, \(Script.wordCount(draft)) words")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(20)
            .navigationTitle("Script")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Use Script") {
                        store.setScript(draft)
                        dismiss()
                    }
                }
            }
        }
        .frame(minWidth: 560, minHeight: 480)
        .onAppear { draft = store.scriptText }
    }
}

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
                    Text("Plug a monitor into the iPad. The talent screen goes to it and the controls stay here.")
                    Text("If Stage Manager is on, the monitor becomes a second desk instead. Turn Stage Manager off in Control Center.")
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Monitor")
                }
                #else
                Section {
                    Toggle("Send the talent screen to a second display by itself", isOn: $store.autoExternal)
                } header: {
                    Text("Monitor")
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
