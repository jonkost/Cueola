import SwiftUI
import FlowmingoCore

/// The operator's screen: the script edge to edge, and the fifteen controls
/// below it. Upright, three short rows of five; sideways, one row of fifteen,
/// so the script gets the most room either way.
struct OperatorView: View {
    @Bindable var store: PrompterStore

    @State private var showScript = false
    @State private var showSettings = false
    @State private var showKeys = false
    @State private var showLink = false
    private let link = ShowLink.shared
    @State private var askMessage = false
    #if os(iOS)
    @Environment(\.openWindow) private var openWindow
    #endif

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let wide = geo.size.width > geo.size.height
                VStack(spacing: 0) {
                    TalentPreview(store: store)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    ControlDeck(store: store, oneRow: wide,
                                height: wide ? 60 : 50) { ask in
                        if ask == .message { askMessage = true }
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 10)
                    .padding(.bottom, 8)
                }
            }
            .background { FlowmingoBackdrop() }
            .navigationTitle(showTitle)
            .modifier(Subtitle(text: rowWords))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            #endif
            .toolbar { toolbar }
        }
        .preferredColorScheme(.dark)
        .prompterKeys(store, enabled: !windowOpen) { ask in
            if ask == .message { askMessage = true }
        }
        .sheet(isPresented: $showScript) { ScriptSheet(store: store) }
        .sheet(isPresented: $showSettings) { SettingsSheet(store: store) }
        .sheet(isPresented: $showKeys) { KeysSheet() }
        .sheet(isPresented: $showLink) { LinkSheet(link: link) }
        .sheet(isPresented: $askMessage) { MessageSheet(store: store) }
        #if os(iOS)
        .fullScreenCover(isPresented: $store.ownScreenTalent) { OwnScreenTalent(store: store) }
        #endif
    }

    /// The show, or practice.
    private var showTitle: String {
        if link.isLinked { return link.showName.isEmpty ? "Show \(link.code)" : link.showName }
        if link.phase == .linking { return link.message }
        return "Practice"
    }

    /// The row the talent is reading.
    private var rowWords: String {
        guard let row = store.currentRow else { return link.isLinked ? "" : "No show linked" }
        let where_ = row.number.map { "Row \($0)" } ?? "Before row 1"
        return row.name.isEmpty ? where_ : "\(where_): \(row.name)"
    }

    /// An extended display is plugged in and the talent screen is not on it.
    private var needsTalentWindow: Bool {
        store.displayPlugged && !store.externalConnected
    }

    private var windowOpen: Bool {
        showScript || showSettings || showKeys || showLink || askMessage
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            DisplayStatus(store: store) {
                #if os(iOS)
                if needsTalentWindow { openWindow(id: TalentWindow.id) }
                #endif
            }
        }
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

/// The row line under the title, where the system has one (iPadOS 26, macOS 26).
private struct Subtitle: ViewModifier {
    let text: String
    func body(content: Content) -> some View {
        if #available(iOS 26, macOS 26, *), !text.isEmpty {
            content.navigationSubtitle(text)
        } else {
            content
        }
    }
}

/// Where the talent screen is going, at the top left. On an extended display
/// it is also the button that opens the talent window.
private struct DisplayStatus: View {
    let store: PrompterStore
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Circle().fill(color).frame(width: 9, height: 9)
                Text(words).font(.subheadline.weight(.medium))
            }
            .padding(.horizontal, 4)
        }
        .disabled(!(store.displayPlugged && !store.externalConnected))
        .accessibilityLabel(words)
    }

    private var color: Color {
        if store.externalConnected { return .green }
        if store.displayPlugged { return .orange }
        return .secondary
    }

    private var words: String {
        if store.externalConnected { return "On Display" }
        if store.displayPlugged { return store.talentWindowOpen ? "Move to Display" : "Talent Window" }
        return "No Display"
    }
}

