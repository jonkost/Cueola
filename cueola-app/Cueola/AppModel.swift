import Foundation
import Observation
import CueolaCore

/// One show on "Your sessions": its code, and its name once read.
struct ShowCard: Identifiable, Equatable {
    enum State: Equatable { case loading, ready, missing, denied, problem(String) }
    var code: String
    var name: String = ""
    var state: State = .loading
    var id: String { code }

    var title: String { name.isEmpty ? (state == .loading ? "Loading…" : "Untitled Show") : name }
    var subtitle: String {
        switch state {
        case .loading, .ready: return code
        case .missing: return "\(code) · This show was removed"
        case .denied: return "\(code) · This sign-in can't open it"
        case .problem(let why): return "\(code) · \(why)"
        }
    }
    var canOpen: Bool { state == .ready }
}

/// The front door: who is signed in, and their shows.
@MainActor
@Observable
final class AppModel {
    enum Role: String, CaseIterable, Identifiable {
        case student = "Student", instructor = "Instructor"
        var id: String { rawValue }
    }

    let cloud: CueolaCloud
    /// Test mode: a pretend class, nothing sent anywhere.
    let pretend: Bool

    private(set) var profile: Profile?
    private(set) var cards: [ShowCard] = []
    var selection: String?
    var signingIn = false
    var problem: String?

    init(cloud: CueolaCloud, pretend: Bool) {
        self.cloud = cloud
        self.pretend = pretend
    }

    var signedIn: Bool { profile != nil }

    func signIn(role: Role, username typed: String, secret: String) async {
        problem = nil
        guard let username = Profile.cleanUsername(typed) else {
            problem = "Type your username, the one you use on cueola.live."
            return
        }
        if role == .student && secret.range(of: "^[0-9]{4,8}$", options: .regularExpression) == nil {
            problem = "Your PIN is the 4 numbers you picked."
            return
        }
        if secret.isEmpty { problem = "Type your password."; return }
        signingIn = true
        defer { signingIn = false }
        do {
            switch role {
            case .student: try await cloud.signInStudent(username: username, pin: secret)
            case .instructor: try await cloud.signInInstructor(username: username, password: secret)
            }
            let record = try await cloud.profile(username: username)
            let p = record.map { Profile(username: username, record: $0) }
                ?? Profile(username: username, fullName: username, isInstructor: role == .instructor)
            guard p.active else {
                cloud.signOut()
                problem = "This profile was turned off by an instructor."
                return
            }
            profile = p
            cards = p.listed.map { ShowCard(code: $0) }
            await loadNames()
        } catch {
            cloud.signOut()
            problem = error.localizedDescription
        }
    }

    func signOut() {
        cloud.signOut()
        profile = nil
        cards = []
        selection = nil
    }

    /// Reads each show's name, a few at a time.
    func loadNames() async {
        await withTaskGroup(of: (String, ShowCard.State, String).self) { group in
            for card in cards {
                group.addTask { await self.peek(card.code) }
            }
            for await (code, state, name) in group {
                if let i = cards.firstIndex(where: { $0.code == code }) {
                    cards[i].state = state
                    cards[i].name = name
                }
            }
        }
    }

    private func peek(_ code: String) async -> (String, ShowCard.State, String) {
        do {
            let record = try await cloud.read(code: code, fields: ["showName", "deletedAt"])
            let show = Show(code: code, record: record)
            return (code, show.deleted ? .missing : .ready, show.name)
        } catch let e as CloudError {
            if e.notFound { return (code, .missing, "") }
            if e.permission { return (code, .denied, "") }
            return (code, .problem(e.message), "")
        } catch {
            return (code, .problem(error.localizedDescription), "")
        }
    }

    /// Join a show by its code: opens it if it is there. (Step 1 does not
    /// add it to the profile yet; that is a write, and step 1 only reads.)
    func join(_ typed: String) async -> String? {
        guard let code = Profile.cleanCode(typed) else { return "A show code is at least 4 letters or numbers." }
        let (_, state, name) = await peek(code)
        switch state {
        case .ready:
            if let i = cards.firstIndex(where: { $0.code == code }) {
                cards[i].state = .ready
                cards[i].name = name
            } else {
                cards.insert(ShowCard(code: code, name: name, state: .ready), at: 0)
            }
            selection = code
            return nil
        case .missing: return "There is no show with code \(code)."
        case .denied: return "This sign-in can't open show \(code)."
        case .problem(let why): return why
        case .loading: return nil
        }
    }

    /// Test mode skips the sign-in screen.
    func pretendSignIn(open code: String?) async {
        await signIn(role: .student, username: "srivera", secret: "1234")
        selection = code
    }
}

/// One open show, kept up to date from the cloud's live line.
@MainActor
@Observable
final class ShowModel {
    let code: String
    private let cloud: CueolaCloud
    private(set) var show: Show?
    /// What the live line is doing, in a few words, or nil when all is well.
    private(set) var status: String? = "Opening…"
    private(set) var gone = false
    private var task: Task<Void, Never>?

    init(code: String, cloud: CueolaCloud) {
        self.code = code
        self.cloud = cloud
    }

    func start() {
        guard task == nil else { return }
        task = Task { await self.run() }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    private func apply(_ record: [String: Any]) {
        let s = Show(code: code, record: record)
        if s.deleted { gone = true; status = "This show was removed."; return }
        show = s
        status = nil
    }

    /// The first copy comes from a plain read (quick), then the live line
    /// keeps it current. When the line drops, it opens again after a short
    /// wait, longer each time, and says so on screen.
    private func run() async {
        do {
            apply(try await cloud.read(code: code, fields: []))
        } catch let e as CloudError where e.notFound || e.permission {
            gone = true
            status = e.message
            return
        } catch {
            status = "Can't reach the cloud. Trying again."
        }
        var wait = 1.0
        while !Task.isCancelled {
            do {
                try await cloud.listen(code: code, fields: []) { [weak self] message in
                    guard let self else { return }
                    if let doc = ListenRequest.document(in: message) {
                        self.apply(FirestoreValue.decodeFields(doc.fields))
                        wait = 1
                    }
                }
            } catch is CancellationError {
                return
            } catch let e as CloudError where e.notFound || e.permission {
                gone = true
                status = e.message
                return
            } catch {
                if show != nil { status = "Reconnecting…" }
            }
            if Task.isCancelled { return }
            try? await Task.sleep(for: .seconds(wait))
            wait = min(wait * 2, 30)
        }
    }
}
