import Foundation
import CueolaCore

/// Test mode's cloud: a pretend class with three shows, kept in memory.
/// Nothing leaves the device. While a show is open, the pretend director
/// takes the next row every few seconds, so the on-air row moves the way it
/// does in a real show.
@MainActor
final class PretendCloud: CueolaCloud {
    var takeEvery: Double
    private var shows: [String: [String: Any]] = PretendCloud.sampleShows()
    /// The open live lines, by show code.
    private var listeners: [String: @MainActor ([String: Any]) -> Void] = [:]

    init(takeEvery: Double = 4) { self.takeEvery = takeEvery }

    func signInStudent(username: String, pin: String) async throws {
        try await Task.sleep(for: .milliseconds(300))
        guard pin == "1234" else { throw CloudError(message: "That username or PIN is not right.") }
    }

    func signInInstructor(username: String, password: String) async throws {
        try await Task.sleep(for: .milliseconds(300))
        guard !password.isEmpty else { throw CloudError(message: "That username or password is not right.") }
    }

    func signOut() {}

    func profile(username: String) async throws -> [String: Any]? {
        ["username": username, "fullName": "Sam Rivera", "role": "student",
         "sessions": ["CAMPUS7", "MORNING2", "GONE01"]]
    }

    func read(code: String, fields: [String]) async throws -> [String: Any] {
        try await Task.sleep(for: .milliseconds(150))
        guard let show = shows[code] else { throw CloudError(message: "There is no show with code \(code).", notFound: true) }
        return fields.isEmpty ? show : show.filter { fields.contains($0.key) }
    }

    func listen(code: String, fields: [String], onMessage: @escaping @MainActor ([String: Any]) -> Void) async throws {
        guard shows[code] != nil else { throw CloudError(message: "There is no show with code \(code).", notFound: true) }
        listeners[code] = onMessage
        defer { listeners[code] = nil }
        send(code)
        while !Task.isCancelled {
            try await Task.sleep(for: .seconds(takeEvery > 0 ? takeEvery : 3600))
            if takeEvery > 0 { take(code) }
        }
    }

    /// Hands the show to its open line, in the same written form the real
    /// cloud sends.
    private func send(_ code: String) {
        guard let show = shows[code], let listener = listeners[code] else { return }
        let written = FirestoreValue.encode(show)["mapValue"] as? [String: Any]
        listener(["documentChange": ["document": ["fields": written?["fields"] ?? [:]]]])
    }

    /// Exactly what a TAKE does to the record: the next row that can be
    /// taken goes on air and the sequence number goes up by one.
    func take(_ code: String) {
        guard var show = shows[code] else { return }
        let beats = (show["beats"] as? [[String: Any]]) ?? []
        var live = (show["live"] as? [String: Any]) ?? [:]
        let now = Int(Wire.number(live["idx"]) ?? -1)
        var next = now + 1
        while next < beats.count, beats[next]["style"] as? String == "segment" || beats[next]["disabled"] as? Bool == true { next += 1 }
        if next >= beats.count { next = -1 }
        live["idx"] = next
        live["seq"] = Int(Wire.number(live["seq"]) ?? 0) + 1
        show["live"] = live
        shows[code] = show
        send(code)
    }

    static func sampleShows() -> [String: [String: Any]] {
        func cue(_ on: String, _ off: String = "", note: String = "") -> [String: Any] { ["on": on, "off": off, "notes": note] }
        let campus: [[String: Any]] = [
            ["id": 1, "style": "segment", "info": "Open", "notes": "Cold open and headlines"],
            ["id": 2, "style": "timed", "info": "Cold open", "min": 0, "sec": 45, "notes": "Host on the desk",
             "cues": ["video": cue("Ready CAM 1", "Take CAM 1"), "audio": cue("Host mic", "Go host mic"),
                      "lighting": cue("Desk wash", "Go LQ 1"),
                      "script": ["text": "Good evening, and welcome to Campus News.\nTonight: three big stories.", "scriptType": "Script"]]],
            ["id": 3, "style": "timed", "info": "Open titles", "min": 0, "sec": 20,
             "cues": ["video": cue("Ready VT 1", "Take VT 1"), "playback": cue("Roll open titles", "Out at 0:20"),
                      "audio": cue("Music bed", "Go music", note: "Fade under the host")]],
            ["id": 4, "style": "segment", "info": "News"],
            ["id": 5, "style": "timed", "info": "Top story", "min": 2, "sec": 30, "notes": "Two-shot, then CAM 2",
             "cues": ["video": cue("Ready CAM 2", "Take CAM 2"), "gfx": cue("Lower third: Sam Rivera", "Insert L3"),
                      "script": ["text": "Our top story tonight comes from the library.\nThe new studio opens Monday.\nStudents can book it online.", "scriptType": "Script"]]],
            ["id": 6, "style": "timed", "info": "Old weather bit", "min": 1, "sec": 0, "disabled": true],
            ["id": 7, "style": "timed", "info": "Interview", "min": 4, "sec": 0,
             "cues": ["video": cue("Ready CAM 3", "Take CAM 3"), "audio": cue("Guest mic", "Go guest mic"),
                      "script": ["dialogueNote": "Host and guest talk about the studio", "scriptType": "Dialogue"]]],
            ["id": 8, "style": "segment", "info": "Close"],
            ["id": 9, "style": "timed", "info": "Goodnight", "min": 0, "sec": 30,
             "cues": ["video": cue("Ready CAM 1", "Take CAM 1"), "gfx": cue("Credits", "Insert credits"),
                      "lighting": cue("Fade to black", "Go LQ 9")]],
        ]
        return [
            "CAMPUS7": ["showName": "Campus News", "startTime": "18:00", "beats": campus, "live": ["idx": 2, "seq": 4]],
            "MORNING2": ["showName": "Morning Show", "startTime": "9:00 AM", "beats": Array(campus.prefix(3)), "live": ["idx": -1, "seq": 0]],
        ]
    }
}
