import Foundation

enum Signal: Equatable { case off, working, attention }

/// Decides what the light shows for all sessions together.
struct Board {
    struct Result {
        var signal = Signal.off
        var working = 0
        var waiting = 0
        var changes: [String: Session] = [:]     // sessions to store again
        var gone: [String] = []                  // sessions to forget
    }

    static let askDelay = 1.5                    // automatic approvals are quicker than this
    static let glance = 5.0                      // how long to blink when you are already there
    static let workingLimit = 20 * 60.0          // a session silent for longer has probably died
    static let waitingLimit = 60 * 60.0
    static let forgetAfter = 24 * 60 * 60.0

    /// Attention signals that ran while you were away, by session and stamp.
    private var missed: Set<String> = []

    /// - present: you are using the app this session lives in, right now
    /// - alive: the session's process still exists
    /// - interrupted: you stopped the session's last turn
    mutating func evaluate(_ sessions: [String: Session], now: Double,
                           present: (Session) -> Bool, alive: (Session) -> Bool,
                           interrupted: (Session) -> Bool) -> Result {
        var result = Result()
        var current: Set<String> = []

        for (id, session) in sessions {
            let age = now - session.stamp
            func silence(resume: Bool = false) {
                var quiet = session
                quiet.state = .quiet
                quiet.resume = resume
                result.changes[id] = quiet
            }

            switch session.state {
            case .quiet:
                if age > Self.forgetAfter { result.gone.append(id) }

            case .working:
                if age > Self.workingLimit || !alive(session) || interrupted(session) { silence(); continue }
                result.working += 1

            case .asking where age < Self.askDelay:
                if !session.scheduled { result.working += 1 }

            case .asking, .finished:
                if age > Self.waitingLimit { silence(); continue }
                if session.state == .asking, !alive(session) || interrupted(session) { silence(); continue }
                let key = "\(id) \(session.stamp)"
                if present(session) {
                    let shownFor = age - (session.state == .asking ? Self.askDelay : 0)
                    if missed.contains(key) || shownFor >= Self.glance {
                        silence(resume: session.state == .asking)
                        continue
                    }
                } else {
                    current.insert(key)
                }
                result.waiting += 1
            }
        }
        missed = current
        result.signal = result.waiting > 0 ? .attention : result.working > 0 ? .working : .off
        return result
    }
}
