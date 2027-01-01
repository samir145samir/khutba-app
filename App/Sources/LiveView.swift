import SwiftUI
import UIKit
import KhutbaCore

struct LiveView: View {
    @EnvironmentObject private var session: LiveSession
    @ObservedObject private var gate = LocationGate.shared
    @AppStorage("showArabic") private var showArabic = true
    @AppStorage("textScale") private var textScale = 1.0
    @AppStorage("targetLang") private var targetLang = Languages.currentTarget
    /// How much may be sent (SendConsent).
    @AppStorage("agreedLevel") private var agreedLevel = SendConsent.none
    @State private var showSettings = false
    @State private var showTV = false
    @State private var showConsent = false
    @State private var showDownload = false
    /// Asked once, after the first start: may the phone load its speech recognition?
    @AppStorage("onboarded") private var onboarded = false
    @ObservedObject private var updates = Updates.shared
    @State private var showCode = false
    @State private var showTextSize = false
    @State private var showReport = false
    @State private var askToEnd = false
    /// "Do Not Disturb", once after every start.
    @State private var showQuiet = false
    /// Statistics are off until the person agrees; asked once, after the first khutbah.
    @AppStorage("statsAsked") private var statsAsked = false
    @AppStorage("statsEnabled") private var statsEnabled = false
    @State private var askStats = false
    /// The text follows the imam until the person scrolls back.
    @State private var place = ReadingPlace()
    @State private var heights = RowHeights()
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The text is shown once someone chose to read or record.
    private var showTranscript: Bool { session.following || session.wantsToHost || session.isDemo }

