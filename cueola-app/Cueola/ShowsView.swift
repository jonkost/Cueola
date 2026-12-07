import SwiftUI
import CueolaCore

/// "Your sessions" beside the open show. On iPhone the list comes first and
/// a show opens over it; on iPad and Mac they sit side by side.
struct ShowsView: View {
    @Bindable var model: AppModel
    @State private var joining = false
    @State private var columns = NavigationSplitViewVisibility.automatic

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            List(selection: $model.selection) {
                Section {
                    if model.cards.isEmpty {
                        Text("No shows on your profile yet. Join one with its code.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(model.cards) { card in
                        ShowCardRow(card: card)
                            .tag(card.code)
                            .disabled(!card.canOpen)
                    }
                } header: {
                    Text("Your Sessions")
                }
            }
            .navigationTitle(model.profile.map { "Hi, \($0.firstName)" } ?? "Cueola")
            #if os(macOS)
            .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 340)
            #endif
            .refreshable { await model.loadNames() }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { joining = true } label: { Label("Join a Show", systemImage: "plus") }
                        .help("Open a show by its code")
                }
                ToolbarItem(placement: .automatic) {
                    Menu {
                        if let p = model.profile {
                            Text("\(p.fullName) (@\(p.username))")
                            Text(p.isInstructor ? "Instructor" : "Student")
                        }
                        Divider()
                        Button("Sign Out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) { model.signOut() }
                    } label: {
                        Label("Account", systemImage: "person.crop.circle")
                    }
                }
            }
        } detail: {
            if let code = model.selection {
                RundownScreen(code: code, cloud: model.cloud)
                    .id(code)
            } else {
                ContentUnavailableView("Pick a Show", systemImage: "list.bullet.rectangle",
                                       description: Text("Choose one of your sessions, or join one with its code."))
            }
        }
        .sheet(isPresented: $joining) { JoinSheet(model: model) }
    }
}

struct ShowCardRow: View {
    let card: ShowCard

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(card.canOpen ? Color.accentColor : .secondary)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(card.title).font(.headline)
                Text(card.subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private var icon: String {
        switch card.state {
        case .loading: return "hourglass"
        case .ready: return "list.bullet.rectangle.portrait"
        case .missing: return "trash"
        case .denied: return "lock"
        case .problem: return "exclamationmark.triangle"
        }
    }
}

/// Join a show with the code the instructor gave the class.
struct JoinSheet: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var problem: String?
    @State private var working = false
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Show code", text: $code)
                        .font(.title2.weight(.semibold).monospaced())
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.characters)
                        #endif
                        .focused($focused)
                        .onSubmit(join)
                } footer: {
                    if let problem {
                        Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                    } else {
                        Text("The code your instructor gave the class, like CAMPUS7.")
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Join a Show")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Join", action: join).disabled(code.isEmpty || working)
                }
            }
        }
        #if os(macOS)
        .frame(width: 420, height: 220)
        #endif
        .presentationDetents([.medium])
        .task {
            try? await Task.sleep(for: .milliseconds(400))
            focused = true
        }
    }

    private func join() {
        guard !code.isEmpty, !working else { return }
        working = true
        Task {
            problem = await model.join(code)
            working = false
            if problem == nil { dismiss() }
        }
    }
}
