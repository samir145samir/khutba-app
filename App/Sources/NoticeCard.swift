import SwiftUI

/// Something the reader has to know now: a card above the text, in the look of
/// the app. Only the small circle has the colour of a warning.
struct Notice: Equatable {
    let symbol: String
    var title: LocalizedStringResource?
    let text: LocalizedStringResource

    /// For VoiceOver.
    var spoken: String { [title, text].compactMap { $0.map { String(localized: $0) } }.joined(separator: " ") }
}

struct NoticeCard: View {
    let notice: Notice
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 12) {
            // At the largest sizes the words need the room.
            if !typeSize.isAccessibilitySize {
                Image(systemName: notice.symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.warningSymbol)
                    .frame(width: 40, height: 40)
                    .background(Theme.warning, in: Circle())
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                if let title = notice.title {
                    Text(title).font(.callout.weight(.semibold)).foregroundStyle(Theme.text)
                    Text(notice.text).font(.subheadline).foregroundStyle(Theme.secondary)
                } else {
                    Text(notice.text).font(.subheadline.weight(.medium)).foregroundStyle(Theme.text)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 14)
        .padding(.trailing, 18)
        .padding(.vertical, 14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 0.5) }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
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
