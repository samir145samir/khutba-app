import SwiftUI

/// Something the reader has to know now: a dark band above the text. The thread
/// in it shows what is wrong.
struct Notice: Equatable {
    let symbol: String
    var title: LocalizedStringResource?
    let text: LocalizedStringResource

    /// Torn: no connection. Still: it stands on purpose. Everything else tangles it.
    var thread: InkNoticeBand.Thread {
        switch symbol {
        case "wifi.slash", "icloud.slash": return .torn
        case "pause.fill": return .still
        default: return .tangled
        }
    }

    /// For VoiceOver.
    var spoken: String { [title, text].compactMap { $0.map { String(localized: $0) } }.joined(separator: " ") }
}

struct NoticeCard: View {
    let notice: Notice

    var body: some View {
        InkNoticeBand(thread: notice.thread, title: notice.title.map { Text($0) }, text: Text(notice.text))
    }
}

extension LiveSession.Problem {
    var symbol: String {
        switch self {
        case .offline: return "wifi.slash"
        case .server, .noServer: return "icloud.slash"
        case .limit: return "pause.fill"
        case .call: return "phone.fill"
        case .noPosition, .imprecise: return "location.slash.fill"
        case .micFailed: return "mic.slash.fill"
        case .removed: return "hand.raised.fill"
        }
    }
}
