import SwiftUI
import FlowmingoCore

/// The prompter's keys (the same as the website's), for any screen that has
/// the keyboard: the operator screen, the iPad's own talent screen, and the
/// talent window. A Stream Deck sends these keys too.
struct PrompterKeys: ViewModifier {
    let store: PrompterStore
    var enabled = true
    var onAsk: (Prompter.Ask) -> Void = { _ in }
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        content
            .focusable()
            .focusEffectDisabled()
            .focused($focused)
            .onAppear { focused = enabled }
            .onChange(of: enabled) { _, on in focused = on }
            .onKeyPress(phases: [.down, .up]) { press in
                guard enabled, let control = KeyMap.control(for: press) else { return .ignored }
                let down = press.phase == .down
                if !down && !control.isHold { return .handled }
                if let ask = store.press(control, down: down) { onAsk(ask) }
                return .handled
            }
    }
}

extension View {
    func prompterKeys(_ store: PrompterStore, enabled: Bool = true,
                      onAsk: @escaping (Prompter.Ask) -> Void = { _ in }) -> some View {
        modifier(PrompterKeys(store: store, enabled: enabled, onAsk: onAsk))
    }
}

#if os(iOS)
import UIKit

/// The talent screen as its own window, for an extended display. On the iPad
/// it says how to move it; once it sits on the display it is just the words,
/// filling the display at the display's own resolution.
struct TalentWindow: View {
    static let id = "talent"
    let store: PrompterStore
    @State private var onDisplay = false
    @State private var scene: UIWindowScene?

    var body: some View {
        ZStack {
            Color.black
            TalentView(store: store, role: onDisplay ? .external : .preview)
            if !onDisplay { howTo }
        }
        .ignoresSafeArea()
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .background(ScreenProbe { screen, windowScene in
            scene = windowScene
            let there = screen != nil && screen !== DisplayWatcher.ownScreen
            if there != onDisplay { onDisplay = there }
        })
        .onChange(of: onDisplay) { _, there in
            store.externalConnected = there
            if there { scene?.screen.overscanCompensation = .none }
        }
        .onAppear { store.talentWindowOpen = true }
        .onDisappear {
            store.talentWindowOpen = false
            if onDisplay { store.externalConnected = false }
        }
        .prompterKeys(store)
    }

    /// Shown only while the window is still on the iPad.
    private var howTo: some View {
        VStack(spacing: 18) {
            Image(systemName: "rectangle.on.rectangle")
                .font(.system(size: 44, weight: .regular))
                .foregroundStyle(.secondary)
            Text("Talent Screen")
                .font(.largeTitle.bold())
            Text("Drag this window onto the display, then make it full screen with the window buttons at its top left. It fills the display, and the controls stay on the iPad.")
                .font(.title3)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 520)
            Button("Close This Window") {
                if let session = scene?.session {
                    UIApplication.shared.requestSceneSessionDestruction(session, options: nil)
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
        .padding(40)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .padding(40)
        .environment(\.colorScheme, .dark)
    }
}

/// Reports which screen a window is on, and again whenever it moves.
struct ScreenProbe: UIViewRepresentable {
    var changed: (UIScreen?, UIWindowScene?) -> Void

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.changed = changed
        return view
    }

    func updateUIView(_ view: ProbeView, context: Context) { view.changed = changed }

    final class ProbeView: UIView {
        var changed: (UIScreen?, UIWindowScene?) -> Void = { _, _ in }
        private var timer: Timer?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            timer?.invalidate()
            timer = nil
            report()
            guard window != nil else { return }
            // A window dragged to another display keeps its view; look again
            // every half second.
            timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.report() }
            }
        }

        private func report() {
            let scene = window?.windowScene
            changed(scene?.screen, scene)
        }
    }
}
#endif