    /// Without the location the khutbah is not found by itself; the code on
    /// the mosque's TV leads to it too.
    private var noLocation: Bool {
        !showTranscript && !session.joinedByCode && (gate.blocked || gate.undecided || session.locationDenied)
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            if !noLocation && !session.micDenied { GlowLight(raised: showTranscript) }
            if session.micDenied {
                MicOffView(openSettings: gate.openSettings, back: session.dismissMicOff)
            } else if noLocation {
                if gate.undecided { LocationPrimerView { gate.ask() } }
                else {
                    LocationOffView(openSettings: gate.openSettings, enterCode: { showCode = true },
                                    settings: { showSettings = true })
                        .safeAreaInset(edge: .bottom, spacing: 0) {
                            if showsUpdate && !typeSize.isAccessibilitySize { UpdateBanner() }
                        }
                }
            } else if showTranscript { readingScreen.transition(.opacity) } else { readyScreen.transition(.opacity) }
        }
        .animation(.spring(duration: 0.6), value: showTranscript)
        .onChange(of: targetLang) { if showTranscript { session.changeLanguage() } }
        .toolbar(showTranscript ? .hidden : .visible, for: .tabBar)
        // A card that is on its way out no longer catches a tap.
        .overlay { cards.allowsHitTesting(cardOpen).animation(.spring(duration: 0.4), value: session.endsAt) }
        // Nothing may lie over the countdown.
        .onChange(of: session.endsAt) { if session.endsAt != nil { showTV = false; showTextSize = false } }
        .onChange(of: session.starts) { withAnimation(.spring(duration: 0.45)) { askToEnd = false; showQuiet = !session.writesForLater } }
        // Without internet the notice below it matters more, and "already running" would be wrong.
        .onChange(of: session.writesForLater) { _, offline in
            if offline { withAnimation(.spring(duration: 0.45)) { showQuiet = false } }
        }
        .fullScreenCover(item: Binding(get: { session.finished.flatMap { $0.manuscript == nil ? nil : $0 } },
                                       set: { if $0 == nil { session.dismissFinished() } })) { f in
            SavedView(finished: f, done: { leaveSaved() }, goOn: {
                session.dismissFinished()
                Task { await session.startRecording() }
            }, read: { id in
                leaveSaved()
                Router.shared.open(manuscript: id)
            })
        }
        .alert("May we count your phone?", isPresented: $askStats) {
            Button("Yes, count it") { statsEnabled = true; statsAsked = true }
            Button("No") { statsEnabled = false; statsAsked = true }
        } message: {
            Text("We would like to know how many phones read along, in which languages, cities and mosques. No name, and nothing of what you read. The app works the same without it. You can change this in Settings.")
        }
        .task(id: onboarded) {
            guard onboarded else { return }
            // The first screen and the logo have to be gone.
            try? await Task.sleep(for: .milliseconds(1300))
            await Notices.shared.refresh()
            if !Task.isCancelled && !showTranscript, let next = Router.nextQuestion {
                withAnimation(.spring(duration: 0.45)) { Router.shared.question = next }
            }
        }
        .onChange(of: gate.status) {
            if gate.allowed { Task { await session.start() } }
        }
        .onChange(of: showTranscript, initial: true) { before, _ in
            // Reading must not switch the screen off.
            UIApplication.shared.isIdleTimerDisabled = showTranscript
            place.follow()
            // The khutbah comes first; the question comes again at the next start.
            if showTranscript { Router.shared.question = nil }
            if !showTranscript { askToEnd = false; showQuiet = false }
            // The khutbah ended by itself: the saved one must not wait behind this sheet.
            if before && !showTranscript { showTV = false }
        }
        #if DEBUG
        .onAppear {
            // For the screenshots of the build.
            if UserDefaults.standard.bool(forKey: "showConsent") { showConsent = true }
            if UserDefaults.standard.bool(forKey: "showDownload") { showDownload = true }
            if UserDefaults.standard.bool(forKey: "showSettings") { showSettings = true }
            if UserDefaults.standard.bool(forKey: "showCode") { showCode = true }
            if UserDefaults.standard.bool(forKey: "showTV") { showTV = true }
            if UserDefaults.standard.bool(forKey: "showStatsQuestion") { askStats = true }
            if UserDefaults.standard.bool(forKey: "showReport") { showReport = true }
            if UserDefaults.standard.bool(forKey: "showEnd") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { askToEnd = true }
            }
            if UserDefaults.standard.bool(forKey: "showTextSize") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { showTextSize = true }
            }
        }
        #endif
        .sheet(isPresented: $showTV) {
            TVLinkSheet()
        }
        .sheet(isPresented: $showSettings, onDismiss: {
            Task { await session.restart() }
        }) { SettingsView() }
        .sheet(isPresented: $showCode) { CodeView() }
        .sheet(isPresented: $showReport) {
            ReportView(session: session.sessionID ?? "", lang: targetLang, sentences: session.lastSentences,
                       hide: session.wantsToHost ? nil : { session.hide() })
        }
        .fullScreenCover(isPresented: $showDownload) { DownloadView { showDownload = false } }
        .fullScreenCover(isPresented: $showConsent) {
            ConsentView(sendsSound: SpeechModel.sendsSound, agree: {
                agreedLevel = SendConsent.after(given: agreedLevel, agreedTo: SpeechModel.consentNeeded)
                showConsent = false
                Task { await session.startRecording() }
            }, notNow: {
                showConsent = false
                // Someone else's phone listens: the text is there without this one.
                if session.isRunning { session.readAlong() }
            })
        }
    }

    private func leaveSaved() {
        session.dismissFinished()
        guard !statsAsked else { return }
        // After the saved khutbah is gone, never over it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { askStats = true }
    }

    // MARK: Cards over the khutbah

    private var cardOpen: Bool { showTranscript && (askToEnd || showQuiet || session.endsAt != nil) }

    @ViewBuilder private var cards: some View {
        if cardOpen {
            ZStack(alignment: .bottom) {
                Color.black.opacity(0.6).ignoresSafeArea()
                    .onTapGesture { if session.endsAt == nil { close() } }
                    .accessibilityHidden(true)
                Group {
                    // Very large text scrolls.
                    if let at = session.endsAt {
                        ViewThatFits(in: .vertical) {
                            prayerCard(at)
                            ScrollView { prayerCard(at) }
                        }
                    } else if askToEnd {
                        ViewThatFits(in: .vertical) {
                            endCard
                            ScrollView { endCard }
                        }
                    } else {
                        ViewThatFits(in: .vertical) {
                            QuietCard(close: close)
                            ScrollView { QuietCard(close: close) }
                        }
                    }
                }
                .transition(.move(edge: .bottom))
            }
            // VoiceOver stays on the card. Said here too, because a card's own
            // trait does not reach out of a scroll view.
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .transition(.opacity)
        }
    }

    private var endCard: some View {
        EndCard(message: endMessage, end: { askToEnd = false; session.close() }, stay: close)
    }

    private func prayerCard(_ at: Date) -> some View {
        PrayerCard(endsAt: at, end: { askToEnd = false; session.close() },
                   stay: { withAnimation(.spring(duration: 0.35)) { askToEnd = false; showQuiet = false; session.goOnAfterAll() } })
    }

    private func close() { withAnimation(.spring(duration: 0.35)) { askToEnd = false; showQuiet = false } }

    private var endMessage: LocalizedStringKey {
        if session.writesForLater { return "The text stays saved. The translation comes when you have internet again." }
        if session.hasUnsentSound { return "What your phone has heard is not sent yet and would be lost." }
        if session.items.isEmpty { return "The translation stops on your phone." }
        return "The translation stops on your phone. The text stays saved."
    }

    // MARK: Before the khutbah: one big button

    private var readyScreen: some View {
        VStack(spacing: 0) {
            HStack {
                Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                Spacer()
                Button { showSettings = true } label: { headerIcon("gearshape") }
                    .accessibilityLabel(Text("Settings"))
            }
            .padding(.horizontal, 18)
            .padding(.top, 6)

            // Very large text scrolls instead of being cut off.
            GeometryReader { geo in
                ScrollView {
                    readyContent.frame(maxWidth: .infinity, minHeight: geo.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
                .scrollClipDisabled(!typeSize.isAccessibilitySize)   // very large text would run over the date
            }
            if showsUpdate && !typeSize.isAccessibilitySize { UpdateBanner().transition(.opacity) }
        }
        .animation(.easeOut(duration: 0.25), value: showsUpdate)
    }

    /// Also in place of the locked screen, when nobody can say whether a khutbah runs here.
    private var showsUpdate: Bool {
        !session.isRunning && (updates.banner || updates.must && (gate.blocked || session.nearby == .unsure || session.nearby == .khutbah))
    }

    private var readyContent: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 12)
            Text(session.interrupted ? "The app was closed. Tap to go on." : session.isRunning ? "The khutbah is running" : session.stoppedByOwner ? "The translation is paused right now" : session.closed ? "Khutbahs are translated on Fridays" : "Tap when the khutbah begins")
                .font(.title.weight(.semibold))
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 28)

            bigButton.padding(.top, 36)
                .disabled(session.closed && !session.isRunning)
                .opacity(session.closed && !session.isRunning ? 0.35 : 1)

            Spacer(minLength: 12)
            if let f = session.finished, f.manuscript == nil, let why = reasonText(f.reason) {
                (Text(why) + Text(verbatim: " ") + Text("No text arrived, so nothing was saved."))
                    .font(.subheadline)
                    .foregroundStyle(Theme.text)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }
            if let p = session.problem { problemNote(p).padding(.top, 12) }
            Spacer(minLength: 12)
            // Very large text: below everything else, or it would lie on the button.
            if showsUpdate && typeSize.isAccessibilitySize { UpdateBanner().padding(.top, 12) }
        }
    }

    private func problemNote(_ p: LiveSession.Problem) -> some View {
        VStack(spacing: 6) {
            Text(p.text(recording: false))
                .font(.subheadline)
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)
            if p == .imprecise {
                Button { Task { await session.allowPrecise() } } label: { Text("Allow the precise location") }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.text)
                    .underline()
                    .frame(minHeight: 44)
            }
            if p == .imprecise || p == .noPosition {
                Button("Enter the code from the TV") { showCode = true }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.text)
                    .underline()
                    .frame(minHeight: 44)
            }
        }
        .padding(.horizontal, 32)
    }

    /// Always the same button. Behind it every phone listens: one of them
    /// sends the audio, the others keep a backup and take over if it stops.
    private var bigButton: some View {
        Button {
            if !SpeechModel.canTranslate { if session.isRunning { session.readAlong() } else { showDownload = true } }
            else if SendConsent.mustAsk(given: agreedLevel, needed: SpeechModel.consentNeeded) { showConsent = true }
            else { Task { await session.startRecording() } }
        } label: {
            VStack(spacing: 8) {
                Image(systemName: "translate")
                    .font(.system(size: 34, weight: .regular))
                    .symbolRenderingMode(.hierarchical)
                Text("Translate").font(.headline).lineLimit(1).minimumScaleFactor(0.4).padding(.horizontal, 12)
            }
            .foregroundStyle(Theme.text)
            .frame(width: 164, height: 164)
            .glassCircle(clear: true, interactive: true)
        }
        .buttonStyle(PressScale())
    }

    // MARK: During the khutbah

    private var readingScreen: some View {
        VStack(spacing: 0) {
            readingHeader
            if let code = session.testCode { testRunBar(code).padding(.horizontal, 16).padding(.bottom, 6) }
            Rectangle().fill(Theme.hairline).frame(height: 0.5)
            if let warning { NoticeCard(notice: warning).transition(.opacity) }
            transcript
        }
        // VoiceOver says a new warning at once; nobody has to find it.
        .onChange(of: warning?.spoken) { _, text in
            if let text { AccessibilityNotification.Announcement(text).post() }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { endButton }
        .animation(.easeOut(duration: 0.25), value: session.problem)
        .animation(.easeOut(duration: 0.25), value: session.soundTooPoor)
        .animation(.easeOut(duration: 0.25), value: session.soundUnclear)
        .animation(.easeOut(duration: 0.25), value: session.onPhone)
        .animation(.easeOut(duration: 0.25), value: session.paused)
    }

    /// In the place of the tab bar: pause, and the only way out, which asks first.
    private var endButton: some View {
        KhutbaButtons(paused: session.canPause || session.paused ? session.paused : nil, toggle: {
            if session.paused { session.goOn() } else { session.pause() }
        }, end: {
            if session.isDemo || (!session.wantsToHost && session.items.isEmpty) { session.close(); return }
            withAnimation(.spring(duration: 0.4)) { askToEnd = true }
        })
    }

    /// What is happening right now, in one word or two.
    private var statusWord: LocalizedStringKey {
        if session.isDemo { return "Sample khutbah, no microphone" }
        if session.paused { return "Paused" }
        if session.wantsToHost {
            if session.problem == .call { return "Microphone in use" }
            guard session.isHost else { return "Listening…" }
            switch session.onPhone {
            case .sending: return "Listening · sound is being sent"
            case .back: return "Your phone writes the text again"
            case .hot: return "Paused"
            case .off, .writing, .slow, .failing: return "Listening…"
            }
        }
        switch session.status {
        case .live: return session.isRunning ? "Live" : "Paused"
        case .waiting: return "Waiting for the khutbah"
        case .connecting: return "Connecting…"
        case .idle, .locating, .noSession: return "Looking for the khutbah near you"
        }
    }

    private var isActive: Bool {
        if session.paused { return false }
        return session.wantsToHost ? session.problem != .call && session.problem != .offline && session.onPhone != .hot : session.status == .live && (session.isRunning || session.isDemo)
    }

    /// The person let the phone write the text, and that changed just now.
    private var tellsAboutSound: Bool {
        session.isHost && session.wantsToHost && (session.onPhone == .sending || session.onPhone == .back)
    }

    private var readingHeader: some View {
        HStack(spacing: 8) {
            Circle().fill(isActive ? Theme.accent : Theme.tertiary).frame(width: 9, height: 9)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(session.isDemo ? String(localized: "Demo") : (session.placeName ?? String(localized: "Khutbah")))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.text)
                Group {
                    // That sound goes out comes before the number of readers: never hidden.
                    if isActive && session.listeners > 1 && !session.isDemo && !tellsAboutSound { Text("\(session.listeners) people reading") } else { Text(statusWord) }
                }
                .font(.footnote)
                .foregroundStyle(Theme.secondary)
                .lineLimit(tellsAboutSound ? 2 : 1)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            Button { showTextSize = true } label: { headerIcon("textformat.size") }
                .accessibilityLabel(Text("Text size and language"))
                .popover(isPresented: $showTextSize) {
                    TextSizeSlider(scale: $textScale, language: session.isDemo ? nil : $targetLang,
                                   link: session.isDemo ? nil : session.shareLinks?.reader,
                                   tv: session.isDemo ? nil : {
                                       showTextSize = false
                                       Analytics.track(.tvLink)
                                       // As below: first the menu, then the sheet.
                                       DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { showTV = true }
                                   },
                                   report: session.isDemo || session.sessionID == nil || session.items.isEmpty ? nil : {
                                       showTextSize = false
                                       // The menu has to be gone before the next card comes.
                                       DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { showReport = true }
                                   })
                        .presentationCompactAdaptation(.popover)
                        .presentationBackground(Theme.sheet)
                }
        }
        .padding(.leading, 18)
        .padding(.trailing, 12)
        .padding(.vertical, 6)
    }

    /// 44 points to touch, 36 to see.
    private func headerIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Theme.text)
            .frame(width: 36, height: 36)
            .glassCircle()
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    private var warning: Notice? {
        let mine = session.wantsToHost
        if session.paused { return .paused }
        if session.soundTooPoor {
            return Notice(symbol: "pause.fill", title: "Translation paused", text: mine
                ? "The sound is too unclear to translate. Please move the phone closer to a loudspeaker."
                : "The sound is too unclear to translate right now.")
        }
        if session.writesForLater {
            return Notice(symbol: "wifi.slash", title: "No internet", text: "Your phone keeps writing. The translation comes later.")
        }
        if let p = session.problem { return Notice(symbol: p.symbol, text: p.text(recording: mine)) }
        if let phoneWarning { return phoneWarning }
        guard session.soundUnclear else { return nil }
        return Notice(symbol: "waveform", title: "The sound is bad.", text: mine
            ? "There will probably be many mistakes now. Please move the phone closer to a loudspeaker."
            : "There will probably be many mistakes now.")
    }

    /// Only when no sound may be sent: then the text pauses or comes late.
    private var phoneWarning: Notice? {
        guard session.isHost, session.wantsToHost else { return nil }
        switch session.onPhone {
        case .hot: return Notice(symbol: "thermometer.high", text: "Your phone is too hot. The text goes on when it has cooled down.")
        case .slow: return Notice(symbol: "hourglass", text: "Your phone needs more time. The text comes later.")
        case .failing: return Notice(symbol: "exclamationmark.triangle.fill", text: "Your phone cannot write the text right now. It keeps trying.")
        case .off, .writing, .sending, .back: return nil
        }
    }

    /// The lines of the list. Before each block stands an empty one to scroll to.
    private var rows: [TranscriptRow] {
        let items = session.items, begins = Set(session.blocks), newest = session.blocks.last ?? 0
        var out: [TranscriptRow] = []
        for (i, item) in items.enumerated() {
            let first = begins.contains(i), last = i == items.count - 1 || begins.contains(i + 1)
            if first { out.append(TranscriptRow(id: Self.begin(i), kind: .begin)) }
            out.append(TranscriptRow(id: item.id.uuidString,
                                     kind: .item(item, BlockPlace(first: first, last: last, new: i >= newest))))
        }
        return out
    }

    private static func begin(_ index: Int) -> String { "block-\(index)" }

    /// Most people still read the block before. It moves to the top and the new
    /// one begins below it, at two thirds of the screen at the latest.
    private func showNewest(_ proxy: ScrollViewProxy) {
        let items = session.items, blocks = session.blocks
        guard blocks.count > 1, let new = blocks.last, new <= items.count, heights.screen > 0 else {
            withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
            return
        }
        // Lines that were never on the screen have no height: then it is a long block.
        let before = items[blocks[blocks.count - 2]..<new].reduce(CGFloat(0)) { $0 + (heights.of[$1.id.uuidString] ?? heights.screen) }
        let share = min(before / heights.screen, 0.62)
        withAnimation(.easeInOut(duration: 0.6)) { proxy.scrollTo(Self.begin(new), anchor: UnitPoint(x: 0, y: share)) }
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            // A List, not a LazyVStack: that one laid itself out without end on
            // iOS 26.5 when somebody scrolled back through very large text.
            List {
                Group {
                    if session.items.isEmpty {
                        if session.wantsToHost {
                            if session.pendingArabic.isEmpty && !session.paused { WaitingText() }
                        } else {
                            Text("The text appears here as soon as the imam speaks.")
                                .font(.body)
                                .foregroundStyle(Theme.secondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 120)
                                .padding(.horizontal, 32)
                        }
                    }
                    ForEach(rows) { row in
                        switch row.kind {
                        case .begin:
                            Color.clear.frame(height: 0).accessibilityHidden(true)
                        case .item(let item, let place):
                            ItemCard(item: item, showArabic: showArabic, scale: textScale, place: place)
                                .environment(\.readingLanguage, Languages.currentTarget)
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights.of[row.id] = $0 }
                                .transition(.opacity)
                        }
                    }
                    // What was said before the pause is still on its way.
                    if (session.status == .live || !session.pendingArabic.isEmpty) && isActive || session.paused && !session.pendingArabic.isEmpty {
                        PendingRow(arabic: session.pendingArabic, scale: textScale)
                    }
                    Color.clear.frame(height: 24).id("bottom")
                }
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
            .listStyle(.plain)
            .listRowSpacing(0)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 0)
            .keepsReadingPlace(place) { showNewest(proxy) }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights.screen = $0 }
            .onChange(of: session.items.count) {
                if place.mayFollow() { showNewest(proxy) }
            }
            // The grey line grows: whoever is at the end sees its newest words.
            .onChange(of: session.pendingArabic) {
                if place.mayFollow() { proxy.scrollTo("bottom", anchor: .bottom) }
            }
            .onAppear { proxy.scrollTo("bottom", anchor: .bottom) }
            .overlay(alignment: .bottom) {
                BackToLiveText(place: place, covered: cardOpen) {
                    withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
                }
            }
        }
    }

    /// Test run: code for the live view on the laptop, and the recording.
    private func testRunBar(_ code: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "testtube.2")
            Text("Test run \(code)").font(.caption.weight(.semibold))
            Text("openkhutbah.com/admin/test/\(code)").font(.caption2).foregroundStyle(Theme.secondary).lineLimit(1)
            Spacer()
            if !TestRun.lastFiles.isEmpty, !session.wantsToHost {
                ShareLink(items: TestRun.lastFiles) { Image(systemName: "square.and.arrow.up") }
            }
        }
        .foregroundStyle(Theme.accent)
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// The green light of the app. Behind the button on the start screen; it
/// glides up behind the header once the khutbah is shown.
struct GlowLight: View {
    let raised: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { geo in
            let size = max(geo.size.width, 300) * (raised ? 1.1 : 1.35)
            RadialGradient(colors: [Theme.glow.opacity(scheme == .dark ? 0.85 : 0.55), .clear],
                           center: .center, startRadius: 0, endRadius: size / 2)
                .frame(width: size, height: size)
                .position(x: geo.size.width / 2,
                          y: raised ? -size * 0.18 : geo.size.height * 0.5)
                .opacity(raised ? 0.38 : 1)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    /// Liquid Glass on iOS 26, a thin material before.
    @ViewBuilder func glassCircle(clear: Bool = false, interactive: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            let base: Glass = clear ? .clear : .regular
            self.glassEffect(interactive ? base.interactive() : base, in: Circle())
        } else {
            self.background(.ultraThinMaterial.opacity(clear ? 0.6 : 1), in: Circle())
                .overlay(Circle().stroke(.white.opacity(0.25), lineWidth: 0.5))
        }
    }
}

struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

// MARK: - Cards

struct ReadingLanguageKey: EnvironmentKey {
    static let defaultValue = "en"
}

extension EnvironmentValues {
    /// Language the translation is shown in (decides text direction and
    /// which verified Quran translation is used).
    var readingLanguage: String {
        get { self[ReadingLanguageKey.self] }
        set { self[ReadingLanguageKey.self] = newValue }
    }
}

/// True when the text is written in Arabic script (Arabic, Urdu, Persian...).
func isArabicScript(_ text: String) -> Bool {
    text.unicodeScalars.contains { (0x0600...0x06FF).contains($0.value) }
}

/// Where a line stands in its block: what was translated in one go.
struct BlockPlace: Equatable {
    let first, last, new: Bool
}

struct TranscriptRow: Identifiable {
    enum Kind { case begin, item(TranscriptItem, BlockPlace) }
    let id: String
    let kind: Kind
}

/// Measured while drawing. A class, so that measuring draws nothing anew.
final class RowHeights {
    var of: [String: CGFloat] = [:]
    var screen: CGFloat = 0
}

/// One line of the khutbah: original above, translation below. A line at the
/// side holds the sentences of a block together, green for the newest; Quran
/// verses sit in a soft box. Sizes never change while reading.
struct ItemCard: View {
    let item: TranscriptItem
    let showArabic: Bool
    let scale: Double
    /// nil in the archive, where nothing is new.
    var place: BlockPlace?
    /// Private test build: a line above the verses.
    var note: String?
    private var new: Bool { place?.new ?? false }
    @Environment(\.readingLanguage) private var lang

