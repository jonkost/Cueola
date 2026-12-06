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

struct SettingsSheet: View {
    @Bindable var store: PrompterStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Talent screen") {
                    LabeledContent("Text size") {
                        HStack {
                            Slider(value: $store.textSize, in: 48...160, step: 4)
                            Text("\(Int(store.textSize))").monospacedDigit().frame(width: 40, alignment: .trailing)
                        }
                    }
                    LabeledContent("Read line") {
                        HStack {
                            Slider(value: $store.readLine, in: 0.15...0.6, step: 0.01)
                            Text("\(Int(store.readLine * 100))%").monospacedDigit().frame(width: 40, alignment: .trailing)
                        }
                    }
                    Toggle("Mirror for the glass", isOn: $store.mirror)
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
        .frame(minWidth: 480, minHeight: 420)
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