/// The three rows of controls, each with its name, like the website's.
private struct ControlDeck: View {
    let store: PrompterStore
    /// Sideways: all fifteen in one row, icon over word. Upright: three rows
    /// of five, icon beside word.
    let oneRow: Bool
    let height: Double
    var onAsk: (Prompter.Ask) -> Void

    var body: some View {
        GlassGroup(spacing: 8) {
            if oneRow {
                // A wider gap between the three groups keeps them apart.
                HStack(spacing: 14) {
                    ForEach(Control.groups, id: \.name) { group in
                        row(group.controls, inline: false)
                    }
                }
            } else {
                VStack(spacing: 8) {
                    ForEach(Control.groups, id: \.name) { group in
                        row(group.controls, inline: true)
                    }
                }
            }
        }
    }

    private func row(_ controls: [Control], inline: Bool) -> some View {
        HStack(spacing: 6) {
            ForEach(controls) { control in
                ControlButton(control: control, store: store, height: height,
                              inline: inline, onAsk: onAsk)
            }
        }
    }
}

/// The talent screen, edge to edge. Laid out 1920 points wide like the
/// display, so the lines break in the same places, and as tall as the room.
private struct TalentPreview: View {
    let store: PrompterStore

    var body: some View {
        GeometryReader { geo in
            let s = geo.size.width / 1920
            TalentView(store: store, role: .preview)
                .frame(width: 1920, height: geo.size.height / max(s, 0.0001))
                .scaleEffect(s, anchor: .topLeading)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
            .clipped()
            .overlay {
                // The edge goes green while the words roll, like a tally.
                Rectangle()
                    .strokeBorder(store.rolling ? GlassLook.roll : Color.clear,
                                  lineWidth: 3)
                    .animation(.easeOut(duration: 0.2), value: store.rolling)
            }
            .overlay(alignment: .topLeading) {
                if let live = store.liveRow {
                    Text("ON AIR  \(live)")
                        .font(.caption.weight(.heavy))
                        .tracking(0.8)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.ptRed, in: Capsule())
                        .padding(14)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityLabel("Picture of the talent screen")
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
/// The iPad itself as the talent screen. The keys and the Stream Deck keep
/// working. Tap the words for a bar of controls and Done; it hides again on
/// its own.
private struct OwnScreenTalent: View {
    let store: PrompterStore
    @State private var showBar = false
    @State private var hideTask: Task<Void, Never>?
    @State private var askMessage = false

    private static let barControls: [Control] = [.prev, .back, .play, .ahead, .next, .slower, .speed, .faster]

    var body: some View {
        TalentView(store: store, role: .ownScreen)
            .ignoresSafeArea()
            .persistentSystemOverlays(.hidden)
            .statusBarHidden()
            .contentShape(Rectangle())
            .onTapGesture { showBar ? hide() : show() }
            .overlay(alignment: .bottom) {
                if showBar {
                    bar
                        .padding(.bottom, 28)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .prompterKeys(store, enabled: !askMessage) { ask in
                if ask == .message { askMessage = true }
            }
            .sheet(isPresented: $askMessage) { MessageSheet(store: store) }
    }

    private var bar: some View {
        GlassGroup(spacing: 10) { HStack(spacing: 10) {
            ForEach(Self.barControls) { control in
                ControlButton(control: control, store: store, height: 64) { ask in
                    if ask == .message { askMessage = true }
                }
                .frame(width: 92)
                .simultaneousGesture(TapGesture().onEnded { show() })
            }
            Button {
                hide()
                store.ownScreenTalent = false
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "checkmark").font(.system(size: 17, weight: .semibold))
                    Text("Done").font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(.white)
                .frame(width: 92, height: 64)
                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: ControlPaint.corner(64), style: .continuous))
            }
            .buttonStyle(.plain)
        } }
        .environment(\.colorScheme, .dark)
    }

    private func show() {
        withAnimation(.snappy) { showBar = true }
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { withAnimation(.snappy) { showBar = false } }
        }
    }

    private func hide() {
        hideTask?.cancel()
        withAnimation(.snappy) { showBar = false }
    }
}
#endif