    /// Follows the text size set in iOS; "scale" is the Aa button on top.
    @ScaledMetric(relativeTo: .body) private var unit: CGFloat = 1

    private var rtl: Bool { Languages.target(lang).isRTL }
    /// Reading in Arabic: the words as spoken and the "translation" are the same.
    private func sameLanguage(_ original: String) -> Bool { lang == "ar" && isArabicScript(original) }

    var body: some View {
        if let place {
            card.padding(.leading, 8)
                .overlay(alignment: .leading) {
                    UnevenRoundedRectangle(topLeadingRadius: place.first ? 2 : 0, bottomLeadingRadius: place.last ? 2 : 0,
                                           bottomTrailingRadius: place.last ? 2 : 0, topTrailingRadius: place.first ? 2 : 0)
                        .fill(place.new ? Theme.accent : Theme.quietLine)
                        .frame(width: 4)
                        .padding(.top, place.first ? 8 : 0)
                        .padding(.bottom, place.last ? 8 : 0)
                        .padding(.leading, 8)
                        .accessibilityHidden(true)
                }
                .padding(.bottom, place.last ? 22 : 0)
        } else { card }
    }

    @ViewBuilder private var card: some View {
        switch item {
        case .speech(_, let ar, let en):
            VStack(alignment: .leading, spacing: 8) {
                if showArabic && !sameLanguage(ar) { original(ar, size: 19, color: new ? Theme.text : Theme.secondary) }
                translated(en, size: 20, weight: .medium, color: new ? Theme.text : Theme.read)
            }
            .padding(.vertical, 12)
            .padding(.leading, 18)
            .padding(.trailing, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .bottom) {
                if place == nil { Rectangle().fill(Theme.hairline).frame(height: 0.5).padding(.horizontal, 18) }
            }
        case .quran(_, let verses):
            let first = QuranIndex.shared.translation(of: verses[0], in: lang)
            let arabicOnly = lang == "ar"
            quranBox(title: verses.count == 1 ? verses[0].reference : rangeTitle(verses),
                     label: arabicOnly ? "" : first.isRequestedLanguage ? first.translator : "\(first.translator) · English") {
                if let note { Text(verbatim: note).font(.caption).foregroundStyle(Theme.secondary) }
                ForEach(verses) { v in
                    let t = QuranIndex.shared.translation(of: v, in: lang)
                    VStack(alignment: .leading, spacing: 4) {
                        original(v.arabic, size: 23, color: Theme.text)
                        if !arabicOnly {
                            translated("\(t.text) (\(v.ayah))", size: 19, weight: .regular, color: Theme.text,
                                       rtl: t.isRequestedLanguage ? rtl : false)
                        }
                    }
                }
            }
        case .hadith(_, let hadith, let ar, let said):
            box {
                Image(systemName: "quote.opening")
                Text(verbatim: "Hadith").font(.caption.weight(.semibold))
                Spacer()
                Text(verbatim: hadith.source).lineLimit(1).minimumScaleFactor(0.7).font(.caption.weight(.medium)).foregroundStyle(Theme.secondary)
            } content: {
                if !said.isEmpty {
                    HStack(spacing: 7) {
                        RoundedRectangle(cornerRadius: 3).fill(Theme.markSwatch).frame(width: 20, height: 12).accessibilityHidden(true)
                        Text("This was said in your khutbah").font(.caption).foregroundStyle(Theme.markText)
                    }
                }
                if showArabic { original(ar, size: 19, color: Theme.secondary) }
                marked(hadith.german, said)
                Text(verbatim: "HadeethEnc.com").font(.caption2).foregroundStyle(Theme.tertiary)
            }
        case .unverifiedQuran(_, let ar, let en):
            quranBox(title: String(localized: "Quran recitation"), label: String(localized: "AI translation")) {
                original(ar, size: 22, color: Theme.text)
                if !sameLanguage(ar) { translated(en, size: 19, weight: .regular, color: Theme.text) }
            }
        }
    }

