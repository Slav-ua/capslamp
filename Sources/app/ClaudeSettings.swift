import Foundation
import JavaScriptCore

/// Adds CapsLamp's hooks to Claude Code's settings file, or takes them out.
///
/// The file is edited by JavaScript because Claude Code writes it that way too:
/// the order and layout of everything else stay exactly as they were.
struct ClaudeSettings {
    enum Problem: Error { case noClaudeCode, unreadable, unexpected, notSaved, movedApp }

    let file: URL
    let command: String

    init(file: URL, program: String) {
        self.file = file.resolvingSymlinksInPath()
        let plain = program.range(of: "^[A-Za-z0-9/._-]+$", options: .regularExpression) != nil
        let quoted = plain ? program : "'" + program.replacingOccurrences(of: "'", with: "'\\''") + "'"
        command = "[ -x \(quoted) ] && \(quoted) || true"     // silent if the app is gone
    }

    static var standard: ClaudeSettings {
        let test = ProcessInfo.processInfo.environment["CAPSLAMP_CLAUDE_SETTINGS"]
        let file = test.map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/settings.json")
        return ClaudeSettings(file: file, program: Bundle.main.bundlePath + "/Contents/MacOS/capslamp-hook")
    }

    var isConnected: Bool {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return false }
        return (try? Self.run("connected", [text, command]))?.toBool() ?? false
    }

    /// Returns the copy of the old file, or nil if nothing had to change.
    @discardableResult
    func connect(_ on: Bool) throws -> URL? {
        // A downloaded app that was never moved runs from a temporary place.
        if on, command.contains("/AppTranslocation/") || command.contains("/Volumes/") { throw Problem.movedApp }
        let files = FileManager.default
        guard files.fileExists(atPath: file.deletingLastPathComponent().path) else { throw Problem.noClaudeCode }

        let exists = files.fileExists(atPath: file.path)
        var old = "{}\n"
        if exists {
            guard let text = try? String(contentsOf: file, encoding: .utf8) else { throw Problem.unreadable }
            old = text
        }
        guard let new = try Self.run("change", [old, command, on]).toString() else { throw Problem.unexpected }
        if new == old { return nil }

        let mode = (try? files.attributesOfItem(atPath: file.path))?[.posixPermissions] ?? 0o600
        func save(_ text: String, _ url: URL) throws {
            guard files.createFile(atPath: url.path, contents: Data(text.utf8),
                                   attributes: [.posixPermissions: mode]) else { throw Problem.notSaved }
        }
        var backup: URL?
        if exists {
            let time = DateFormatter()
            time.locale = Locale(identifier: "en_US_POSIX")
            time.dateFormat = "yyyyMMdd-HHmmss"
            let base = file.path + ".before-capslamp-" + time.string(from: Date())
            let free = ([base] + (2...99).map { "\(base)-\($0)" }).first { !files.fileExists(atPath: $0) }
            guard let path = free else { throw Problem.notSaved }
            backup = URL(fileURLWithPath: path)
            try save(old, backup!)
        }
        let draft = URL(fileURLWithPath: file.path + ".capslamp-new")
        try save(new, draft)
        guard rename(draft.path, file.path) == 0 else { throw Problem.notSaved }
        return backup
    }

    private static func run(_ function: String, _ arguments: [Any]) throws -> JSValue {
        guard let context = JSContext() else { throw Problem.unexpected }
        context.evaluateScript(script)
        guard let value = context.objectForKeyedSubscript(function)?.call(withArguments: arguments),
              context.exception == nil else {
            throw context.exception?.toString().contains("SyntaxError") == true ? Problem.unreadable : Problem.unexpected
        }
        return value
    }

    private static let script = """
    const wanted = {
      UserPromptSubmit: "", PreToolUse: "AskUserQuestion|ExitPlanMode", PermissionRequest: "",
      PostToolUse: "", PostToolUseFailure: "", Stop: "", StopFailure: "", SessionEnd: ""
    };
    const isObject = x => typeof x === "object" && x !== null && !Array.isArray(x);
    const isOurs = hook => isObject(hook) && String(hook.command).includes("capslamp-hook");

    function connected(text, command) {
      const hooks = JSON.parse(text).hooks || {};
      return Object.keys(wanted).every(event => (hooks[event] || []).some(group =>
        (group.matcher || "") === wanted[event] && (group.hooks || []).some(hook => hook.command === command)));
    }

    function change(text, command, on) {
      const settings = JSON.parse(text);
      if (!isObject(settings)) throw new Error("settings");
      const hadHooks = settings.hooks !== undefined;
      if (!hadHooks) settings.hooks = {};
      const hooks = settings.hooks;
      if (!isObject(hooks)) throw new Error("hooks");

      for (const event of Object.keys(hooks)) {
        if (!Array.isArray(hooks[event])) throw new Error(event);
        const groups = [];
        for (const group of hooks[event]) {
          const others = isObject(group) && Array.isArray(group.hooks) ? group.hooks.filter(h => !isOurs(h)) : null;
          if (others === null || others.length === group.hooks.length) groups.push(group);
          else if (others.length > 0) groups.push({ ...group, hooks: others });
        }
        if (groups.length > 0 || hooks[event].length === 0) hooks[event] = groups;
        else delete hooks[event];
      }
      if (on) for (const event of Object.keys(wanted)) {
        const group = wanted[event] ? { matcher: wanted[event] } : {};
        group.hooks = [{ type: "command", command: command, timeout: 5 }];
        hooks[event] = (hooks[event] || []).concat([group]);
      }
      if (Object.keys(hooks).length === 0) delete settings.hooks;

      const indent = (text.match(/^[ \\t]+(?=")/m) || ["  "])[0];
      return JSON.stringify(settings, null, indent) + (text.endsWith("\\n") ? "\\n" : "");
    }
    """
}
