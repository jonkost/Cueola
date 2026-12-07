import SwiftUI
import CueolaCore

@main
struct CueolaApp: App {
    @State private var model = AppModel.launch()

    var body: some Scene {
        WindowGroup("Cueola") {
            RootView(model: model)
                #if os(macOS)
                .frame(minWidth: 420, minHeight: 480)
                .task { await Snapshot.runIfAsked(model: model) }
                #endif
                .task { await model.startTestModeIfAsked() }
        }
        #if os(macOS)
        .defaultSize(width: 1400, height: 860)
        .commands { CommandGroup(replacing: .newItem) {} }
        #endif
    }
}

extension AppModel {
    /// The real cloud, unless test mode is asked for. CUEOLA_DEMO=signin
    /// starts at the sign-in screen with a pretend class; "list" signs in
    /// as a pretend student; "show" also opens a pretend show. The Mac's
    /// picture-taking test mode (CUEOLA_SNAPSHOT) uses the pretend class too.
    static func launch() -> AppModel {
        let env = ProcessInfo.processInfo.environment
        if env["CUEOLA_DEMO"] != nil || env["CUEOLA_SNAPSHOT"] != nil {
            return AppModel(cloud: PretendCloud(takeEvery: env["CUEOLA_SNAPSHOT"] != nil ? 0 : 4), pretend: true)
        }
        return AppModel(cloud: CloudClient(), pretend: false)
    }

    func startTestModeIfAsked() async {
        switch ProcessInfo.processInfo.environment["CUEOLA_DEMO"] {
        case "list": await pretendSignIn(open: nil)
        case "show": await pretendSignIn(open: "CAMPUS7")
        default: break
        }
    }
}

struct RootView: View {
    @Bindable var model: AppModel

    var body: some View {
        Group {
            if model.signedIn {
                ShowsView(model: model)
            } else {
                SignInView(model: model)
            }
        }
        .animation(.default, value: model.signedIn)
    }
}
