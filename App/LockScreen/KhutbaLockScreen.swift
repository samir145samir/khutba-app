import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct KhutbaLockScreen: WidgetBundle {
    var body: some Widget { KhutbaCard() }
}

/// "Translation is running" on the lock screen and at the camera. A tap opens the app.
struct KhutbaCard: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: KhutbaActivity.self) { context in
            CardRow(about: context.attributes, state: context.state, unsure: context.isStale)
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
                .activityBackgroundTint(.black.opacity(0.85))
                .activitySystemActionForegroundColor(Ink.text)
        } dynamicIsland: { context in
            let running = context.state.running && !context.isStale
            return DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    CardRow(about: context.attributes, state: context.state, unsure: context.isStale)
                        .padding(.horizontal, 6)
                }
            } compactLeading: {
                Mark()
            } compactTrailing: {
                if running, let until = context.state.until {
                    Countdown(until: until)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Ink.green)
                        .frame(width: 46)
                } else if running {
                    Clock(started: context.attributes.started)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Ink.green)
                        .frame(width: 46)
                } else {
                    Image(systemName: "pause.fill").foregroundStyle(.white)
                }
            } minimal: {
                Image(systemName: running ? "waveform" : "pause.fill")
                    .foregroundStyle(running ? Ink.green : .white)
            }
            .keylineTint(Ink.green)
        }
    }
}

/// The dark colours of the app (Theme.swift), by day too: the lock screen can
/// change between light and dark by itself, and the card must stay readable.
private enum Ink {
    static let text = Color(red: 0xF2 / 255, green: 0xF2 / 255, blue: 0xF7 / 255)
    static let quiet = Color(red: 0xA6 / 255, green: 0xA6 / 255, blue: 0xAD / 255)
    static let green = Color(red: 0x30 / 255, green: 0xD1 / 255, blue: 0x58 / 255)
}

private struct CardRow: View {
    let about: KhutbaActivity
    let state: KhutbaActivity.ContentState
    let unsure: Bool

    private var running: Bool { state.running && !unsure }

    var body: some View {
        VStack(spacing: 14) {
            row
            // Without news from the app nobody may be there to hear a tap.
            if !unsure, state.left != nil || state.right != nil {
                HStack(spacing: 10) {
                    if let b = state.left { CardButtonView(button: b) }
                    if let b = state.right { CardButtonView(button: b) }
                }
            }
        }
        .environment(\.layoutDirection, about.rightToLeft ? .rightToLeft : .leftToRight)
    }

    private var row: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(running ? Ink.green : Ink.quiet)
                .frame(width: 10, height: 10)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: unsure ? about.unsureTitle : state.title)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Ink.text)
                Text(verbatim: unsure ? about.unsureDetail : state.detail)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Ink.quiet)
            }
            .lineLimit(2)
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

    /// As in the app (Theme.swift, dark).
    private var color: Color {
        switch button.look {
        case .quiet: return Color(red: 0x38 / 255, green: 0x38 / 255, blue: 0x3A / 255)
        case .go: return Color(red: 0x0F / 255, green: 0x6B / 255, blue: 0x43 / 255)
        case .end: return Color(red: 0xD9 / 255, green: 0x28 / 255, blue: 0x1E / 255)
        }
    }

    var body: some View {
        Button(intent: CardTap(button.act)) {
            HStack(spacing: 7) {
                if let s = button.symbol { Image(systemName: s).font(.system(size: 13, weight: .semibold)).accessibilityHidden(true) }
                Text(verbatim: button.label).lineLimit(1).minimumScaleFactor(0.7)
            }
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 42)
            .background(color, in: Capsule())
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

private struct Mark: View {
    var body: some View {
        Image("Mark").resizable().scaledToFit().frame(height: 20)
            .accessibilityLabel(Text(verbatim: "Open Khutbah"))
    }
}