    private func translated(_ text: String, size: CGFloat, weight: Font.Weight, color: Color, rtl: Bool? = nil) -> some View {
        let right = rtl ?? self.rtl
        return Text(text)
            .font(.system(size: size * scale * unit, weight: weight))
            .foregroundStyle(color)
            .lineSpacing(2)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)
    }

    private func rangeTitle(_ vs: [QuranVerse]) -> String {
        guard let f = vs.first, let l = vs.last else { return "" }
        return f.surah == l.surah ? "\(f.surahName) \(f.surah):\(f.ayah)–\(l.ayah)" : f.reference
    }

    /// The words as spoken (Arabic script right to left, other scripts left to right).
    private func original(_ text: String, size: CGFloat, color: Color) -> some View {
        let right = isArabicScript(text)
        return Text(text)
            .font(.system(size: size * scale * unit))
            .foregroundStyle(color)
            .lineSpacing(4)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)
    }

    private func quranBox<C: View>(title: String, label: String,
                                   @ViewBuilder _ content: () -> C) -> some View {
        box {
            Image(systemName: "book.closed")
            Text("Quran · \(title)").font(.caption.weight(.semibold))
            Spacer()
            Text(label).lineLimit(1).minimumScaleFactor(0.7).font(.caption2).foregroundStyle(Theme.tertiary)
        } content: { content() }
    }

    /// The German hadith, unchanged. What was said has a soft yellow ground.
    private func marked(_ text: String, _ said: [Range<Int>]) -> some View {
        let letters = Array(text.unicodeScalars)
        var out = AttributedString(), at = 0
        func add(_ to: Int, mark: Bool) {
            guard at < to, to <= letters.count else { return }
            var part = AttributedString(String(String.UnicodeScalarView(letters[at..<to])))
            if mark { part.backgroundColor = Theme.mark; part.foregroundColor = Theme.markedText }
            out += part
            at = to
        }
        for r in said { add(r.lowerBound, mark: false); add(r.upperBound, mark: true) }
        add(letters.count, mark: false)
        return Text(out)
            .font(.system(size: 19 * scale * unit))
            .foregroundStyle(Theme.text)
            .lineSpacing(3)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.layoutDirection, .leftToRight)
    }

    private func box<H: View, C: View>(@ViewBuilder _ head: () -> H, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) { head() }.foregroundStyle(Theme.accent)
            content()
        }
        .padding(14)
        .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

