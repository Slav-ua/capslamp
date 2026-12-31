import Foundation

/// A light pattern, written out as steps that repeat.
struct Step: Equatable {
    var builtIn: Bool
    var external: Bool
    var seconds: Double
}

enum Score {
    static let fade = 0.35              // each fade of the working signal
    static let rest = 0.95              // steady light, and steady dark, between the fades
    static let slice = 1.0 / 60         // one flash while fading
    static let shortest = 0.003         // keyboards need about this long to follow
    static let blink = 0.15
    static let pause = 1.15

    static func steps(for signal: Signal) -> [Step] {
        switch signal {
        case .off:
            return []
        case .attention:
            let lit = Step(builtIn: true, external: true, seconds: blink)
            let gap = Step(builtIn: false, external: false, seconds: blink)
            return [lit, gap, lit, Step(builtIn: false, external: false, seconds: pause)]
        case .working:
            let rise = Array(stride(from: slice / 2, to: fade, by: slice)).map { $0 / fade }
            return joined(rise.flatMap(flash)
                + [Step(builtIn: true, external: true, seconds: rest)]
                + rise.reversed().flatMap(flash)
                + [Step(builtIn: false, external: false, seconds: rest)])
        }
    }

    /// One slice at a brightness from 0 to 1. The light has no levels of its own, so
    /// the built-in keyboard is lit for part of the slice. An external keyboard just
    /// switches halfway through the fade, which keeps its cable free for typing.
    private static func flash(at brightness: Double) -> [Step] {
        let external = brightness >= 0.5
        let lit = slice * brightness * brightness      // squared, to look even to the eye
        if lit < shortest { return [Step(builtIn: false, external: external, seconds: slice)] }
        if slice - lit < shortest { return [Step(builtIn: true, external: external, seconds: slice)] }
        return [Step(builtIn: true, external: external, seconds: lit),
                Step(builtIn: false, external: external, seconds: slice - lit)]
    }

    private static func joined(_ steps: [Step]) -> [Step] {
        steps.reduce(into: []) { result, step in
            if let last = result.last, last.builtIn == step.builtIn, last.external == step.external {
                result[result.count - 1].seconds += step.seconds
            } else {
                result.append(step)
            }
        }
    }
}
