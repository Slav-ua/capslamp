import Foundation

/// The parts of a Claude Code hook event that matter here. Everything else in it,
/// such as commands and their results, is skipped while decoding.
struct HookInput: Decodable {
    struct BackgroundTask: Decodable { var type: String? }

    var event: String
    var session: String
    var agent: String?               // set only inside subagents
    var tool: String?
    var prompt: String?
    var transcript: String?
    var background: [BackgroundTask]?

    enum CodingKeys: String, CodingKey {
        case event = "hook_event_name", session = "session_id", agent = "agent_id", tool = "tool_name"
        case prompt, transcript = "transcript_path", background = "background_tasks"
    }

    /// The session's name, made safe to use as a file name.
    var fileID: String {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-")
        return String(String.UnicodeScalarView(session.unicodeScalars.filter(allowed.contains).prefix(80)))
    }
}
