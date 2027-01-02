import os
import SwiftUI
import UIKit.UIGestureRecognizerSubclass

/// Whether the live text follows the imam or stays where somebody reads.
/// Only the reader's own finger decides that: once it moves the text, the text
/// stays, whatever is written meanwhile. It follows again when the reader comes
/// to the end or taps "Back to the live text".
///
/// Before, the last line told with onAppear whether the end was on the screen.
/// A List keeps that line alive a good way below the screen, so somebody who had
/// scrolled back a little was still taken for a reader at the end.
///
/// The finger itself is watched (FingerWatcher), not what iOS tells about the
/// scrolling: onScrollPhaseChange and the scroll view's own gesture both missed
/// a finger now and then while the app was moving the text (iOS 26.5, 27.2).
@MainActor @Observable
final class ReadingPlace {
    /// Only these two draw something. The button that leads back:
    private(set) var offersWayBack = false
    /// The finger is on that button.
    fileprivate(set) var pressed = false
    @ObservationIgnored private var follows = true
    /// The finger moved the text, and it has not come to rest since.
    @ObservationIgnored private var byHand = false
    /// Something came while the finger only lay on the text.
    @ObservationIgnored private var missed = false

    @ObservationIgnored private var touching = false
    /// How far the finger is from where it came down; positive is back in the text.
    @ObservationIgnored private var travel: CGFloat = 0
    /// Which way it went last.
    @ObservationIgnored private var towardsEnd = false
    /// It brought the text to the end, even if a new sentence has moved that since.
    @ObservationIgnored private var reached = false
    @ObservationIgnored private var heightBefore: CGFloat?
    /// Where the text was when the finger came down.
    @ObservationIgnored private var place: CGFloat = 0
    @ObservationIgnored private var cancelled = false

    @ObservationIgnored private var resting: Task<Void, Never>?
    @ObservationIgnored fileprivate weak var scroll: UIScrollView?
    @ObservationIgnored fileprivate var catchUp: () -> Void = {}
    /// Where the button is, whether a card lies over it, and what it does.
    @ObservationIgnored fileprivate weak var button: UIView?
    @ObservationIgnored fileprivate var covered = false
    @ObservationIgnored fileprivate var goBack: () -> Void = {}

    /// Something new was written: may the text move there? Never under a finger.
    func mayFollow() -> Bool {
        if follows && touching { missed = true }
        return follows && !touching
    }

    /// The button, or a new khutbah.
    func follow() {
        note("follow")
        follows = true; byHand = false; missed = false
        offer(false)
    }

    // MARK: The finger

    fileprivate func fingerDown() {
        touching = true; travel = 0; towardsEnd = false; reached = false; cancelled = false
        // The app's own movement ends here, as when iOS moves a list.
        if follows, let scroll, !scroll.isDecelerating { scroll.setContentOffset(scroll.contentOffset, animated: false) }
        place = scroll?.contentOffset.y ?? 0
        note("down")
        waitForRest()
    }

    fileprivate func fingerMoved(travel: CGFloat, step: CGFloat) {
        self.travel = travel
        if step != 0 { towardsEnd = step < 0 }
        if !towardsEnd { reached = false }
        if abs(travel) > 10, !byHand { follows = false; byHand = true; note("stay") }
    }

    fileprivate func fingerUp(cancelled: Bool) {
        guard touching else { return }
        touching = false
        self.cancelled = cancelled
        // iOS took the touch away before it told where the finger went (26.5).
        // Rather stay, with the button, than run away from somebody who reads.
        if cancelled, follows { follows = false; byHand = true }
        note(cancelled ? "cancelled" : "up")
    }

    // MARK: Coming to rest

    /// Until the finger is gone and the text has run out. Between the two the
    /// scroll view can look idle for a moment.
    private func waitForRest() {
        guard resting == nil else { return }
        heightBefore = nil
        resting = Task { [weak self] in
            var quiet = 0
            while let self {
                self.look()
                let moves = self.touching || self.scroll.map { $0.isDragging || $0.isDecelerating } ?? false
                quiet = moves ? 0 : quiet + 1
                // At once after looking: a finger that comes during the sleep
                // belongs to this round, nobody else would wait for it.
                if quiet == 4 { return self.rests() }
                try? await Task.sleep(for: .milliseconds(20))
            }
        }
    }