struct PendingRow: View {
    #if STORE
    private static let lines: Int? = 3
    #else
    private static let lines: Int? = nil   // early words come in at the end (EarlyText)
    #endif
    let arabic: String
    let scale: Double
    @Environment(\.layoutDirection) private var direction
    @ScaledMetric(relativeTo: .body) private var unit: CGFloat = 1

    var body: some View {
        let right = arabic.isEmpty ? direction == .rightToLeft : isArabicScript(arabic)
        HStack(alignment: .top, spacing: 10) {
            TypingDots()
            (arabic.isEmpty ? Text("Listening…") : Text(arabic))
                .font(.system(size: 16 * scale * unit))
                .foregroundStyle(Theme.tertiary)
                .lineLimit(Self.lines)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
    }
}

struct TypingDots: View {
    @State private var phase = 0.0
    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3) { i in
                Circle()
                    .fill(Theme.accent)
                    .frame(width: 6, height: 6)
                    .opacity(0.3 + 0.7 * abs(sin(phase + Double(i) * 0.6)))
            }
        }
        .padding(.top, 6)
        .onAppear {
            withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) { phase = .pi }
        }
    }
}

/// Size of the khutbah text, right where it is read.
struct TextSizeSlider: View {
    @Binding var scale: Double
    /// The language can change in the middle of the khutbah.
    var language: Binding<String>?
    /// For people without the app: the khutbah in the browser.
    var link: URL?
    /// The address for the TV, also while the khutbah runs.
    var tv: (() -> Void)?
    var report: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Very large text scrolls.
        if typeSize.isAccessibilitySize {
            ScrollView { rows }.scrollBounceBehavior(.basedOnSize)
        } else { rows }
    }

    private var rows: some View {
        VStack(spacing: 0) {
            slider
            if let language {
                Rectangle().fill(Theme.hairline).frame(height: 0.5)
                LanguageRow(title: String(localized: "Language"), languages: Languages.targets, selection: language,
                            color: Theme.text, minHeight: 56)
            }
            if let link {
                Rectangle().fill(Theme.hairline).frame(height: 0.5)
                ShareLink(item: link) {
                    HStack {
                        Text("Share live link")
                        Spacer()
                        Image(systemName: "square.and.arrow.up")
                    }
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 20)
                    .frame(minHeight: 56)
                    .contentShape(Rectangle())
                }
                .simultaneousGesture(TapGesture().onEnded { Analytics.track(.sharedLink) })
            }
            if let tv { row("TV in the mosque", "tv", tv) }
            if let report { row("Report khutbah", "flag", report) }
        }
        .frame(width: 290)
    }

    @ViewBuilder private func row(_ title: LocalizedStringKey, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Rectangle().fill(Theme.hairline).frame(height: 0.5)
        Button(action: action) {
            HStack {
                Text(title).multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: icon)
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 20)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
    }

    private var slider: some View {
        HStack(spacing: 14) {
            Text(verbatim: "A").font(.system(size: 15, weight: .semibold))
            Slider(value: $scale, in: 0.8...2.4) { Text("Text size") }
            Text(verbatim: "A").font(.system(size: 28, weight: .semibold))
        }
        .foregroundStyle(Theme.text)
        .tint(Theme.accent)
        .padding(.horizontal, 20)
        .frame(height: 72)
    }
}

