import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

@main
struct FlowmingoApp: App {
    #if os(iOS)
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    #else
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var appDelegate
    #endif

    @State private var store = PrompterStore.shared

    var body: some Scene {
        WindowGroup("Flowmingo") {
            OperatorView(store: store)
                #if os(macOS)
                .frame(minWidth: 760, minHeight: 600)
                .onChange(of: store.autoExternal) { MacTalentScreen.shared.update() }
                .task { await Snapshot.runIfAsked(store: store) }
                #endif
        }
        #if os(macOS)
        .defaultSize(width: 1100, height: 820)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
        #endif

        #if os(iOS)
        // Extended display: the talent screen as its own window. Move it onto
        // the display and make it full screen; it then fills the display.
        WindowGroup("Talent Screen", id: TalentWindow.id) {
            TalentWindow(store: store)
        }
        #endif
    }
}

#if os(iOS)

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // A prompter must never go to sleep in the middle of a read.
        application.isIdleTimerDisabled = true
        DisplayWatcher.shared.start()
        return true
    }

    func application(_ application: UIApplication,
                     configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if session.role == .windowExternalDisplayNonInteractive {
            let config = UISceneConfiguration(name: "Talent Screen", sessionRole: session.role)
            config.delegateClass = ExternalTalentScene.self
            return config
        }
        return UISceneConfiguration(name: nil, sessionRole: session.role)
    }
}

/// A display plugged into the iPad and mirroring it. The talent screen takes
/// the whole display by itself, at the display's own resolution; the operator
/// controls stay on the iPad.
final class ExternalTalentScene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        // Edge to edge: no black border shrinking the picture on a TV.
        windowScene.screen.overscanCompensation = .none
        let store = PrompterStore.shared
        let window = UIWindow(windowScene: windowScene)
        let host = UIHostingController(rootView: TalentView(store: store, role: .external).ignoresSafeArea())
        host.view.backgroundColor = .black
        window.rootViewController = host
        window.isHidden = false
        self.window = window
        store.ownScreenTalent = false
        store.externalConnected = true
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        window = nil
        PrompterStore.shared.externalConnected = false
        DisplayWatcher.shared.check()
    }
}

/// Notices a display being plugged in or pulled out. A mirrored display gets
/// the talent screen by itself (above); an extended one needs the talent
/// window, so the operator screen offers it.
@MainActor
final class DisplayWatcher {
    static let shared = DisplayWatcher()

    func start() {
        for name in [UIScreen.didConnectNotification, UIScreen.didDisconnectNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { DisplayWatcher.shared.check() }
            }
        }
        check()
    }

    func check() {
        PrompterStore.shared.displayPlugged = UIScreen.screens.count > 1
    }

    /// The iPad's own screen.
    static var ownScreen: UIScreen? { UIScreen.screens.first }
}

#else

final class MacAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        MacTalentScreen.shared.start()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

/// A second display on the Mac. The talent screen fills it by itself; the
/// operator window stays on the Mac's own screen (the one with the menu bar).
@MainActor
final class MacTalentScreen {
    static let shared = MacTalentScreen()
    private var window: NSWindow?

    func start() {
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { MacTalentScreen.shared.update() }
        }
        update()
    }

    func update() {
        let store = PrompterStore.shared
        let others = NSScreen.screens.dropFirst()
        guard store.autoExternal, let screen = others.last else {
            window?.orderOut(nil)
            window = nil
            if store.externalConnected { store.externalConnected = false }
            return
        }
        let w = window ?? makeWindow(store: store)
        w.setFrame(screen.frame, display: true)
        w.orderFrontRegardless()
        window = w
        if !store.externalConnected { store.externalConnected = true }
    }

    private func makeWindow(store: PrompterStore) -> NSWindow {
        let w = NSWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.backgroundColor = .black
        // Above the second screen's menu bar: the whole screen is the talent's.
        w.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 1)
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        w.title = "Talent Screen"
        w.contentView = NSHostingView(rootView: TalentView(store: store, role: .external))
        return w
    }
}

#endif
