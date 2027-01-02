import SwiftUI

/// Who moves the red thread beside the newest block. Without one it is still.
struct ThreadVoice: Equatable {
    /// Loudness now, 0 to 1. Nil: nobody measures here (another phone translates).
    var level: (() -> Double)?
    var moves = true
    /// It hangs loose.
    var paused = false

    /// The loudness is asked when the thread is drawn; it draws nothing else anew.
    static func == (a: ThreadVoice, b: ThreadVoice) -> Bool {
        a.moves == b.moves && a.paused == b.paused && (a.level == nil) == (b.level == nil)
    }
}

private struct ThreadVoiceKey: EnvironmentKey {
    static let defaultValue: ThreadVoice? = nil
}

extension EnvironmentValues {
    var threadVoice: ThreadVoice? {
        get { self[ThreadVoiceKey.self] }
        set { self[ThreadVoiceKey.self] = newValue }
    }
}

/// The thread beside one line of the khutbah. The lines of a block are rows of
/// their own in the list, so each draws its piece: it is fastened where two rows
/// meet, and only the block has open ends. Never changes the height of the row.
struct BlockThread: View {
    let place: BlockPlace
    @Environment(\.threadVoice) private var voice
    @State private var trail = InkLevelTrail()

    private var paused: Bool { voice?.paused ?? false }

    var body: some View {
        Group {
            if place.new {
                InkClock(runs: !paused && voice?.moves ?? false) { time in
                    BlockWool(slack: paused ? 1 : 0, level: now(time), time: time, place: place)
                        .animation(.easeOut(duration: 0.9), value: paused)
                }
            } else {
                BlockWool(slack: 0, level: 0, time: 0, place: place)
            }
        }
        .frame(width: 26)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func now(_ time: Double) -> Double {
        guard let voice, voice.moves, !voice.paused else { return 0 }
        guard let level = voice.level else { return 0.5 * InkThreadMath.breath(time) }
        trail.add(level(), at: time)
        return trail.level(at: time)
    }
}

private struct BlockWool: View, Animatable {
    var slack: Double
    let level: Double
    let time: Double
    let place: BlockPlace

    var animatableData: Double {
        get { slack }
        set { slack = newValue }
    }

    /// From the edge of a block to its open end.
    private static let end = 8.0
    /// Drawn on beyond the row, where the next piece takes over.
    private static let over = 24.0

    var body: some View {
        let slack = self.slack, level = self.level, time = self.time, place = self.place
        Canvas { g, size in
            let top = place.first ? Self.end : 0
            let bottom = place.last ? Self.end : 0
            let length = Double(size.height) - top - bottom
            guard length > 4 else { return }
            let before = place.first ? 0 : Self.over
            let after = place.last ? 0 : Self.over
            let wool = g.at(Double(size.width) / 2, top - before)
            let color = place.new ? InkColor.drawnRed : InkColor.oldThread
            InkWool.draw(wool, length: before + length + after, width: place.new ? 4.6 : 3, color: color) { y in
                guard place.new else { return 0 }
                let here = min(length, max(0, y - before))
                let pull = InkThreadMath.plucked(here, length: length, level: level, time: time)
                var loose = InkThreadMath.slack(here, length: length)
                if !place.last { loose *= InkThreadMath.ease((length - here) / 60) }
                return pull * (1 - slack) + loose * slack
            }
        }
    }
}
