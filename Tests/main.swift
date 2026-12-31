import Foundation

var failures = 0, checks = 0
func expect(_ ok: Bool, _ what: String) { checks += 1; if !ok { failures += 1; print("FAIL:", what) } }

/// Feeds events to one session and returns its state afterwards.
func play(_ events: [[String: Any]], from start: Session? = nil) -> Session? {
    var session = start, time = 1000.0
    for event in events {
        time += 1
        let data = try! JSONSerialization.data(withJSONObject: event.merging(["session_id": "t"]) { a, _ in a })
        let input = try! JSONDecoder().decode(HookInput.self, from: data)
        switch HookEvent.apply(input, to: session, now: time, host: "app", pid: 1) {
        case .keep: break
        case .remove: session = nil
        case .save(let new): session = new
        }
    }
    return session
}
func e(_ name: String, _ more: [String: Any] = [:]) -> [String: Any] {
    more.merging(["hook_event_name": name]) { a, _ in a }
}
let person = e("UserPromptSubmit", ["prompt": "привіт"])
let task = e("UserPromptSubmit", ["prompt": "<system-reminder>x</system-reminder>\n<scheduled-task name=\"a\">"])
let note = e("UserPromptSubmit", ["prompt": "<task-notification>done"])
let bash = ["tool_name": "Bash"], edit = ["tool_name": "Edit"]

expect(play([person])?.state == .working, "prompt means working")
expect(play([person, e("Stop")])?.state == .finished, "stop means finished")
expect(play([person, e("Stop", ["background_tasks": [["type": "subagent"]]])])?.state == .working, "waiting for a subagent is work")
expect(play([person, e("Stop", ["background_tasks": [["type": "shell"]]])])?.state == .finished, "a dev server doesn't hide the end")
expect(play([person, e("PermissionRequest", bash)])?.state == .asking, "permission means asking")
expect(play([person, e("PermissionRequest", bash), e("PostToolUse", edit)])?.state == .asking, "parallel tool keeps the question")
expect(play([person, e("PermissionRequest", bash), e("PostToolUse", bash)])?.state == .working, "answered question")
expect(play([person, e("PermissionRequest", ["tool_name": "Bash", "agent_id": "s"]), e("PostToolUse", bash)])?.state == .asking, "subagent question survives main tool")
expect(play([person, e("PreToolUse", ["tool_name": "AskUserQuestion"])])?.state == .asking, "question to the user")
expect(play([person, e("PreToolUse", bash)])?.state == .working, "ordinary tool is no question")
expect(play([task])?.state == .quiet, "scheduled task is quiet")
expect(play([task, e("PostToolUse", bash), e("Stop")])?.state == .quiet, "scheduled task ends quietly")
expect(play([task, note, e("Stop")])?.state == .quiet, "scheduled task stays quiet after a notification")
expect(play([task, e("PermissionRequest", bash)])?.state == .asking, "scheduled task may ask")
expect(play([task, e("Stop"), person, e("Stop")])?.state == .finished, "a person took over the scheduled session")
expect(play([person, e("Stop"), e("PostToolUse", ["tool_name": "Bash", "agent_id": "s"])])?.state == .finished, "subagent doesn't revive a finished turn")
expect(play([person, e("SessionEnd")]) == nil, "session end forgets")

func board(_ s: Session, at age: Double, present: Bool = false, alive: Bool = true, stopped: Bool = false,
           using b: inout Board) -> Board.Result {
    b.evaluate(["a": s], now: s.stamp + age, present: { _ in present }, alive: { _ in alive }, interrupted: { _ in stopped })
}
func fresh(_ state: Session.State) -> Session { Session(state: state, stamp: 5000) }
var b = Board()
expect(board(fresh(.working), at: 1, using: &b).signal == .working, "working pulses")
expect(board(fresh(.working), at: 1, stopped: true, using: &b).signal == .off, "Esc turns it off")
expect(board(fresh(.working), at: 1, alive: false, using: &b).signal == .off, "dead process turns it off")
expect(board(fresh(.working), at: 1201, using: &b).signal == .off, "silent for 20 minutes")
expect(board(fresh(.asking), at: 1, using: &b).signal == .working, "automatic approval doesn't blink")
expect(board(fresh(.asking), at: 2, using: &b).signal == .attention, "question blinks")
b = Board()
expect(board(fresh(.finished), at: 1, present: true, using: &b).signal == .attention, "short signal when present")
expect(board(fresh(.finished), at: 6, present: true, using: &b).changes["a"]?.state == .quiet, "ends after a glance")
b = Board()
expect(board(fresh(.finished), at: 300, using: &b).signal == .attention, "keeps blinking while away")
expect(board(fresh(.finished), at: 301, present: true, using: &b).signal == .off, "coming back ends it")
b = Board()
_ = board(fresh(.asking), at: 100, using: &b)
expect(board(fresh(.asking), at: 101, present: true, using: &b).changes["a"]?.resume == true, "seen question can resume")
let many = b.evaluate(["w": fresh(.working), "f": fresh(.finished)], now: 5002, present: { _ in false }, alive: { _ in true }, interrupted: { _ in false })
expect(many.signal == .attention && many.working == 1 && many.waiting == 1, "waiting outranks working")

