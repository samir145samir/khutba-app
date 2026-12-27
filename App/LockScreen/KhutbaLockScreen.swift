import ActivityKit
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
                .padding(.vertical, 18)
                .activityBackgroundTint(Theme.dynamic(light: 0xF4F7F5, dark: 0x000000).opacity(0.85))
                .activitySystemActionForegroundColor(Theme.text)
        } dynamicIsland: { context in
            let running = context.state.running && !context.isStale
            return DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    CardRow(about: context.attributes, state: context.state, unsure: context.isStale)
                        .padding(.horizontal, 6)
                        .environment(\.colorScheme, .dark)   // black in every appearance
                }
            } compactLeading: {
                Mark()
            } compactTrailing: {
                if running {
                    Clock(started: context.attributes.started)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.green)
                        .frame(width: 46)
                } else {
                    Image(systemName: "pause.fill").foregroundStyle(.white)
                }
            } minimal: {
                Image(systemName: running ? "waveform" : "pause.fill")
                    .foregroundStyle(running ? Color.green : .white)
            }
            .keylineTint(.green)
        }
    }
}

private struct CardRow: View {
    let about: KhutbaActivity
    let state: KhutbaActivity.ContentState
    let unsure: Bool

    private var running: Bool { state.running && !unsure }

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(running ? Theme.accent : Theme.tertiary)
                .frame(width: 10, height: 10)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: unsure ? about.unsureTitle : state.title)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text(verbatim: unsure ? about.unsureDetail : state.detail)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.secondary)
            }
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            if running {
                Clock(started: about.started)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .frame(width: 104)
            }
        }
        .environment(\.layoutDirection, about.rightToLeft ? .rightToLeft : .leftToRight)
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