    private func look() {
        guard let scroll else { return }
        let height = scroll.contentSize.height
        if byHand, towardsEnd, left(scroll, height: min(height, heightBefore ?? height)) < 40 { reached = true }
        heightBefore = height
    }

    private func rests() {
        resting = nil
        if byHand {
            let toEnd = swipe() ?? scroll.map { left($0, height: $0.contentSize.height) } ?? 0
            let fits = scroll.map { $0.contentSize.height + $0.adjustedContentInset.top + $0.adjustedContentInset.bottom <= $0.bounds.height } ?? true
            // Pulled back on purpose, but the app was just moving the text to the end.
            let away = (!towardsEnd && travel > 24) || (cancelled && abs(travel) <= 10)
            follows = fits || reached || (toEnd < 40 && !away)
            offer(!follows)
            note("rest")
            if follows && toEnd >= 40 { catchUp() }
        } else if follows && missed {
            note("catch up")
            catchUp()
        }
        byHand = false; missed = false
    }

    /// While the phone is busy, iOS can hand over a quick swipe as one piece, and
    /// then the list does not move at all (iOS 26.5). Then it is moved here.
    /// Tells how far the end is from the new place.
    private func swipe() -> CGFloat? {
        guard let scroll, !cancelled, abs(travel) > 24, abs(scroll.contentOffset.y - place) < 1 else { return nil }
        let top = -scroll.adjustedContentInset.top
        let bottom = max(top, scroll.contentSize.height + scroll.adjustedContentInset.bottom - scroll.bounds.height)
        let goal = min(max(scroll.contentOffset.y - travel, top), bottom)
        guard abs(goal - scroll.contentOffset.y) > 1 else { return nil }
        note("swipe was lost")
        scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: goal), animated: true)
        return bottom - goal
    }

    /// Points from here to the end. The last line is empty and 24 points high.
    private func left(_ s: UIScrollView, height: CGFloat) -> CGFloat {
        height + s.adjustedContentInset.bottom - s.contentOffset.y - s.bounds.height
    }

    private func offer(_ way: Bool) { if way != offersWayBack { offersWayBack = way } }

    /// For the tests on the Mac: log show --predicate 'subsystem == "reading"'
    fileprivate func note(_ what: String) {
        #if DEBUG
        let s = scroll
        let text = "\(what): follows \(follows) byHand \(byHand) missed \(missed) reached \(reached) travel \(Int(travel)) towardsEnd \(towardsEnd) toEnd \(s.map { Int(left($0, height: $0.contentSize.height)) } ?? -1) y \(Int(s?.contentOffset.y ?? -1)) tracking \(s?.isTracking ?? false) dragging \(s?.isDragging ?? false) decelerating \(s?.isDecelerating ?? false) window \(s?.window != nil) moving \(s?.layer.animationKeys() ?? [])"
        Self.logger.notice("\(text, privacy: .public)")
        #endif
    }
    #if DEBUG
    private static let logger = Logger(subsystem: "reading", category: "place")
    #endif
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
        private let watcher: FingerWatcher
        private let taps: TapWatcher

        init(place: ReadingPlace) {
            self.place = place
            watcher = FingerWatcher(place: place)
            taps = TapWatcher(place: place)
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }
        required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            taps.view?.removeGestureRecognizer(taps)
            window?.addGestureRecognizer(taps)
            find()
        }
        override func layoutSubviews() { super.layoutSubviews(); find() }

        /// The List may come into the window after this view.
        func find(tries: Int = 20) {
            guard window != nil, found?.window == nil else { return }
            var around = bounds.isEmpty ? nil : superview
            while let view = around {
                if let scroll = list(in: view) {
                    found = scroll
                    place.scroll = scroll
                    watcher.view?.removeGestureRecognizer(watcher)
                    scroll.addGestureRecognizer(watcher)
                    place.note("found")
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
    }
}

/// Only looks on: it never recognises anything and takes no touch from others.
private final class FingerWatcher: UIGestureRecognizer {
    private let place: ReadingPlace
    private weak var finger: UITouch?
    private var begin: CGFloat = 0, last: CGFloat = 0

    init(place: ReadingPlace) {
        self.place = place
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesEnded = false
    }

    override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard finger == nil, let touch = touches.first else { return }
        finger = touch
        begin = touch.location(in: nil).y; last = begin
        place.fingerDown()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let finger, touches.contains(finger) else { return }
        let y = finger.location(in: nil).y
        place.fingerMoved(travel: y - begin, step: y - last)
        last = y
    }

    /// The last piece of the way comes with the end, in a busy moment all of it.
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        touchesMoved(touches, with: event)
        ends(touches, cancelled: false)
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        touchesMoved(touches, with: event)
        ends(touches, cancelled: true)
    }

    private func ends(_ touches: Set<UITouch>, cancelled: Bool) {
        guard finger.map(touches.contains) ?? true else { return }
        place.fingerUp(cancelled: cancelled)
        state = .failed
    }

    /// iOS calls this after every touch, also one that ended in another way.
    override func reset() {
        super.reset()
        finger = nil
        place.fingerUp(cancelled: true)
    }
}

