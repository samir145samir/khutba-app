import CoreText
import SwiftUI
import UIKit

// MARK: - Still pictures

/// A drawing at the top of a page. With less room it moves up and gets smaller;
/// it never covers the words. Its top edge belongs at the top edge of the
/// screen, its width is the width of the screen.
struct InkPicture: View {
    enum Kind {
        /// Olive twig from the right edge: the question before the first khutbah.
        case twig
        /// Two twigs, and now and then one leaf falls: notifications.
        case twigs
        /// Rolled up: the microphone is off.
        case rolled
        /// The new rug on the old one: update.
        case newRug
        /// Folded: the khutbah is saved.
        case folded
        /// Two rugs tied together: phone and TV.
        case knotted
        /// The rows of the mosque, only outlines: location is off.
        case quietRows
    }

    /// Where a picture lies on the page of the design, 402 wide.
    private struct Place {
        let name: String
        let x: CGFloat
        let y: CGFloat
        let width: CGFloat
        let height: CGFloat
        /// It may move up to here when there is less room.
        let highest: CGFloat
        /// It ends at the edge of the screen: right, or right and left.
        var right = false
        var both = false
    }

    let kind: Kind

    init(_ kind: Kind) { self.kind = kind }

    var body: some View {
        GeometryReader { room in
            let p = place
            let wide = room.size.width / 402
            let fits = room.size.height / (p.highest + p.height + 6)
            let k = p.both ? wide : max(0.1, min(wide, fits))
            let x: CGFloat = p.right ? room.size.width - p.width * k : (room.size.width - 402 * k) / 2 + p.x * k
            let lowest = room.size.height - (p.height + 6) * k
            ZStack(alignment: .topLeading) {
                Image(p.name)
                    .resizable()
                    .frame(width: p.width * k, height: p.height * k)
                    .offset(x: x, y: min(p.y * k, lowest))
                if kind == .twigs { InkFallingLeaf(scale: Double(k)) }
            }
            .frame(width: room.size.width, height: room.size.height, alignment: .topLeading)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private var place: Place {
        switch kind {
        case .twig: return Place(name: "InkTwig", x: 177, y: 115, width: 225, height: 131, highest: 20, right: true)
        case .twigs: return Place(name: "InkTwigs", x: 153, y: 29, width: 249, height: 251, highest: 0, right: true)
        case .rolled: return Place(name: "InkRugRolled", x: 28, y: 229, width: 344, height: 140, highest: 60)
        case .newRug: return Place(name: "InkRugNew", x: 48, y: 42, width: 294, height: 480, highest: 42)
        case .folded: return Place(name: "InkRugFolded", x: 28, y: 62, width: 346, height: 224, highest: 56)
        case .knotted: return Place(name: "InkRugsKnotted", x: 0, y: 179, width: 402, height: 186, highest: 0, both: true)
        case .quietRows: return Place(name: "InkMosqueRowsQuiet", x: 0, y: 0, width: 402, height: 455, highest: 0, both: true)
        }
    }
}

/// The tree without a rug: the archive is still empty. Lies behind the whole
/// page, from edge to edge; the words stand at the left, below the branch.
struct InkEmptyTree: View {
    var body: some View {
        GeometryReader { room in
            let k = max(room.size.width / 402, room.size.height / 874 * 0.94)
            Image("InkTreeEmpty")
                .resizable()
                .frame(width: 402 * k, height: 874 * k)
                .offset(x: room.size.width - 402 * k)
                .frame(width: room.size.width, height: room.size.height, alignment: .topLeading)
                .clipped()
        }
        .ignoresSafeArea()
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

// MARK: - A leaf falls

/// Seldom a single red leaf comes loose. So seldom the app calls.
private struct InkFallingLeaf: View {
    let scale: Double
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let night = scheme == .dark, k = scale
        InkClock(rate: 30, still: 10) { time in
            Canvas { g, size in
                let leaf = InkFall(time: time)
                guard leaf.opacity > 0 else { return }
                // Measured from the right edge, where the twigs are; lands above the words.
                let x = Double(size.width) - (402 - leaf.x) * k
                let ground = min(510 * k, Double(size.height) - 22)
                let from = 180 * k
                // Turned upright it is longer: never cut off, never over the words.
                let half = abs(sin(leaf.turn)) * 54 * k + 12
                let y = min(from + (leaf.y - 180) / 330 * max(0, ground - from), Double(size.height) - half)
                var l = g.at(x, y, turn: leaf.turn)
                l.scaleBy(x: k, y: k * leaf.squash)
                l.opacity = leaf.opacity
                l.middle(InkArt.drawn("InkLeafRed", g, night: night), size: CGSize(width: 107.5, height: 22.1))
            }
        }
    }
}

// MARK: - The rows of the mosque

/// Before the question for the location: the rows from above. From your rug the
/// red runs to all the others.
struct InkMosqueRows: View {
    var body: some View {
        GeometryReader { room in
            let k = Double(room.size.width) / 402
            // Less room cuts the row at the back, never your own rug.
            let up = min(0, Double(room.size.height) - InkRows.bottom * k)
            ZStack(alignment: .topLeading) {
                InkRugRows(others: false, scale: k, up: up)
                InkRugRows(others: true, scale: k, up: up)
                    .mask(alignment: .topLeading) {
                        InkClock(rate: 12, still: 3.6) { time in
                            stitches(time)
                                .frame(width: CGFloat(402 * k), height: CGFloat(InkRows.cellsHeight * k))
                                .offset(y: CGFloat(InkRows.cellsTop * k + up))
                        }
                    }
            }
            .clipped()
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func stitches(_ time: Double) -> some View {
        let moment = time.truncatingRemainder(dividingBy: InkRows.period) / InkRows.period
        if let cells = InkRows.red(moment), let image = Self.image(cells) {
            Image(decorative: image, scale: 1).resizable().interpolation(.none)
        } else {
            Color.clear
        }
    }

    private static func image(_ cells: [UInt8]) -> CGImage? {
        var pixels = [UInt8](repeating: 0, count: cells.count * 4)
        for (i, cell) in cells.enumerated() where cell > 0 {
            for c in 0..<4 { pixels[i * 4 + c] = 255 }
        }
        guard let data = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: InkRows.columns, height: InkRows.lines, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: InkRows.columns * 4, space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: data, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

/// `others`: all rugs but yours, in red. Otherwise yours in red and the others without colour.
private struct InkRugRows: View {
    let others: Bool
    let scale: Double
    let up: Double
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let night = scheme == .dark
        Canvas { g, _ in
            let page = g.at(0, up, scale: scale)
            let red = InkArt.drawn("InkRowRugRed", g, night: night)
            let grey = InkArt.drawn("InkRowRug", g, night: night)
            for rug in InkRows.rugs where !(others && rug.mine) {
                var one = page.at(rug.x, rug.y, turn: rug.turn)
                if rug.mirrored { one.scaleBy(x: -1, y: 1) }
                one.middle(others || rug.mine ? red : grey, size: CGSize(width: 188, height: 287))
            }
        }
    }
}

// MARK: - Do Not Disturb

/// Where to tap on the iPhone: Control Centre on the left, the list on the right.
struct InkPhoneDrawing: View {
    /// Phones with a home button: Control Centre comes from below.
    let fromBelow: Bool

    var body: some View {
        GeometryReader { room in
            picture.scaleEffect(room.size.width / 346, anchor: .topLeading)
        }
        .aspectRatio(346 / 232, contentMode: .fit)
        .frame(maxWidth: 346)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private var picture: some View {
        let up: CGFloat = fromBelow ? -38 : 0
        return Image(fromBelow ? "InkPhoneSwipeUp" : "InkPhoneSwipeDown")
            .resizable()
            .frame(width: 346, height: 232)
            .overlay(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    word("Focus", width: 58, x: 49, y: 126 + up, color: InkColor.onInk, strong: true)
                    word("Do Not Disturb", width: 124, x: 259, y: 107 + up, color: InkColor.onInk, strong: true)
                    word("Sleep", width: 124, x: 259, y: 163 + up, color: InkColor.quiet, strong: false)
                }
            }
    }

    /// Words in a drawing keep their size; the steps below say the same in large text.
    private func word(_ text: LocalizedStringKey, width: CGFloat, x: CGFloat, y: CGFloat, color: Color, strong: Bool) -> some View {
        let role: InkRole = strong ? InkRole.strong : InkRole.body
        return Text(text)
            .font(Font(InkFont.uiFont(role, size: 16.5) as CTFont))
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(width: width, height: 30)
            .offset(x: x - width / 2, y: y - 15)
    }
}

// MARK: - Something the reader has to know now

/// A dark band below the header, from edge to edge. The thread in it shows what
/// is wrong.
struct InkNoticeBand: View {
    enum Thread: String {
        /// The sound is bad.
        case tangled = "InkThreadTangled"
        /// No internet, no server.
        case torn = "InkThreadTorn"
        /// Paused.
        case still = "InkThreadStill"
    }

    let thread: Thread
    var title: Text?
    let text: Text
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            // With very large text the words need the room.
            if typeSize.isAccessibilitySize {
                Color.clear.frame(width: 28, height: 1)
            } else {
                // The thread comes in from the edge, on either side.
                Image(thread.rawValue)
                    .scaleEffect(x: direction == .rightToLeft ? -1 : 1)
                    .frame(width: 104, height: 118)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                if let title { title.ink(InkRole(size: 19, weight: 640, line: 1.26)) }
                text.ink(InkRole(size: 16, weight: title == nil ? 560 : 400, line: 1.32, style: .callout))
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 12)
            .padding(.bottom, 14)
            .padding(.trailing, 24)
        }
        // Larger, the warning would push the khutbah and the buttons off the screen.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .foregroundStyle(InkColor.onInk)
        .background(InkColor.ink, ignoresSafeAreaEdges: [])
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

// MARK: - Woven edge, verse, back to the newest text

/// The border of the rug as the upper edge of a block: lozenges between two lines.
struct InkWovenEdge: View {
    var body: some View {
        Image("InkWovenBorder")
            .resizable(resizingMode: .tile)
            .frame(maxWidth: .infinity)
            .frame(height: 13)
            .accessibilityHidden(true)
    }
}

/// A verse or a hadith in the khutbah: a surface below a woven edge.
struct InkVerseBlock<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            InkWovenEdge()
            VStack(alignment: .leading, spacing: 0) { content() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 13)
        }
        .background(InkColor.surface)
    }
}

/// For whoever reads further up: a tap leads to the newest text.
struct InkToLatest: View {
    let title: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image("InkThreadDown").padding(.leading, 2).accessibilityHidden(true)
                Text(title).ink(InkRole(size: 18, weight: 640, line: 1.2)).foregroundStyle(InkColor.ink)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 6)
            .frame(minHeight: 54)
            .background(InkColor.paper, ignoresSafeAreaEdges: [])
            .overlay(alignment: .top) { InkLine() }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Beads

/// A bead before a line of text, as in a list.
struct InkListBead: View {
    var body: some View {
        Image("InkPearl2").resizable().frame(width: 14, height: 14).accessibilityHidden(true)
    }
}
