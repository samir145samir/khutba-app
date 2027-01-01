import SwiftUI

/// Whether the live text follows the imam or stays where somebody reads.
/// Only the reader's own finger decides that: once it moves the text, the text
/// stays, whatever is written meanwhile. It follows again when the reader comes
/// to the end or taps "Back to the live text".
///
/// Before, the last line told with onAppear whether the end was on the screen.
/// A List keeps that line alive a good way below the screen, so somebody who had
/// scrolled back a little was still taken for a reader at the end.
@MainActor @Observable
final class ReadingPlace {
    /// Only this draws something: the button that leads back.
    private(set) var offersWayBack = false
    @ObservationIgnored private var follows = true
    @ObservationIgnored private var touched = false
    /// The finger moved the text, and it has not come to rest since.
    @ObservationIgnored private var byHand = false
    @ObservationIgnored private var missed = false

    /// Something new was written: may the text move there? Never under a finger.
    func mayFollow() -> Bool {
        if follows && touched { missed = true }
        return follows && !touched
    }

    /// The button, or a new khutbah.
    func follow() {
        follows = true; byHand = false; missed = false
        offer(false)
    }

    func stay() {
        follows = false; byHand = true
    }

    /// The text rests. True if it has to catch up with what came while the
    /// finger only lay on it.
    func rests(atEnd: Bool) -> Bool {
        touched = false
        if byHand {
            byHand = false; missed = false
            follows = atEnd
            offer(!atEnd)
            return false
        }
        defer { missed = false }
        return follows && missed
    }

    func touch() { touched = true }

    func letGo(atEnd: Bool) {
        touched = false
        if byHand { offer(!atEnd) }
    }

    private func offer(_ way: Bool) { if way != offersWayBack { offersWayBack = way } }
}

extension View {
    /// On the List of the live text. It needs a list style of its own: without
    /// one iOS does not tell how a List is scrolled.
    func keepsReadingPlace(_ place: ReadingPlace, catchUp: @escaping () -> Void) -> some View {
        modifier(KeepsReadingPlace(place: place, catchUp: catchUp))
    }

    /// On its last line. Only iOS 17 needs it, which does not tell where a list is.
    func endOfLiveText(_ place: ReadingPlace) -> some View {
        onAppear { if #unavailable(iOS 18) { place.follow() } }
    }
}

private struct KeepsReadingPlace: ViewModifier {
    let place: ReadingPlace
    let catchUp: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 18, *) {
            content.onScrollPhaseChange { _, phase, context in
                switch phase {
                case .tracking: place.touch()
                case .interacting: place.touch(); place.stay()
                case .decelerating: place.letGo(atEnd: Self.atEnd(context.geometry))
                case .idle: if place.rests(atEnd: Self.atEnd(context.geometry)) { catchUp() }
                case .animating: break   // the app itself
                @unknown default: break
                }
            }
        } else {
            content.simultaneousGesture(DragGesture().onChanged { g in
                if g.translation.height > 0 { place.stay(); place.letGo(atEnd: false) }
            })
        }
    }

    /// The last line is empty and 24 points high.
    @available(iOS 18, *)
    private static func atEnd(_ g: ScrollGeometry) -> Bool {
        g.contentSize.height + g.contentInsets.bottom - g.contentOffset.y - g.containerSize.height < 40
    }
}

struct BackToLiveText: View {
    let place: ReadingPlace
    let action: () -> Void

    var body: some View {
        ZStack {
            if place.offersWayBack {
                Button {
                    place.follow()
                    action()
                } label: {
                    Text("Back to the live text")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.text)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 44)
                        .glassCapsule()
                }
                .buttonStyle(PressScale())
                .padding(.bottom, 14)
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: place.offersWayBack)
    }
}
