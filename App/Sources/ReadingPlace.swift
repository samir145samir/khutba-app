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
    /// Only this draws something: the button that leads back.
    private(set) var offersWayBack = false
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

    @ObservationIgnored private var resting: Task<Void, Never>?
    @ObservationIgnored fileprivate weak var scroll: UIScrollView?
    @ObservationIgnored fileprivate var catchUp: () -> Void = {}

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
        touching = true; travel = 0; towardsEnd = false; reached = false
        // The app's own movement ends here, as when iOS moves a list.
        if follows, let scroll, !scroll.isDecelerating { scroll.setContentOffset(scroll.contentOffset, animated: false) }
        note("down")
        waitForRest()
    }

    fileprivate func fingerMoved(travel: CGFloat, step: CGFloat) {
        self.travel = travel
        if step != 0 { towardsEnd = step < 0 }
        if !towardsEnd { reached = false }
        if abs(travel) > 10, !byHand { follows = false; byHand = true; note("stay") }
    }

    fileprivate func fingerUp() {
        touching = false
        note("up")
    }

    // MARK: Coming to rest

    /// Until the finger is gone and the text has run out. Between the two the
    /// scroll view can look idle for a moment.
    private func waitForRest() {
        guard resting == nil else { return }
        heightBefore = nil
        resting = Task { [weak self] in
            var quiet = 0
            while quiet < 3, let self {
                self.look()
                let moves = self.touching || self.scroll.map { $0.isDragging || $0.isDecelerating } ?? false
                quiet = moves ? 0 : quiet + 1
                try? await Task.sleep(for: .milliseconds(20))
            }
            self?.rests()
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
            let toEnd = scroll.map { left($0, height: $0.contentSize.height) } ?? 0
            let fits = scroll.map { $0.contentSize.height + $0.adjustedContentInset.top + $0.adjustedContentInset.bottom <= $0.bounds.height } ?? true
            // Pulled back on purpose, but the app was just moving the text to the end.
            let away = !towardsEnd && travel > 24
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

        init(place: ReadingPlace) {
            self.place = place
            watcher = FingerWatcher(place: place)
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

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { ends(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { ends(touches) }

    private func ends(_ touches: Set<UITouch>) {
        if finger.map(touches.contains) ?? true { state = .failed }
    }

    /// iOS calls this after every touch, also one that ended in another way.
    override func reset() {
        super.reset()
        finger = nil
        place.fingerUp()
    }
}

/// Touched through UIKit. On iOS 26.5 a SwiftUI button on glass lit up now and
/// then without doing anything while new text was coming.
struct BackToLiveText: View {
    let place: ReadingPlace
    let action: () -> Void
    @State private var pressed = false

    var body: some View {
        ZStack {
            if place.offersWayBack {
                Text("Back to the live text")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 44)
                    .glassCapsule(interactive: false)
                    .scaleEffect(pressed ? 0.96 : 1)
                    .animation(.easeOut(duration: 0.15), value: pressed)
                    .overlay(TapArea(pressed: $pressed, action: goBack).accessibilityHidden(true))
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { goBack() }
                    .padding(.bottom, 14)
                    .transition(.opacity)
                    .onDisappear { pressed = false }
            }
        }
        .animation(.easeOut(duration: 0.2), value: place.offersWayBack)
    }

    private func goBack() {
        place.follow()
        action()
    }
}

private struct TapArea: UIViewRepresentable {
    @Binding var pressed: Bool
    let action: () -> Void

    func makeCoordinator() -> Target { Target() }

    func makeUIView(context: Context) -> UIControl {
        let area = UIControl()
        let target = context.coordinator
        area.addTarget(target, action: #selector(Target.down), for: [.touchDown, .touchDragEnter])
        area.addTarget(target, action: #selector(Target.up), for: [.touchUpInside, .touchUpOutside, .touchDragExit, .touchCancel])
        area.addTarget(target, action: #selector(Target.tap), for: .touchUpInside)
        return area
    }

    func updateUIView(_ area: UIControl, context: Context) {
        context.coordinator.press = { pressed = $0 }
        context.coordinator.action = action
    }

    final class Target: NSObject {
        var press: (Bool) -> Void = { _ in }
        var action: () -> Void = {}
        @objc func down() { press(true) }
        @objc func up() { press(false) }
        @objc func tap() { action() }
    }
}
