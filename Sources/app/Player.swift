import Foundation

/// Plays the current signal on a thread of its own, which sleeps while there is none.
final class Player {
    private enum Order: Equatable { case play(Signal), quit }

    private let lamp = Lamp()
    private let change = NSCondition()
    private var order = Order.play(.off)
    private let done = DispatchSemaphore(value: 0)

    init() {
        let thread = Thread(block: perform)
        thread.name = "light"
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    var signal: Signal {
        get {
            if case .play(let signal) = current { return signal }
            return .off
        }
        set { give(.play(newValue)) }
    }

    /// Hands the light back to macOS. Returns when that has happened.
    func shutDown() {
        give(.quit)
        _ = done.wait(timeout: .now() + 1)
    }

    private var current: Order {
        change.lock()
        defer { change.unlock() }
        return order
    }

    private func give(_ new: Order) {
        change.lock()
        order = new
        change.broadcast()
        change.unlock()
    }

    private func perform() {
        lamp.findKeyboards()
        lamp.release()                  // in case an earlier run ended badly
        while true {
            let now = current
            switch now {
            case .quit:
                lamp.release()
                done.signal()
                return
            case .play(.off):
                lamp.release()
                rest(during: now, until: .distantFuture)
            case .play(let signal):
                lamp.findKeyboards()    // they come and go
                play(Score.steps(for: signal), during: now)
            }
        }
    }

    /// Repeats the steps for about a minute, or until there is a new order.
    private func play(_ steps: [Step], during now: Order) {
        let length = steps.reduce(0) { $0 + $1.seconds }
        var due = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        for _ in 0..<Int((60 / length).rounded(.up)) {
            for step in steps {
                guard current == now else { return }
                lamp.show(step)
                due += UInt64(step.seconds * 1e9)
                let time = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
                if time > due + 100_000_000 { due = time; continue }       // the Mac was asleep or busy
                guard time < due else { continue }
                let left = Double(due - time) / 1e9
                if left > 0.03 {
                    rest(during: now, until: Date(timeIntervalSinceNow: left))
                } else {
                    var span = timespec(tv_sec: 0, tv_nsec: Int(due - time))
                    nanosleep(&span, nil)
                }
            }
        }
    }

    /// Waits, but not past a new order.
    private func rest(during now: Order, until date: Date) {
        change.lock()
        while order == now, change.wait(until: date) {}
        change.unlock()
    }
}
