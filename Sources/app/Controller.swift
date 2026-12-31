import AppKit
import ServiceManagement

enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }
    static func set(_ on: Bool) throws {
        on ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister()
    }
}

/// Text in the user's language. The English text is the key.
func tr(_ text: String, _ values: CVarArg...) -> String {
    String(format: Bundle.main.localizedString(forKey: text, value: nil, table: nil), arguments: values)
}

/// Follows the sessions, picks the signal and owns the menu.
final class Controller: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let store = SessionStore.standard
    private let player = Player()
    private var board = Board()
    private var summary = Board.Result()
    private var preview: Signal?
    private var isEnabled = UserDefaults.standard.object(forKey: "enabled") as? Bool ?? true

    private let icon = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var sources: [DispatchSourceProtocol] = []       // the clock and the quit signals
    private var wakefulness: NSObjectProtocol?

    func applicationDidFinishLaunching(_: Notification) {
        // Without this, macOS slows down apps that have no window.
        wakefulness = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: "Following Claude Code sessions")
        silence { $0.state == .finished }                    // old news from before the start

        icon.menu = NSMenu()
        icon.menu?.delegate = self
        drawIcon()

        let clock = DispatchSource.makeTimerSource(queue: .main)
        clock.schedule(deadline: .now(), repeating: .milliseconds(500), leeway: .milliseconds(150))
        clock.setEventHandler { [unowned self] in look() }
        sources = [clock] + [SIGTERM, SIGINT].map(quitOn)
        sources.forEach { $0.activate() }
    }

    func applicationWillTerminate(_: Notification) { player.shutDown() }

    /// A plain kill would leave the light as it happens to be.
    private func quitOn(_ code: Int32) -> DispatchSourceProtocol {
        signal(code, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: code, queue: .main)
        source.setEventHandler(handler: quit)
        return source
    }

    // MARK: Sessions

    private func look() {
        let sessions = store.all()
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let anyInput = CGEventType(rawValue: ~0)!
        let isHere = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput) < 60

        summary = board.evaluate(
            sessions, now: Date().timeIntervalSince1970,
            present: { isHere && $0.host != nil && $0.host == front },
            alive: { session in session.pid.map { kill($0, 0) == 0 || errno != ESRCH } ?? true },
            interrupted: wasInterrupted)
        for (id, session) in summary.changes where store.read(id) == sessions[id] { store.write(id, session) }
        summary.gone.forEach(store.remove)

        // While Caps Lock is on, the light keeps its normal meaning.
        let capsLock = CGEventSource.flagsState(.combinedSessionState).contains(.maskAlphaShift)
        let wanted = preview ?? (isEnabled && !capsLock ? summary.signal : .off)
        if player.signal != wanted { player.signal = wanted }
    }

    /// Reads the log only if it changed since the last hook event.
    private func wasInterrupted(_ session: Session) -> Bool {
        guard let path = session.transcript, Date().timeIntervalSince1970 - session.stamp > 3 else { return false }
        let details = try? FileManager.default.attributesOfItem(atPath: path)
        guard let changed = details?[.modificationDate] as? Date,
              changed.timeIntervalSince1970 > session.stamp else { return false }
        return Transcript.endsWithInterrupt(path)
    }

    private func silence(_ which: (Session) -> Bool) {
        for (id, var session) in store.all() where which(session) {
            session.resume = session.state == .asking
            session.state = .quiet
            store.write(id, session)
        }
    }

    // MARK: Menu

    private func drawIcon() {
        let picture = NSImage(systemSymbolName: isEnabled ? "capslock.fill" : "capslock", accessibilityDescription: "CapsLamp")
        picture?.isTemplate = true
        icon.button?.image = picture
        icon.button?.appearsDisabled = !isEnabled
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        let isConnected = ClaudeSettings.standard.isConnected
        let status = isConnected ? tr("Working: %d · Waiting for you: %d", summary.working, summary.waiting)
                                 : tr("Not connected to Claude Code")
        menu.items = [
            NSMenuItem(title: status, action: nil, keyEquivalent: ""), .separator(),
            entry("Light on", #selector(toggleLight), ticked: isEnabled),
        ]
        if summary.waiting > 0 { menu.items.append(entry("Dismiss signal", #selector(dismissSignal))) }
        menu.items += [
            entry("Show the “working” signal (6 s)", #selector(previewWorking)),
            entry("Show the “waiting for you” signal (6 s)", #selector(previewWaiting)), .separator(),
            entry("Connect to Claude Code", #selector(toggleHooks), ticked: isConnected),
            entry("Start at login", #selector(toggleLogin), ticked: LoginItem.isOn), .separator(),
            entry("Quit CapsLamp", #selector(quit)),
        ]
    }

    private func entry(_ title: String, _ action: Selector, ticked: Bool = false) -> NSMenuItem {
        let item = NSMenuItem(title: tr(title), action: action, keyEquivalent: "")
        item.target = self
        item.state = ticked ? .on : .off
        return item
    }

    @objc private func toggleLight() {
        isEnabled.toggle()
        UserDefaults.standard.set(isEnabled, forKey: "enabled")
        drawIcon()
    }

    @objc private func dismissSignal() { silence { $0.state == .finished || $0.state == .asking } }

    @objc private func previewWorking() { show(.working) }
    @objc private func previewWaiting() { show(.attention) }
    private func show(_ signal: Signal) {
        preview = signal
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in self?.preview = nil }
    }

    @objc private func toggleHooks() {
        let settings = ClaudeSettings.standard, connecting = !settings.isConnected
        do {
            let copy = try settings.connect(connecting)
            tell(tr(connecting ? "Connected to Claude Code" : "Disconnected from Claude Code"),
                 copy.map { tr("Your previous settings are saved as %@.", $0.lastPathComponent) } ?? "")
        } catch {
            let reason: String
            switch error as? ClaudeSettings.Problem {
            case .noClaudeCode: reason = tr("There is no .claude folder in your home folder. Start Claude Code once, then try again.")
            case .movedApp: reason = tr("Move CapsLamp to the Applications folder first and open it from there.")
            case .unreadable: reason = tr("The settings file is not valid JSON, so it was left alone.")
            case .unexpected: reason = tr("The hooks in the settings file have an unknown form, so it was left alone.")
            default: reason = tr("The settings file could not be saved.")
            }
            tell(tr("Claude Code’s settings were not changed"), reason)
        }
    }

    @objc private func toggleLogin() {
        do { try LoginItem.set(!LoginItem.isOn) } catch {
            tell(tr("macOS did not change this setting"), error.localizedDescription)
        }
    }

    @objc private func quit() { NSApp.terminate(nil) }

    private func tell(_ title: String, _ text: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
