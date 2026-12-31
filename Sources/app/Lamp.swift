import Foundation
import IOKit.hidsystem

// Not in Apple's headers. Type 2 is a client that can set properties of a keyboard
// but receives no keystrokes. Taken from pi-caps-blink, see THIRD-PARTY.md.
@_silgen_name("IOHIDEventSystemClientCreateWithType")
private func IOHIDEventSystemClientCreateWithType(
    _ allocator: CFAllocator?, _ type: UInt32, _ attributes: CFDictionary?) -> IOHIDEventSystemClient?

/// The Caps Lock lights of all connected keyboards. Caps Lock itself is left alone.
final class Lamp {
    private struct Keyboard {
        let service: IOHIDServiceClient
        let isBuiltIn: Bool
        var shown: String?

        mutating func set(_ value: String) {
            guard shown != value else { return }
            shown = value
            _ = IOHIDServiceClientSetProperty(service, "HIDCapsLockLED" as CFString, value as CFString)
        }
    }

    private var client: IOHIDEventSystemClient?       // the keyboards work only while it exists
    private var keyboards: [Keyboard] = []

    func findKeyboards() {
        client = IOHIDEventSystemClientCreateWithType(kCFAllocatorDefault, 2, nil)
        let services = client.flatMap(IOHIDEventSystemClientCopyServices) as? [IOHIDServiceClient]
        keyboards = (services ?? []).filter { service in
            // Usage page 1, usage 6 is a keyboard. Virtual ones, such as those of Karabiner
            // and the Touch Bar, have no transport and no light.
            IOHIDServiceClientConformsTo(service, 1, 6) != 0
                && IOHIDServiceClientCopyProperty(service, "Transport" as CFString) is String
        }.map { service in
            let builtIn = IOHIDServiceClientCopyProperty(service, "Built-In" as CFString) as? NSNumber
            return Keyboard(service: service, isBuiltIn: builtIn == 1)
        }
    }

    func show(_ step: Step) {
        for index in keyboards.indices {
            let lit = keyboards[index].isBuiltIn ? step.builtIn : step.external
            keyboards[index].set(lit ? "On" : "Off")
        }
    }

    /// Lets the light mean Caps Lock again.
    func release() {
        for index in keyboards.indices { keyboards[index].set("Auto") }
    }
}
