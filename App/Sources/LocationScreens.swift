import SwiftUI

// MARK: - Before the iOS question

/// Shown before the iOS location question. One button only, and it always
/// leads to the question (Apple's rule); it never suggests an answer.
struct LocationPrimerView: View {
    let onContinue: () -> Void

    var body: some View {
        GuideScreen(title: "We need your location.", button: "Continue", action: onContinue) {
            MosqueMap()
        } details: {
            Text("So everyone in your mosque can share one translation. That keeps the app free.")
                .font(.title3).foregroundStyle(Theme.text)
            // Apple wants the size named before the download (guideline 4.2.3).
            if !SpeechModel.shared.tooWeak {
                Text("Your phone also loads its speech recognition once: 473 MB, only over Wi-Fi.")
                    .foregroundStyle(Theme.text)
            }
            (Text("Only while you use the app.") + Text(verbatim: " ")
                + Text("[Privacy](https://openkhutbah.com/privacy)").underline())
                .foregroundStyle(Theme.secondary)
                .tint(Theme.text)
        }
    }
}

// MARK: - Location turned off

/// Without the location the code on the mosque's TV leads to the khutbah;
/// settings and the archive stay open.
struct LocationOffView: View {
    let openSettings: () -> Void
    let enterCode: () -> Void
    let settings: () -> Void

    var body: some View {
        GuideScreen(title: "Location is off.", button: "Turn on location", action: openSettings,
                    second: "Enter the code from the TV", secondAction: enterCode) {
            MosqueMap(connected: false)
        } details: {
            Text("Without it the app cannot find your mosque.")
                .font(.title3).foregroundStyle(Theme.text)
        }
        .overlay(alignment: .topTrailing) {
            Button(action: settings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .frame(width: 36, height: 36)
                    .glassCircle()
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(Text("Settings"))
            .padding(.trailing, 14)
            .padding(.top, 6)
        }
    }
}

extension View {
    /// Liquid Glass capsule on iOS 26, a thin material before.
    @ViewBuilder func glassCapsule() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(Glass.regular.interactive(), in: Capsule())
        } else {
            self.background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.25), lineWidth: 0.5))
        }
    }
}
