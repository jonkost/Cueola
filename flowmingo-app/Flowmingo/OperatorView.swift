import SwiftUI
import FlowmingoCore

/// The operator's screen: a picture of what the talent sees, and the fifteen
/// controls below it in three rows of five.
struct OperatorView: View {
    @Bindable var store: PrompterStore

    @State private var showScript = false
    @State private var showSettings = false
    @State private var showKeys = false
    @State private var showLink = false
    private let link = ShowLink.shared
    @State private var askMessage = false
    @State private var messageDraft = ""
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let controlHeight = min(92, max(58, (geo.size.height * 0.42 - 60) / 3))
                VStack(spacing: 14) {
                    StatusLine(store: store, link: link)
                    TalentPreview(store: store)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    ControlGrid(store: store, height: controlHeight) { ask in
                        if ask == .message { messageDraft = ""; askMessage = true }
                    }
                }
                .padding(20)
            }
            .navigationTitle("Flowmingo")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { toolbar }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear { focused = true }
        .onKeyPress(phases: [.down, .up]) { press in
            guard let control = KeyMap.control(for: press) else { return .ignored }
            let down = press.phase == .down
            if !down && !control.isHold { return .handled }
            if let ask = store.press(control, down: down), ask == .message {
                messageDraft = ""
                askMessage = true
            }
            return .handled
        }
        .sheet(isPresented: $showScript) { ScriptSheet(store: store) }
        .sheet(isPresented: $showSettings) { SettingsSheet(store: store) }
        .sheet(isPresented: $showKeys) { KeysSheet() }
        .sheet(isPresented: $showLink) { LinkSheet(link: link) }
        .alert("Message for the talent", isPresented: $askMessage) {
            TextField("A few words", text: $messageDraft)
            Button("Cancel", role: .cancel) {}
            Button("Send") { store.sendMessage(messageDraft) }
        } message: {
            Text("It shows at the top right of the talent screen until you press Message or Clear.")
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $store.ownScreenTalent) { OwnScreenTalent(store: store) }
        #endif
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button { showLink = true } label: {
                Label(link.isLinked ? "Show \(link.code)" : "Link a Show", systemImage: "dot.radiowaves.left.and.right")
            }
            Button { showScript = true } label: { Label("Script", systemImage: "doc.text") }
                .disabled(link.isLinked)
            #if os(iOS)
            Button { store.ownScreenTalent = true } label: { Label("Read on This iPad", systemImage: "ipad.landscape") }
                .disabled(store.externalConnected)
            #endif
            Button { showKeys = true } label: { Label("Keys", systemImage: "keyboard") }
            Button { showSettings = true } label: { Label("Settings", systemImage: "gearshape") }
        }
    }
}

/// The show, the row the talent is reading, and where the talent screen is
/// going.
private struct StatusLine: View {
    let store: PrompterStore
    let link: ShowLink

    var body: some View {
        HStack(spacing: 12) {
            if link.isLinked {
                Text(link.showName.isEmpty ? "Show \(link.code)" : link.showName).font(.headline)
                if let live = store.liveRow {
                    Text("ON AIR \(live)")
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.ptRed, in: Capsule())
                }
            } else {
                Text(link.phase == .linking ? link.message : "Practice: no show linked")
                    .font(.headline)
                    .foregroundStyle(link.phase == .trouble ? Color.orange : Color.primary)
            }
            if let row = store.currentRow {
                Text(row.number.map { "Reading row \($0)" } ?? "Before row 1")
                    .foregroundStyle(.secondary)
                if !row.name.isEmpty {
                    Text(row.name).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Circle()
                .fill(store.externalConnected ? Color.green : Color.secondary.opacity(0.5))
                .frame(width: 9, height: 9)
            Text(store.externalConnected
                 ? "The talent screen is on the monitor"
                 : "No monitor. Plug one in and the talent screen goes there.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
    }
}

/// A small copy of the talent screen, kept at 16 by 9.
private struct TalentPreview: View {
    let store: PrompterStore

    var body: some View {
        // Laid out at a 1080p monitor's full size, then shrunk, so the lines
        // break in the same places as on the monitor.
        GeometryReader { geo in
            TalentView(store: store, role: .preview)
                .frame(width: 1920, height: 1080)
                .scaleEffect(geo.size.width / 1920, anchor: .topLeading)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12)))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityLabel("Picture of the talent screen")
    }
}

/// The fifteen controls: Roll, Place and speed, On screen.
struct ControlGrid: View {
    let store: PrompterStore
    let height: Double
    var onAsk: (Prompter.Ask) -> Void

    var body: some View {
        Grid(horizontalSpacing: 10, verticalSpacing: 10) {
            ForEach(Control.groups, id: \.name) { group in
                GridRow {
                    ForEach(group.controls) { control in
                        ControlButton(control: control, store: store, height: height, onAsk: onAsk)
                    }
                }
            }
        }
    }
}

/// The same keys as the website's prompter.
enum KeyMap {
    static func control(for press: KeyPress) -> Control? {
        switch press.key {
        case .upArrow: return .prev
        case .downArrow: return .next
        case .leftArrow: return .back
        case .rightArrow: return .ahead
        case .space: return .play
        case .escape: return .clear
        default: break
        }
        guard press.modifiers.isEmpty || press.modifiers == .shift else { return nil }
        switch press.characters.lowercased() {
        case "t": return .top
        case "f": return .follow
        case "[": return .slower
        case "]": return .faster
        case "c": return .clock
        case "s": return .slate
        case "m": return .message
        case "w": return .wrap
        default: return nil
        }
    }
}

#if os(iOS)
/// The iPad itself as the talent screen. Tap once for the Done button.
private struct OwnScreenTalent: View {
    let store: PrompterStore
    @State private var showDone = false

    var body: some View {
        TalentView(store: store, role: .ownScreen)
            .ignoresSafeArea()
            .persistentSystemOverlays(.hidden)
            .statusBarHidden()
            .contentShape(Rectangle())
            .onTapGesture { withAnimation { showDone.toggle() } }
            .overlay(alignment: .topTrailing) {
                if showDone {
                    Button("Done") { store.ownScreenTalent = false }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .padding(24)
                }
            }
    }
}
#endif
