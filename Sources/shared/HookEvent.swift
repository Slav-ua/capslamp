import Foundation

/// Turns one Claude Code hook event into the new state of its session.
enum HookEvent {
    enum Outcome: Equatable { case keep, remove, save(Session) }

    static func apply(_ input: HookInput, to old: Session?, now: Double,
                      host: String?, pid: Int32?) -> Outcome {
        let agent = input.agent, tool = input.tool
        var next = old ?? Session(state: .quiet, stamp: now)
        next.stamp = now
        next.host = host ?? next.host
        next.pid = pid ?? next.pid
        next.transcript = input.transcript ?? next.transcript
        next.resume = false

        func save(_ state: Session.State) -> Outcome {
            next.state = state
            if state != .asking { next.askAgent = nil; next.askTool = nil }
            return .save(next)
        }
        /// Scheduled tasks run unseen, so their work is not shown.
        func busy() -> Outcome { save(next.scheduled ? .quiet : .working) }

        switch input.event {
        case "UserPromptSubmit":
            guard agent == nil else { return .keep }
            switch origin(of: input.prompt ?? "") {
            case .scheduledTask: next.scheduled = true
            case .person: next.scheduled = false
            case .automatic: break                       // stays what it was
            }
            return busy()

        case "PreToolUse":                               // hooked only for questions to the user
            guard tool == "AskUserQuestion" || tool == "ExitPlanMode" else { return .keep }
            next.askAgent = agent; next.askTool = tool
            return save(.asking)

        case "PermissionRequest":
            next.askAgent = agent; next.askTool = tool
            return save(.asking)

        case "PostToolUse", "PostToolUseFailure":
            if let old = old, old.state == .asking {
                // Another tool running in parallel doesn't answer the question.
                return old.askAgent == agent && old.askTool == tool ? busy() : .keep
            }
            if agent != nil {
                // A background subagent must not bring a finished turn back.
                guard let old = old, old.state == .working || old.resume else { return .keep }
            }
            return busy()

        case "Stop":
            guard agent == nil else { return .keep }
            let agentsRunning = (input.background ?? []).contains {
                ["subagent", "workflow", "teammate"].contains($0.type)
            }
            if agentsRunning { return busy() }           // Claude will continue by itself
            return save(next.scheduled ? .quiet : .finished)

        case "StopFailure":
            guard agent == nil else { return .keep }
            return save(next.scheduled ? .quiet : .finished)

        case "SessionEnd":
            return .remove

        default:
            return .keep
        }
    }

    enum Origin { case person, scheduledTask, automatic }

    static func origin(of prompt: String) -> Origin {
        var text = Substring(prompt).drop { $0.isWhitespace }
        while text.hasPrefix("<system-reminder>"), let end = text.range(of: "</system-reminder>") {
            text = text[end.upperBound...].drop { $0.isWhitespace }
        }
        if text.hasPrefix("<scheduled-task") { return .scheduledTask }
        if text.hasPrefix("<task-notification") { return .automatic }
        return .person
    }
}