let log = NSTemporaryDirectory() + "capslamp-test.jsonl"
func logged(_ lines: [String]) -> Bool { try! lines.joined(separator: "\n").write(toFile: log, atomically: true, encoding: .utf8); return Transcript.endsWithInterrupt(log) }
let esc = #"{"type":"user","message":{"content":[{"type":"text","text":"[Request interrupted by user for tool use]"}]}}"#
expect(logged([esc, #"{"type":"last-prompt"}"#]), "finds the Esc marker")
expect(!logged([esc, #"{"type":"user","message":{"content":"далі"}}"#]), "a new prompt cancels the marker")
try? FileManager.default.removeItem(atPath: log)
let odd = #"{"hook_event_name":"PostToolUse","session_id":"../a b/ї1","tool_input":{"x":[1]},"tool_response":"y"}"#
expect(try! JSONDecoder().decode(HookInput.self, from: Data(odd.utf8)).fileID == "ab1", "session name is safe as a file name")

// Light patterns
let breath = Score.steps(for: .working), double = Score.steps(for: .attention)
expect(breath.allSatisfy { $0.seconds >= Score.shortest - 1e-9 }, "no flash is too short for the keyboard")
expect(abs(breath.reduce(0) { $0 + $1.seconds } - 2 * (Score.fade + Score.rest)) < 0.001, "working signal has the right length")
expect(breath.count < 80, "working signal switches rarely")
let switches = zip(breath, breath.dropFirst() + breath.prefix(1)).filter { $0.external != $1.external }.count
expect(switches == 2, "external keyboard switches twice per pulse")
expect(double.filter { $0.builtIn && $0.external }.count == 2, "waiting signal blinks twice")
expect(Score.steps(for: .off).isEmpty, "no signal, no steps")

// Claude Code's settings
let folder = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("capslamp-tests-\(getpid())")
try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
let file = folder.appendingPathComponent("settings.json")
let settings = ClaudeSettings(file: file, program: "/Applications/CapsLamp.app/Contents/MacOS/capslamp-hook")
func content() -> String { try! String(contentsOf: file, encoding: .utf8) }
func trial(_ text: String) -> Bool {
    try! text.write(to: file, atomically: true, encoding: .utf8)
    chmod(file.path, 0o600)
    guard let copy = try? settings.connect(true), settings.isConnected, content() != text,
          try! String(contentsOf: copy, encoding: .utf8) == text,
          try! settings.connect(true) == nil else { return false }
    let mode = try! FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as! Int
    return mode == 0o600 && (try? settings.connect(false)) != nil && !settings.isConnected && content() == text
}
let theirs = """
{
  "zebra": "їжак / \\"цитата\\"",
  "hooks": {
    "Stop": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "other"
          }
        ]
      }
    ],
    "Notification": []
  },
  "alpha": 1.5
}
"""
expect(trial(theirs), "connect and disconnect restore the file exactly")
expect(trial(theirs.replacingOccurrences(of: "  ", with: "\t") + "\n"), "tabs and the last line break survive")
expect(trial("{}\n"), "settings without hooks")
for bad in ["{ oops", "[]", #"{"hooks": []}"#, #"{"hooks": {"Stop": {}}}"#] {
    try! bad.write(to: file, atomically: true, encoding: .utf8)
    expect((try? settings.connect(true)) == nil && content() == bad, "leaves alone: \(bad)")
}
try! FileManager.default.removeItem(at: file)
expect(try! settings.connect(true) == nil && settings.isConnected, "creates missing settings")
let spaced = ClaudeSettings(file: file, program: "/My Apps/it's/capslamp-hook")
expect(spaced.command == #"[ -x '/My Apps/it'\''s/capslamp-hook' ] && '/My Apps/it'\''s/capslamp-hook' || true"#, "quotes odd paths")
expect((try? ClaudeSettings(file: file, program: "/private/AppTranslocation/x/capslamp-hook").connect(true)) == nil, "refuses a temporary place")
try! FileManager.default.removeItem(at: folder)

print("\(checks - failures) of \(checks) checks passed"); exit(failures == 0 ? 0 : 1)