/// Taps on "Back to the live text", watched from the window. On iOS 26.5 the
/// button itself, SwiftUI's as well as a UIControl, lost a touch now and then
/// while new text was coming: it was cancelled before the finger was lifted.
/// The window keeps every touch, whatever happens to the views below it.
private final class TapWatcher: UIGestureRecognizer {
    private let place: ReadingPlace
    private weak var finger: UITouch?
    private var begin = CGPoint.zero

    init(place: ReadingPlace) {
        self.place = place
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesEnded = false
    }

    override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard finger == nil, place.offersWayBack, let touch = touches.first, let button = place.button, button.window != nil,
              button.bounds.contains(touch.location(in: button)) else { return }
        place.note("button down on \(touch.view.map { String(describing: type(of: $0)) } ?? "nothing"), covered \(place.covered)")
        guard !place.covered, touch.view.map(belongs) ?? true else { return }
        finger = touch
        begin = touch.location(in: nil)
        place.pressed = true
    }

    /// Not to a sheet or a menu that lies over this screen.
    private func belongs(_ view: UIView) -> Bool {
        var next: UIResponder? = place.button
        while let here = next, !(here is UIViewController) { next = here.next }
        guard let screen = (next as? UIViewController)?.viewIfLoaded else { return true }
        return view.isDescendant(of: screen) || screen.isDescendant(of: view)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let finger, touches.contains(finger) else { return }
        let here = finger.location(in: nil)
        if hypot(here.x - begin.x, here.y - begin.y) > 30 { self.finger = nil; place.pressed = false }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { ends(touches, "up") }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { ends(touches, "cancelled") }

    private func ends(_ touches: Set<UITouch>, _ how: String) {
        if let finger, touches.contains(finger) {
            place.note("button \(how)")
            self.finger = nil
            place.goBack()
        }
        if finger == nil { state = .failed }
    }

    override func reset() {
        super.reset()
        finger = nil
        if place.pressed { place.pressed = false }
    }
}

struct BackToLiveText: View {
    let place: ReadingPlace
    /// A card lies over the text.
    let covered: Bool
    let action: () -> Void

    var body: some View {
        ZStack {
            if place.offersWayBack {
                HStack(spacing: 4) {
                    Image("InkThreadDown").padding(.leading, 2).accessibilityHidden(true)
                    Text("Back to the live text").ink(InkRole(size: 18, weight: 640, line: 1.2))
                    Spacer(minLength: 0)
                }
                    .foregroundStyle(InkColor.ink)
                    .opacity(place.pressed ? 0.6 : 1)
                    .animation(.easeOut(duration: 0.15), value: place.pressed)
                    .padding(.vertical, 6)
                    .frame(minHeight: 54)
                    // Not into the safe area: the button would count as reaching down over "End".
                    .background(InkColor.paper, ignoresSafeAreaEdges: [])
                    .overlay(alignment: .top) { InkLine() }
                    .overlay(ButtonArea(place: place, covered: covered, goBack: goBack).accessibilityHidden(true))
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { goBack() }
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: place.offersWayBack)
    }

    private func goBack() {
        place.follow()
        action()
    }
}

/// Tells TapWatcher where the button is, and keeps its touches from the list.
private struct ButtonArea: UIViewRepresentable {
    let place: ReadingPlace
    let covered: Bool
    let goBack: () -> Void

    func makeUIView(context: Context) -> UIView { UIView() }
    func updateUIView(_ view: UIView, context: Context) {
        place.button = view
        place.covered = covered
        place.goBack = goBack
    }
}
