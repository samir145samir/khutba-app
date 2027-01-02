import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct KhutbaLockScreen: WidgetBundle {
    var body: some Widget { KhutbaCard() }
}

// iOS cuts the card off at 160 points: keep the sum of rows and gaps below that.

/// "Translation is running" on the lock screen and at the camera. A tap opens the app.
struct KhutbaCard: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: KhutbaActivity.self) { context in
            CardRow(about: context.attributes, state: context.state, unsure: context.isStale)
                .padding(.horizontal, 18)
                .padding(.top, 15)
                .padding(.bottom, 16)
                .activityBackgroundTint(Ink.card)
                .activitySystemActionForegroundColor(Ink.text)
        } dynamicIsland: { context in
            let running = context.state.running && !context.isStale
            return DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    CardRow(about: context.attributes, state: context.state, unsure: context.isStale, tight: true)
                        .padding(.horizontal, 6)
                }
            } compactLeading: {
                InkLockBead(running: running, size: 18)
                    .accessibilityElement()
                    .accessibilityLabel(Text(verbatim: "Open Khutbah"))
            } compactTrailing: {
                if running, let until = context.state.until {
                    Countdown(until: until)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Ink.text)
                        .frame(width: 46)
                } else if running {
                    Clock(started: context.attributes.started)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Ink.text)
                        .frame(width: 46)
                } else {
                    Image(systemName: "pause.fill").foregroundStyle(Ink.text)
                }
            } minimal: {
                if running { InkLockBead(running: true, size: 16) } else { Image(systemName: "pause.fill").foregroundStyle(Ink.text) }
            }
            .keylineTint(Ink.red)
        }
    }
}

/// The night colours of the app (InkColor), by day too: the lock screen can
/// change between light and dark by itself, and the card must stay readable.
private enum Ink {
    static let card = Color(red: 0x22 / 255, green: 0x1D / 255, blue: 0x1C / 255)
    static let text = Color(red: 0xF2 / 255, green: 0xEE / 255, blue: 0xEA / 255)
    static let quiet = Color(red: 0xB8 / 255, green: 0xB2 / 255, blue: 0xAD / 255)
    static let red = Color(red: 0xD8 / 255, green: 0x47 / 255, blue: 0x5A / 255)
    static let onPaper = Color(red: 0x17 / 255, green: 0x15 / 255, blue: 0x14 / 255)
    static let button = Color(red: 0x3B / 255, green: 0x34 / 255, blue: 0x32 / 255)
    static let edge = Color(red: 0xCF / 255, green: 0xC8 / 255, blue: 0xC2 / 255)
    static let end = Color(red: 0xA8 / 255, green: 0x1C / 255, blue: 0x34 / 255)
}

private struct CardRow: View {
    let about: KhutbaActivity
    let state: KhutbaActivity.ContentState
    let unsure: Bool
    /// At the camera there is less room.
    var tight = false

    private var running: Bool { state.running && !unsure }

    var body: some View {
        VStack(spacing: tight ? 9 : 13) {
            row.frame(minHeight: tight ? 0 : 46)
            // Without news from the app nobody may be there to hear a tap.
            if !unsure, state.left != nil || state.right != nil {
                HStack(spacing: 10) {
                    // Alone, "End khutbah" still keeps to its half: the other half is
                    // where "Yes, end it" comes, and a double tap must not hit it.
                    if let b = state.left { CardButtonView(button: b, height: height) } else { Color.clear.frame(height: height) }
                    if let b = state.right { CardButtonView(button: b, height: height) } else { Color.clear.frame(height: height) }
                }
            }
        }
        .environment(\.layoutDirection, about.rightToLeft ? .rightToLeft : .leftToRight)
    }

    private var height: CGFloat { tight ? 42 : 46 }

    private var row: some View {
        HStack(spacing: 12) {
            InkLockBead(running: running, size: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: unsure ? about.unsureTitle : state.title)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Ink.text)
                    .lineLimit(1)
                Text(verbatim: unsure ? about.unsureDetail : state.detail)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Ink.quiet)
                    .lineLimit(2)
            }
            .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            if running, let until = state.until {
                Countdown(until: until)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(Ink.text)
                    .frame(width: 104)
            } else if running {
                Clock(started: about.started)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(Ink.text)
                    .frame(width: 104)
            }
        }
    }
}

private struct CardButtonView: View {
    let button: CardButton
    let height: CGFloat

    private var face: Color {
        switch button.look {
        case .quiet: return Ink.button
        case .go: return Ink.text
        case .ask: return .clear
        case .end: return Ink.end
        }
    }

    private var text: Color {
        switch button.look {
        case .quiet, .ask: return Ink.text
        case .go: return Ink.onPaper
        case .end: return .white
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        Button(intent: CardTap(button.act)) {
            HStack(spacing: 8) {
                if let s = button.symbol { Image(systemName: s).font(.system(size: 14, weight: .semibold)).accessibilityHidden(true) }
                Text(verbatim: button.label).lineLimit(1).minimumScaleFactor(0.7)
            }
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(text)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(face, in: shape)
            .overlay { if button.look == .ask { shape.strokeBorder(Ink.edge, lineWidth: 1.5) } }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
    }
}

private struct Countdown: View {
    let until: Date

    var body: some View {
        Text(timerInterval: min(Date(), until)...until, countsDown: true)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
            .lineLimit(1)
    }
}

/// Counted by iOS, without the app. A khutbah ends after 90 minutes at the latest.
private struct Clock: View {
    let started: Date

    var body: some View {
        Text(timerInterval: started...started.addingTimeInterval(8 * 60 * 60), countsDown: false)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }
}