extension LiveSession.Problem {
    /// Says what happens and what goes on by itself.
    func text(recording: Bool) -> LocalizedStringResource {
        switch self {
        case .offline: return recording
            ? "No internet. Your phone keeps listening and sends everything as soon as it can."
            : "No internet. The text goes on as soon as you are connected."
        case .server: return "The server does not answer. Your phone keeps trying."
        case .limit: return "Today's limit of the free service is reached. There is no more translation today."
        case .call: return "The microphone is in use, for example by a call. Listening continues afterwards."
        case .noPosition: return "Your position is not found yet. The app keeps trying."
        case .imprecise: return "Your location is too imprecise to find the mosque. Turn on “Precise Location” for Open Khutbah in Settings."
        case .micFailed: return "The microphone could not be started. Please try again."
        case .removed: return "This khutbah was removed because it was reported or misused."
        case .noServer: return "No server is set up yet. Play the sample khutbah in Settings to try the app."
        }
    }
}

/// Connects this phone with the TV in the mosque. One thing on each page: open
/// the address there, type in the code from there, done. After that the TV
/// shows only text from connected phones.
struct TVLinkSheet: View {
    private enum Page { case address, code, done, connected }

    @EnvironmentObject private var session: LiveSession
    @Environment(\.dismiss) private var dismiss
    @State private var page: Page = PairedTV.isPaired ? .connected : .address
    @State private var url: URL?
    @State private var problem: LocalizedStringKey?
    /// Counts the taps for two seconds, then the button says "Copy" again.
    @State private var copied = 0

    var body: some View {
        Group {
            switch page {
            case .address: address
            case .code: TVCodePage(back: { page = .address }, done: { page = .done })
            case .done:
                connected("Connected to the TV", session.wantsToHost
                          ? "The text now appears on the TV."
                          : "Tap “Translate” when the khutbah begins. The text then appears on the TV.") {
                    Button("Done") { dismiss() }.buttonStyle(MainButton())
                }
            case .connected:
                connected("This phone is connected", "The TV shows only text from connected phones.") {
                    Button("Connect another TV") { page = .address }
                        .font(.headline)
                        .foregroundStyle(Theme.accent)
                        .frame(maxWidth: .infinity, minHeight: 54)
                }
            }
        }
        // Even larger, the address and the field for the code would only be
        // found by scrolling.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .tint(Theme.accent)
        .background(Theme.background)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // MARK: 1. The address

    private var address: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                TVStepTitle(step: "Step 1 of 2", title: "Open this address on the TV",
                            text: "In the TV's browser, or on a laptop with a projector.")
                Group {
                    if let url {
                        Text(verbatim: "\(url.host() ?? "")\(url.port.map { ":\($0)" } ?? "")\(url.path())")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(Theme.text)
                            .textSelection(.enabled)
                            .environment(\.layoutDirection, .leftToRight)
                    } else if let problem {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(problem).foregroundStyle(Theme.text)
                            Button("Try again") { Task { await load() } }
                                .fontWeight(.semibold)
                                .frame(minHeight: 44)
                        }
                    } else {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("tv-address")
                .padding(.top, 14)
                if let url {
                    HStack {
                        ShareLink(item: url) { Label("Share", systemImage: "square.and.arrow.up") }
                        Spacer()
                        Button {
                            UIPasteboard.general.url = url
                            copied += 1
                            AccessibilityNotification.Announcement(String(localized: "Copied")).post()
                        } label: {
                            Label(copied > 0 ? "Copied" : "Copy", systemImage: copied > 0 ? "checkmark" : "doc.on.doc")
                        }
                        .task(id: copied) {
                            guard copied > 0 else { return }
                            try? await Task.sleep(for: .seconds(2))
                            if !Task.isCancelled { copied = 0 }
                        }
                    }
                    .font(.headline)
                    .frame(minHeight: 44)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 48)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            Button("Enter code") { page = .code }
                .buttonStyle(MainButton())
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .background(Theme.background)
        }
        .task { if url == nil { await load() } }
    }

    private func load() async {
        problem = nil
        do { url = try await session.screenAddress() }
        catch LiveSession.ScreenError.noPosition {
            problem = "Your phone does not know exactly where it is. Turn on location and try again in the mosque."
        } catch { problem = "Could not reach the server. Check your internet connection." }
    }

    // MARK: 3. Connected

