import Foundation

/// What one Claude Code session is doing. The hook writes it, the app reads it.
struct Session: Codable, Equatable {
    enum State: String, Codable {
        case working    // the agent is busy
        case asking     // the agent waits for an answer
        case finished   // the turn ended and nobody has looked yet
        case quiet      // nothing to show
    }
    var state: State
    var stamp: Double                // when the state was last confirmed
    var scheduled = false            // started by a scheduled task: only questions count
    var resume = false               // quiet because a question was seen; the next tool result means work
    var host: String?                // bundle id of the app the session lives in
    var pid: Int32?                  // the Claude Code process
    var transcript: String?
    var askAgent: String?            // which agent asked, and about which tool
    var askTool: String?
}

/// One small file per session.
struct SessionStore {
    let folder: URL

    static var standard: SessionStore {
        let base: URL
        if let test = ProcessInfo.processInfo.environment["CAPSLAMP_HOME"] {
            base = URL(fileURLWithPath: test)
        } else {
            base = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/CapsLamp")
        }
        return SessionStore(folder: base.appendingPathComponent("sessions"))
    }

    private func file(_ id: String) -> URL { folder.appendingPathComponent(id + ".json") }

    func read(_ id: String) -> Session? {
        guard let data = try? Data(contentsOf: file(id)) else { return nil }
        return try? JSONDecoder().decode(Session.self, from: data)
    }

    func write(_ id: String, _ session: Session) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(session) else { return }
        try? data.write(to: file(id), options: .atomic)
    }

    func remove(_ id: String) { try? FileManager.default.removeItem(at: file(id)) }

    func all() -> [String: Session] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        var result: [String: Session] = [:]
        for name in names where name.hasSuffix(".json") {
            let id = String(name.dropLast(5))
            if let session = read(id) { result[id] = session }
        }
        return result
    }
}
