import SwiftUI

/// Whether the live text follows the imam or stays where somebody reads.
/// Only the reader's own finger decides that: once it moves the text, the text
/// stays, whatever is written meanwhile. It follows again when the reader comes
/// to the end or taps "Back to the live text".
///
/// Before, the last line told with onAppear whether the end was on the screen.
/// A List keeps that line alive a good way below the screen, so somebody who had
/// scrolled back a little was still taken for a reader at the end.
///
/// The UIScrollView behind the List is asked, not onScrollPhaseChange: that one
/// is silent before iOS 18, and it can tell of the end of the app's own movement
/// while a finger already holds the text.
@MainActor @Observable
final class ReadingPlace {
    /// Only this draws something: the button that leads back.
    private(set) var offersWayBack = false
    @ObservationIgnored private var follows = true
    /// The finger moved the text, and it has not come to rest since.
    @ObservationIgnored private var byHand = false
    /// Something came while the finger only lay on the text.
    @ObservationIgnored private var missed = false
    /// The end was reached in this movement; the place and height seen last.
    @ObservationIgnored private var reached = false
    @ObservationIgnored private var seen: (y: CGFloat, height: CGFloat)?
    @ObservationIgnored private var resting: Task<Void, Never>?
    @ObservationIgnored fileprivate weak var scroll: UIScrollView?
    @ObservationIgnored fileprivate var catchUp: () -> Void = {}

    /// Something new was written: may the text move there? Never under a finger.
    func mayFollow() -> Bool {
        guard follows else { return false }
        guard let scroll, scroll.isTracking else { return true }
        missed = true
        waitForRest()
        return false
    }

    /// The button, or a new khutbah.
    func follow() {
        follows = true; byHand = false; missed = false
        offer(false)
    }

    /// The finger begins to move the text.
    fileprivate func stay() {
        follows = false; byHand = true; reached = false
        waitForRest()
    }

    /// Until the finger is gone and the text has run out.
    private func waitForRest() {
        guard resting == nil else { return }
        reached = false
        seen = scroll.map { ($0.contentOffset.y, $0.contentSize.height) }
        resting = Task { [weak self] in
            while let scroll = self?.scroll, scroll.isTracking || scroll.isDecelerating {
                self?.look(scroll)
                try? await Task.sleep(for: .milliseconds(20))
            }
            self?.rests()
        }
    }

    /// Somebody may come to the end just before a new sentence moves it further
    /// down. That counts, unless the finger goes back up afterwards.
    private func look(_ scroll: UIScrollView) {
        let y = scroll.contentOffset.y, height = scroll.contentSize.height
        let before = seen ?? (y, height)
        if y > before.y, left(scroll, height: min(height, before.height)) < 40 { reached = true }
        else if y < before.y - 1, scroll.isTracking { reached = false }
        seen = (y, height)
    }

    private func rests() {
        resting = nil
        if byHand {
            let atEnd = scroll.map { left($0, height: $0.contentSize.height) < 40 } ?? true
            follows = atEnd || reached
            offer(!follows)
            if follows && !atEnd { catchUp() }
        } else if follows && missed {
            catchUp()
        }
        byHand = false; missed = false
    }

    /// Points from here to the end. The last line is empty and 24 points high.
    private func left(_ s: UIScrollView, height: CGFloat) -> CGFloat {
        height + s.adjustedContentInset.bottom - s.contentOffset.y - s.bounds.height
    }

    private func offer(_ way: Bool) { if way != offersWayBack { offersWayBack = way } }
}

extension View {
    /// On the List of the live text. catchUp goes to the newest text.
    func keepsReadingPlace(_ place: ReadingPlace, catchUp: @escaping () -> Void) -> some View {
        background(ScrollFinder(place: place, catchUp: catchUp).accessibilityHidden(true))
    }
}

/// An empty view behind the List that finds the UIScrollView in it.
private struct ScrollFinder: UIViewRepresentable {
    let place: ReadingPlace
    let catchUp: () -> Void

    func makeUIView(context: Context) -> Finder { Finder(place: place) }
    func updateUIView(_ view: Finder, context: Context) {
        place.catchUp = catchUp
        view.find()
    }

    final class Finder: UIView {
        private let place: ReadingPlace
        private weak var found: UIScrollView?

        init(place: ReadingPlace) {
            self.place = place
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }
        required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() { super.didMoveToWindow(); find() }
        override func layoutSubviews() { super.layoutSubviews(); find() }

        /// The List may come into the window after this view.
        func find(tries: Int = 20) {
            guard window != nil, found?.window == nil else { return }
            var around = bounds.isEmpty ? nil : superview
            while let view = around {
                if let scroll = list(in: view) {
                    found?.panGestureRecognizer.removeTarget(self, action: nil)
                    found = scroll
                    place.scroll = scroll
                    scroll.panGestureRecognizer.addTarget(self, action: #selector(pan))
                    return
                }
                around = view.superview
            }
            guard tries > 0 else { return }
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(100))
                self?.find(tries: tries - 1)
            }
        }

        /// The List that lies where this view lies.
        private func list(in view: UIView) -> UIScrollView? {
            if let list = view as? UICollectionView {
                let here = convert(CGPoint(x: bounds.midX, y: bounds.midY), to: list.superview)
                return list.frame.contains(here) ? list : nil
            }
            for sub in view.subviews { if let found = list(in: sub) { return found } }
            return nil
        }

        @objc private func pan(_ g: UIPanGestureRecognizer) {
            if g.state == .began { place.stay() }
        }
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
