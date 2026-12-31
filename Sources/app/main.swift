import AppKit

// CapsLamp --login on|off|status and --hooks on|off|status do the same as the
// menu, for scripts. Without them the app starts normally.
func switchFromTerminal(_ name: String, _ isOn: () -> Bool, _ change: (Bool) throws -> Void) {
    let words = CommandLine.arguments
    guard let place = words.firstIndex(of: "--" + name) else { return }
    let wish = words.dropFirst(place + 1).first
    do {
        if wish == "on" || wish == "off" { try change(wish == "on") }
    } catch {
        print("\(name): failed (\(error))")
        exit(1)
    }
    print("\(name): \(isOn() ? "on" : "off")")
    exit(0)
}
switchFromTerminal("login", { LoginItem.isOn }, LoginItem.set)
switchFromTerminal("hooks", { ClaudeSettings.standard.isConnected }) { _ = try ClaudeSettings.standard.connect($0) }

// Two copies would fight over the light.
let copies = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
if copies.contains(where: { $0 != .current }) { exit(0) }

let application = NSApplication.shared      // must exist before the menu bar icon
let controller = Controller()
application.delegate = controller
application.setActivationPolicy(.accessory)
application.run()
