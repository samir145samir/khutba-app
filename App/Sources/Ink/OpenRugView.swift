import SwiftUI

/// The rug of a khutbah, spread out over its text. It lies at the very top of
/// the page, behind "Back" and "Share", and is as wide as the page. Leave its
/// upper edge at the upper edge of the screen.
@MainActor
struct OpenRugView: View {
    private let name: String
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var displayScale
    @State private var last: RugImage?

    /// all: the ids of all saved khutbahs, newest first. Then the rug is the
    /// same as in the stack, even if the archive was never opened.
    init(id: String, all: [String]) {
        RugBook.shared.learn(all)
        name = RugBook.shared.name(id)
    }

    /// Its height on a page of this width.
    static func height(_ width: CGFloat) -> CGFloat { width * CGFloat(RugSpread.height / RugSpread.width) }

    var body: some View {
        Color.clear
            .aspectRatio(CGFloat(RugSpread.width / RugSpread.height), contentMode: .fit)
            .frame(maxWidth: .infinity)
            .overlay {
                GeometryReader { geo in picture(geo.size) }
            }
            .environment(\.layoutDirection, .leftToRight)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func picture(_ size: CGSize) -> some View {
        let scale: CGFloat = max(1, (displayScale * size.width / CGFloat(RugSpread.width) * 100).rounded() / 100)
        let night = scheme == .dark
        let key = RugPictures.spreadKey(name, scale: scale, night: night)
        let shown: RugImage? = RugPictures.shared.ready(key) ?? last
        return ZStack {
            if let shown {
                Image(uiImage: shown.image).resizable().transition(.opacity)
            } else {
                OpenRugEdge().fill(InkColor.surface)
                OpenRugEdge().stroke(InkColor.drawnInk, lineWidth: 1.2)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .task(id: key) {
            guard size.width > 1 else { return }
            let made = await RugPictures.shared.spread(name, scale: scale, night: night)
            if let made, !Task.isCancelled { withAnimation(.easeOut(duration: 0.2)) { last = made } }
        }
    }
}

/// The place of the rug, until it is drawn.
private struct OpenRugEdge: Shape {
    func path(in rect: CGRect) -> Path {
        let z: CGFloat = rect.width / CGFloat(RugSpread.width)
        var path = Path()
        path.addLines([
            CGPoint(x: 214 * z, y: -200 * z), CGPoint(x: 520 * z, y: -196 * z),
            CGPoint(x: 452 * z, y: 300 * z), CGPoint(x: 84 * z, y: 236 * z)
        ])
        path.closeSubpath()
        return path
    }
}
