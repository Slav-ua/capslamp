import Foundation

// Claude Code runs this on its hook events. It must stay silent and always
// succeed: anything printed could end up in the conversation.
func record() throws {
    let environment = ProcessInfo.processInfo.environment
    let event = try FileHandle.standardInput.readToEnd() ?? Data()
    // Headless runs (claude -p, SDK scripts) have nobody looking at them.
    if let entry = environment["CLAUDE_CODE_ENTRYPOINT"], entry.hasPrefix("sdk") { return }

    let input = try JSONDecoder().decode(HookInput.self, from: event)
    let id = input.fileID, store = SessionStore.standard
    if id.isEmpty { return }
    let outcome = HookEvent.apply(
        input, to: store.read(id), now: Date().timeIntervalSince1970,
        host: environment["__CFBundleIdentifier"], pid: environment["CLAUDE_PID"].flatMap(Int32.init))
    switch outcome {
    case .keep: break
    case .remove: store.remove(id)
    case .save(let session): store.write(id, session)
    }
}
try? record()