    private func connected<B: View>(_ title: LocalizedStringKey, _ text: LocalizedStringKey, @ViewBuilder button: () -> B) -> some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 12) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 88))
                        .foregroundStyle(Theme.accent)
                        .padding(.bottom, 16)
                        .accessibilityHidden(true)
                    Text(title)
                        .font(.title.weight(.semibold))
                        .foregroundStyle(Theme.text)
                        .accessibilityAddTraits(.isHeader)
                    Text(text).foregroundStyle(Theme.secondary)
                }
                .multilineTextAlignment(.center)
                .padding(24)
                .frame(maxWidth: .infinity, minHeight: geo.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom) {
            button()
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .background(Theme.background)
        }
    }
}

private struct TVStepTitle: View {
    let step: LocalizedStringKey, title: LocalizedStringKey, text: LocalizedStringKey

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(step)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.secondary)
            Text(title)
                .font(.title.weight(.semibold))
                .foregroundStyle(Theme.text)
                .accessibilityAddTraits(.isHeader)
            Text(text)
                .foregroundStyle(Theme.secondary)
                .padding(.top, 4)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// 2. The code from the TV. The keyboard is open from the start, and the sixth
/// digit sends it.
private struct TVCodePage: View {
    let back: () -> Void, done: () -> Void
    @EnvironmentObject private var session: LiveSession
    @State private var code = ""
    @State private var message: LocalizedStringKey?
    @State private var busy = false

    init(back: @escaping () -> Void, done: @escaping () -> Void) {
        self.back = back
        self.done = done
    }

    var body: some View {
        ScrollViewReader { page in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Button("Back", action: back)
                        .font(.headline)
                        .foregroundStyle(Theme.accent)
                        .frame(minHeight: 44)
                    TVStepTitle(step: "Step 2 of 2", title: "Enter the code that the TV shows",
                                text: "Six digits. Then your phone connects by itself.")
                    VStack(alignment: .leading, spacing: 12) {
                        CodeDigits(code: $code)
                            .frame(maxWidth: .infinity, minHeight: 84)
                            .opacity(busy ? 0.4 : 1)
                            .overlay { if busy { ProgressView() } }
                            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        Text(message ?? "No code on the TV? Load the page there again.")
                            .foregroundStyle(message == nil ? Theme.secondary : Theme.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .id("code")
                    .padding(.top, 14)
                }
                .padding(.horizontal, 24)
                .padding(.top, 14)
                .padding(.bottom, 16)
            }
            .scrollBounceBehavior(.basedOnSize)
            // With very large text the field would lie behind the keyboard.
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
                withAnimation { page.scrollTo("code", anchor: .bottom) }
            }
            .onChange(of: code) {
                if !code.isEmpty { message = nil }
                if code.count == 6 { connect() }
            }
        }
    }

    private func connect() {
        guard !busy else { return }
        busy = true
        Task {
            do {
                switch try await session.pairWithTV(code: code) {
                case .paired:
                    AccessibilityNotification.Announcement(String(localized: "Connected to the TV")).post()
                    done()
                    return
                case .wrongCode: message = "This code is wrong or too old. Check the TV and try again."
                case .tooMany: message = "Too many attempts. Please try again later."
                }
            } catch { message = "Could not reach the server. Check your internet connection." }
            code = ""
            busy = false
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }
}

/// Six digits, large. A field of UIKit: it opens the keyboard by itself, which
/// @FocusState does not do in this sheet, and nothing rewrites what is typed.
private struct CodeDigits: UIViewRepresentable {
    @Binding var code: String

    final class Field: UITextField {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            open(after: 0)
        }

        /// The only thing to do on this page is typing: while it is there, the
        /// keyboard stays, also when something else has taken the focus away.
        func open(after delay: TimeInterval) {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, self.window != nil, !self.isFirstResponder else { return }
                _ = self.becomeFirstResponder()
            }
        }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var code: Binding<String>
        init(_ code: Binding<String>) { self.code = code }

        /// Arabic keyboards type ٠١٢: the server wants 012.
        static func digits(_ s: String) -> String {
            s.compactMap { $0.wholeNumberValue }.filter { (0...9).contains($0) }.map(String.init).joined()
        }

        func textField(_ field: UITextField, shouldChangeCharactersIn range: NSRange, replacementString new: String) -> Bool {
            let next = ((field.text ?? "") as NSString).replacingCharacters(in: range, with: new)
            return Self.digits(next).count <= 6
        }

        func textFieldDidEndEditing(_ field: UITextField) { (field as? Field)?.open(after: 0.3) }

        @objc func changed(_ field: UITextField) { code.wrappedValue = Self.digits(field.text ?? "") }
    }

    func makeCoordinator() -> Coordinator { Coordinator($code) }

    func makeUIView(context: Context) -> Field {
        let f = Field()
        f.delegate = context.coordinator
        f.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        f.font = UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: .systemFont(ofSize: 44, weight: .semibold), maximumPointSize: 60)
        f.textColor = UIColor(Theme.text)
        f.tintColor = UIColor(Theme.accent)
        f.textAlignment = .center
        f.keyboardType = .numberPad
        f.textContentType = .oneTimeCode
        f.adjustsFontSizeToFitWidth = true
        f.semanticContentAttribute = .forceLeftToRight
        f.accessibilityIdentifier = "pair-code"
        f.accessibilityLabel = String(localized: "Code from the TV")
        f.setContentHuggingPriority(.defaultLow, for: .horizontal)
        f.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return f
    }

    func updateUIView(_ f: Field, context: Context) {
        context.coordinator.code = $code
        if code.isEmpty, f.text?.isEmpty == false { f.text = "" }   // a new try
    }
}
