import SwiftUI

// MARK: - Before the iOS question

/// Shown before the iOS location question. One button only, and it always
/// leads to the question (Apple's rule); it never suggests an answer.
struct LocationPrimerView: View {
    let onContinue: () -> Void

    var body: some View {
        GuideScreen(title: "We need your location.", button: "Continue", action: onContinue) {
            InkMosqueRows().inkPaleBehindClock()
        } details: {
            Text("So everyone in your mosque can share one translation. That keeps the app free.")
            (Text("Only while you use the app.") + Text(verbatim: " ")
                + Text("[Privacy](https://openkhutbah.com/privacy)").underline())
                .foregroundStyle(InkColor.quiet)
        }
    }
}

// MARK: - Location turned off

/// Without the location the code on the mosque's TV leads to the khutbah;
/// settings and the archive stay open in the menu.
struct LocationOffView: View {
    let openSettings: () -> Void
    let enterCode: () -> Void
    /// Not used: Settings stands in the menu below.
    var settings: () -> Void = {}

    var body: some View {
        GuideScreen(title: "Location is off.", button: "Turn on location", action: openSettings,
                    second: "Enter the code from the TV", secondAction: enterCode) {
            InkPicture(.quietRows).inkPaleBehindClock()
        } details: {
            Text("Without it the app cannot find your mosque.")
        }
    }
}
