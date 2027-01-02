import CoreText
import SwiftUI
import UIKit
import KhutbaCore

struct LiveView: View {
    /// The khutbah is translated on this iPhone: LocalLivePage lies over this page, which then shows and asks nothing.
    var isReplaced = false
    @EnvironmentObject private var session: LiveSession
    @ObservedObject private var gate = LocationGate.shared
    @AppStorage("showArabic") private var showArabic = true
    @AppStorage("textScale") private var textScale = 1.0
    @AppStorage("targetLang") private var targetLang = Languages.currentTarget
    /// How much may be sent (SendConsent).
    @AppStorage("agreedLevel") private var agreedLevel = SendConsent.none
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
    @State private var catchesTap = false
    /// "Do Not Disturb", once after every start.
    @State private var showQuiet = false
    /// Statistics are off until the person agrees; asked once, after the first khutbah.
    @AppStorage("statsAsked") private var statsAsked = false
    /// The text follows the imam until the person scrolls back.
    @State private var place = ReadingPlace()
    @State private var heights = RowHeights()
    /// Where the list lies on the screen; the words below the branch need it.
    @State private var listRoom = CGRect.zero
    /// The words on the start screen: the tree stands above them.
    @State private var wordsHeight: CGFloat = 132
    @State private var titleHeight: CGFloat = 106
    @ObservedObject private var router = Router.shared
    @ObservedObject private var stats = StatsQuestion.shared
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.layoutDirection) private var direction

    /// The text is shown once someone chose to read or record.
    private var showTranscript: Bool { session.isOpen }
    private var staysOn: Bool { showTranscript && (session.isRunning || session.wantsToHost || session.isDemo || session.items.isEmpty) }

    /// Without the location the khutbah is not found by itself; the code on
    /// the mosque's TV leads to it too.
    private var noLocation: Bool {
        !showTranscript && !session.joinedByCode && (gate.blocked || gate.undecided || session.locationDenied)
    }

    /// The page and what it watches; the rest stands in `body` (Swift cannot work it all out at once).
    private var page: some View {
        ZStack {
            InkColor.paper.ignoresSafeArea()
            if isReplaced {
                EmptyView()
            } else if session.micDenied {
                MicOffView(openSettings: gate.openSettings, back: session.dismissMicOff).aboveMenu()
            } else if noLocation {
                if gate.undecided { LocationPrimerView { gate.ask() }.aboveMenu() }
                else {
                    // Not an inset: an empty one leaves a white strip on iOS 27.
                    VStack(spacing: 0) {
                        LocationOffView(openSettings: gate.openSettings, enterCode: { showCode = true })
                        if showsUpdate && !typeSize.isAccessibilitySize {
                            UpdateBanner().frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 30)
                                .background(InkColor.paper)
                        }
                    }
                    .aboveMenu()
                }
            } else if showTranscript { readingScreen.transition(.opacity) } else { readyScreen.transition(.opacity) }
        }
        .animation(.spring(duration: 0.6), value: showTranscript)
        .onChange(of: targetLang) { if showTranscript { session.changeLanguage() } }
        // A card that is on its way out no longer catches a tap.
        .overlay { if catchesTap { Color.clear.contentShape(Rectangle()).ignoresSafeArea().accessibilityHidden(true) } }
        .onChange(of: cardOpen) {
            // The second tap of a double tap must not hit what lay below the card.
            guard !cardOpen else { return }
            catchesTap = true
            Task { try? await Task.sleep(for: .milliseconds(450)); catchesTap = false }
        }
        .overlay { cards.allowsHitTesting(cardOpen).animation(.spring(duration: 0.4), value: session.endsAt) }
        // Someone else's translation is over: the screen may go dark again.
        .onChange(of: session.isRunning) { if !isReplaced { UIApplication.shared.isIdleTimerDisabled = staysOn } }
        // A new khutbah begins on an empty page.
        .onChange(of: session.items.isEmpty) { if session.items.isEmpty { place.follow() } }
    }

    var body: some View {
        page
        // Nothing may lie over the countdown.
        .onChange(of: session.endsAt) { if session.endsAt != nil { showTV = false; showReport = false; showTextSize = false } }
        .onChange(of: session.starts) { withAnimation(.spring(duration: 0.45)) { askToEnd = false; showQuiet = !session.writesForLater } }
        // Without internet the notice below it matters more, and "already running" would be wrong.
        .onChange(of: session.writesForLater) { _, offline in
            if offline { withAnimation(.spring(duration: 0.45)) { showQuiet = false } }
        }
        .fullScreenCover(item: Binding(get: { router.tab == .live ? session.finished.flatMap { $0.manuscript == nil ? nil : $0 } : nil },
                                       set: { if $0 == nil { session.dismissFinished() } })) { f in
            SavedView(finished: f, done: { leaveSaved() }, goOn: {
                session.dismissFinished()
                Task { await session.startRecording() }
            }, read: { id in
                leaveSaved()
                Router.shared.open(manuscript: id)
            })
        }
        .task(id: [onboarded, isReplaced]) {
            guard onboarded, !isReplaced, !router.hasAsked else { return }
            // The first screen and the logo have to be gone.
            try? await Task.sleep(for: .milliseconds(1300))
            await Notices.shared.refresh()
            if !Task.isCancelled && !showTranscript, let next = Router.nextQuestion {
                router.hasAsked = true
                withAnimation(.spring(duration: 0.45)) { router.question = next }
            }
        }
        .onChange(of: gate.status) {
            if gate.allowed { Task { await session.start() } }
        }
        .onChange(of: showTranscript, initial: true) { before, _ in
            // Reading must not switch the screen off.
            if !isReplaced { UIApplication.shared.isIdleTimerDisabled = staysOn }
            place.follow()
            // The khutbah comes first; the question comes again at the next start.
            if showTranscript { router.question = nil }
            if !showTranscript { askToEnd = false; showQuiet = false; showTextSize = false }
            // The khutbah ended by itself: the saved one must not wait behind this sheet.
            if before && !showTranscript { showTV = false; showReport = false }
        }
        #if DEBUG
        .onAppear {
            // For the screenshots of the build.
            if UserDefaults.standard.bool(forKey: "showConsent") { showConsent = true }
            if UserDefaults.standard.bool(forKey: "showDownload") { showDownload = true }
            if UserDefaults.standard.bool(forKey: "showCode") { showCode = true }
            if UserDefaults.standard.bool(forKey: "showTV") { showTV = true }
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
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { StatsQuestion.shared.isAsked = true }
    }

    // MARK: Cards over the khutbah

    private var cardOpen: Bool { showTranscript && (askToEnd || showQuiet || session.endsAt != nil) }

    @ViewBuilder private var cards: some View {
        if cardOpen {
            ZStack(alignment: .bottom) {
                InkColor.shade.ignoresSafeArea()
                    .onTapGesture { if session.endsAt == nil { close() } }
                    .accessibilityHidden(true)
                Group {
                    // Very large text scrolls inside the cards.
                    if let at = session.endsAt { prayerCard(at) } else if askToEnd { endCard } else { QuietCard(close: close) }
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

    // MARK: Before the khutbah: the tree, and one big word

    /// Very large text: the tree stands above the words and scrolls with them.
    private var large: Bool { typeSize.isAccessibilitySize }

    private var readyScreen: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide))
                .ink(InkRole(size: 17, weight: 460, line: 1.1))
                .foregroundStyle(InkColor.ink)
                .padding(.horizontal, 30)
                .padding(.top, 12)
                .padding(.bottom, 8)

            // Very large text scrolls instead of being cut off.
            GeometryReader { geo in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if large {
                            tree(textHeight: 0).frame(height: max(200, geo.size.height - titleHeight - 12))
                        } else {
                            Spacer(minLength: 0)
                        }
                        readyContent
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { wordsHeight = $0 }
                    }
                    .frame(maxWidth: .infinity, minHeight: geo.size.height, alignment: .leading)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
            }
        }
        // Not an inset: text that scrolls must end above the menu.
        .padding(.bottom, InkScreen.aboveMenu)
        .background {
            if !large {
                tree(textHeight: wordsHeight + InkScreen.aboveMenu + InkScreen.bottomEdge).ignoresSafeArea()
            }
        }
        .animation(.easeOut(duration: 0.25), value: showsUpdate)
    }

    /// The trunk stands where no words begin, also when they begin at the right.
    private func tree(textHeight: CGFloat) -> some View {
        OliveTreeView(textHeight: textHeight, moving: !covered)
            .scaleEffect(x: direction == .rightToLeft ? -1 : 1)
    }

    /// Also in place of the locked screen, when nobody can say whether a khutbah runs here.
    private var showsUpdate: Bool {
        !session.isRunning && (updates.banner || updates.must && (gate.blocked || session.nearby == .unsure || session.nearby == .khutbah))
    }

    /// A page or a card lies over the tree: then it need not move.
    private var covered: Bool {
        router.question != nil || showCode || showDownload || showConsent || showTV || showReport
            || stats.isAsked || session.finished?.manuscript != nil || updates.must && session.mayLock
    }

    /// Something stands below the sentence: a reason, a problem, the update.
    private var hasNotes: Bool { showsUpdate || session.problem != nil || stoppedWithoutText != nil || session.savesLastWords }

    private var readyContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            translate
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { titleHeight = $0 }
            if session.savesLastWords {
                VStack(alignment: .leading, spacing: 10) {
                    Text("The last sentences are still being saved.").ink(.small).foregroundStyle(InkColor.ink)
                    InkRunningLine().frame(width: 120)
                }
                .padding(.leading, 30)
                .padding(.top, 15)
            } else if let why = stoppedWithoutText {
                (Text(why) + Text(verbatim: " ") + Text("No text arrived, so nothing was saved."))
                    .ink(.small)
                    .foregroundStyle(InkColor.ink)
                    .padding(.leading, 30)
                    .padding(.top, 15)
            }
            if let p = session.problem { problemNote(p).padding(.leading, 30).padding(.top, 15) }
            if showsUpdate { UpdateBanner().padding(.leading, 30).padding(.top, 20).transition(.opacity) }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        // At the right stands the trunk.
        .frame(maxWidth: large ? .infinity : 332, alignment: .leading)
        .padding(.trailing, large ? 28 : 0)
        .padding(.bottom, hasNotes ? 12 : 26)
    }

    private var stoppedWithoutText: LocalizedStringKey? {
        guard let f = session.finished, f.manuscript == nil else { return nil }
        return reasonText(f.reason)
    }

    private var resting: Bool { session.closed && !session.isRunning }

    private var sentence: LocalizedStringKey {
        if resting { return session.stoppedByOwner ? "The translation is paused right now" : "Khutbahs are translated on Fridays" }
        if session.interrupted { return "The app was closed. Tap to go on." }
        if session.isRunning { return "The khutbah is running" }
        if session.stoppedByOwner { return "The translation is paused right now" }
        return "Tap when the khutbah begins"
    }

    /// The word and its sentence: a tap on either begins. VoiceOver reads the
    /// sentence by itself, the button is only "Translate".
    private var translate: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button(action: begin) {
                Text("Translate")
                    .ink(.display)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .foregroundStyle(InkColor.ink)
                    .padding(.leading, 28)
                    .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressDim())
            .opacity(resting ? 0.35 : 1)
            Text(sentence)
                .ink(InkRole(size: 18, weight: 440, line: 1.28))
                .foregroundStyle(InkColor.quiet)
                .frame(maxWidth: large ? .infinity : 288, minHeight: hasNotes ? 0 : 46, alignment: .topLeading)
                .padding(.leading, 30)
                .contentShape(Rectangle())
                .onTapGesture { if !resting { begin() } }
        }
        .disabled(resting)
    }

    /// Always the same button. Behind it every phone listens: one of them
    /// sends the audio, the others keep a backup and take over if it stops.
    private func begin() {
        if !SpeechModel.canTranslate { if session.isRunning { session.readAlong() } else { showDownload = true } }
        else if SendConsent.mustAsk(given: agreedLevel, needed: SpeechModel.consentNeeded) { showConsent = true }
        else { Task { await session.startRecording() } }
    }

    private func problemNote(_ p: LiveSession.Problem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(p.text(recording: false))
                .ink(.small)
                .foregroundStyle(InkColor.ink)
            if p == .imprecise {
                Button { Task { await session.allowPrecise() } } label: { Text("Allow the precise location") }
                    .buttonStyle(InkLink())
            }
            if p == .imprecise || p == .noPosition {
                Button("Enter the code from the TV") { showCode = true }
                    .buttonStyle(InkLink())
            }
        }
    }

    // MARK: During the khutbah

    private var readingScreen: some View {
        VStack(spacing: 0) {
            readingHeader
            InkHeadThread(level: level, paused: !moves).opacity(waits && !branchInList ? 0 : 1)
            VStack(spacing: 0) {
                if let code = session.testCode { testRunBar(code).padding(.horizontal, 16).padding(.vertical, 6) }
                if let warning { NoticeCard(notice: warning).transition(.opacity) }
                transcript
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { endButton }
            .accessibilityHidden(showTextSize)
            .overlay(alignment: .top) { textSizeMenu }
        }
        .background { if waits && !branchInList { branch } }
        // VoiceOver says a new warning at once; nobody has to find it.
        .onChange(of: warning?.spoken) { _, text in
            if let text { AccessibilityNotification.Announcement(text).post() }
        }
        .animation(.easeOut(duration: 0.25), value: session.problem)
        .animation(.easeOut(duration: 0.25), value: session.soundTooPoor)
        .animation(.easeOut(duration: 0.25), value: session.soundUnclear)
        .animation(.easeOut(duration: 0.25), value: session.onPhone)
        .animation(.easeOut(duration: 0.25), value: session.paused)
    }

    /// Only the phone that listens knows how loud it is.
    private var level: (() -> Double)? {
        guard session.wantsToHost, !session.isDemo else { return nil }
        let session = self.session
        return { Double(session.soundLevel) }
    }

    /// The threads move while something is heard here, also without internet.
    private var moves: Bool { isActive || session.writesForLater && !session.paused }

    // MARK: Nobody has spoken yet: the branch listens

    private var waits: Bool {
        session.items.isEmpty && session.wantsToHost && session.pendingArabic.isEmpty
    }

    /// Not while the band above says that it is paused, or that a call has the microphone.
    private var hears: Bool { !session.paused && session.problem != .call }

    /// Large text needs the whole page and scrolls: then the branch scrolls too.
    private var branchInList: Bool { typeSize >= .xxLarge }

    private var listens: OliveBranchView {
        let session = self.session
        return OliveBranchView(level: { session.soundLevel }, moving: !cardOpen && !showTextSize && !session.paused)
    }

    private var branch: some View {
        GeometryReader { room in
            listens
                .frame(width: room.size.width)
                // On a short phone the words begin higher: the branch keeps clear of them.
                .offset(y: OliveBranchView.top * room.size.width / 402 - (room.size.height < 700 ? 20 : 0))
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    @ViewBuilder private var waiting: some View {
        if branchInList {
            listens
                .frame(height: 150)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .environment(\.layoutDirection, .leftToRight)   // it grows in from the right
            WaitingText().opacity(hears ? 1 : 0)
        } else {
            // Below the branch; on a tall phone a little lower, as in the design.
            let branchEnd = 372 * listRoom.width / 402 - listRoom.minY
            WaitingText().opacity(hears ? 1 : 0).padding(.top, max(0, branchEnd, listRoom.height * 0.565))
        }
    }

    /// In the place of the menu: pause, and the only way out, which asks first.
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
        case .live: return session.isRunning ? "Live" : "Nobody is translating right now"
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
            VStack(alignment: .leading, spacing: 1) {
                Text(session.isDemo ? String(localized: "Demo") : (session.placeName ?? String(localized: "Khutbah")))
                    .ink(InkRole(size: 18, weight: 640, tracking: -0.01, line: 1.2))
                    .foregroundStyle(InkColor.ink)
                Group {
                    // That sound goes out comes before the number of readers: never hidden.
                    if isActive && session.listeners > 1 && !session.isDemo && !tellsAboutSound { Text("\(session.listeners) people reading") } else { Text(statusWord) }
                }
                .ink(InkRole(size: 16, weight: 400, line: 1.3, style: .callout))
                .foregroundStyle(InkColor.quiet)
                .lineLimit(tellsAboutSound ? 2 : 1)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            Button { withAnimation(.easeOut(duration: 0.2)) { showTextSize.toggle() } } label: { textSizeSign }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Text size and language"))
                .accessibilityAddTraits(showTextSize ? .isSelected : [])
        }
        .padding(.leading, 28)
        .padding(.trailing, 18)
        .frame(minHeight: 56)
    }

    /// Small A, large A; the red stroke says that the menu is open.
    private var textSizeSign: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(verbatim: "A").font(Font(InkFont.uiFont(.strong, size: 17) as CTFont))
            Text(verbatim: "A").font(Font(InkFont.uiFont(.strong, size: 25) as CTFont))
        }
        .foregroundStyle(InkColor.ink)
        .frame(width: 48, height: 48)
        .overlay(alignment: .bottom) {
            if showTextSize { Rectangle().fill(InkColor.red).frame(width: 34, height: 2.5).padding(.bottom, 3) }
        }
        .contentShape(Rectangle())
    }

    /// Comes out below the header; a tap beside it or on the sign closes it.
    @ViewBuilder private var textSizeMenu: some View {
        if showTextSize {
            ZStack(alignment: .top) {
                InkColor.shade
                    .ignoresSafeArea(edges: .bottom)
                    .contentShape(Rectangle())
                    .onTapGesture { closeTextSize() }
                    .accessibilityHidden(true)
                TextSizeSlider(scale: $textScale, language: session.isDemo ? nil : $targetLang,
                               link: session.isDemo ? nil : session.shareLinks?.reader,
                               tv: session.isDemo ? nil : {
                                   closeTextSize()
                                   Analytics.track(.tvLink)
                                   // First the menu goes, then the sheet comes.
                                   DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { showTV = true }
                               },
                               report: session.isDemo || session.sessionID == nil || session.items.isEmpty ? nil : {
                                   closeTextSize()
                                   DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { showReport = true }
                               })
                    .padding(.vertical, 6)
                    .background(InkColor.paper)
                    .accessibilityElement(children: .contain)
                    .accessibilityAction(.escape) { closeTextSize() }
            }
            .transition(.opacity)
        }
    }

    private func closeTextSize() { withAnimation(.easeOut(duration: 0.2)) { showTextSize = false } }

    private var warning: Notice? {
        let mine = session.wantsToHost
        if session.paused { return .paused }
        if session.soundTooPoor {
            return Notice(symbol: "waveform", title: "Translation paused", text: mine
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
                            if waits { waiting }
                        } else {
                            Text("The text appears here as soon as the imam speaks.")
                                .ink(InkRole(size: 20, weight: 400, line: 1.4, style: .title3))
                                .foregroundStyle(InkColor.quiet)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, 116)
                                .padding(.leading, 28)
                                .padding(.trailing, 60)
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
                    } else if session.paused && session.wantsToHost && !session.items.isEmpty {
                        // The beads stand still.
                        InkListening(paused: true).padding(.leading, 27).padding(.vertical, 12)
                            .frame(maxWidth: .infinity, alignment: .leading)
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
            .environment(\.threadVoice, ThreadVoice(level: level, moves: moves, paused: session.paused))
            .keepsReadingPlace(place) { showNewest(proxy) }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights.screen = $0 }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { listRoom = $0 }
            .onChange(of: session.items.count) {
                if place.mayFollow() { showNewest(proxy) }
            }
            // The grey line grows: whoever is at the end sees its newest words.
            .onChange(of: session.pendingArabic) {
                if place.mayFollow() { proxy.scrollTo("bottom", anchor: .bottom) }
            }
            .onAppear { proxy.scrollTo("bottom", anchor: .bottom) }
            .overlay(alignment: .bottom) {
                BackToLiveText(place: place, covered: cardOpen || showTextSize) {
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
            Text("openkhutbah.com/admin/test/\(code)").font(.caption2).foregroundStyle(InkColor.quiet).lineLimit(1)
            Spacer()
            if !TestRun.lastFiles.isEmpty, !session.wantsToHost {
                ShareLink(items: TestRun.lastFiles) { Image(systemName: "square.and.arrow.up") }
            }
        }
        .foregroundStyle(InkColor.ink)
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(InkColor.surface)
    }
}

extension InkScreen {
    /// From the area of the page down to the words above the menu.
    @MainActor static var aboveMenu: CGFloat { bottomEdge > 0 ? 74 : 62 }
}

extension View {
    /// A page that does not scroll leaves the room for Live, Archive, Settings.
    @MainActor func aboveMenu() -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: InkScreen.aboveMenu) }
            .background(InkColor.paper.ignoresSafeArea())
    }
}

private struct PressDim: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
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

/// The app's own font has only Latin letters; everything else is set in the font of the phone.
func isLatinScript(_ text: String) -> Bool {
    guard let first = text.unicodeScalars.first(where: { $0.properties.isAlphabetic }) else { return true }
    return first.value < 0x0370 || (0x1E00...0x1EFF).contains(first.value)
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

/// One line of the khutbah: original above, translation below. A woollen thread
/// at the side holds the sentences of a block together, red for the newest; Quran
/// verses and hadiths lie on a soft ground below a woven edge. Sizes never change
/// while reading.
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
    @Environment(\.legibilityWeight) private var legibility

    /// Follows the text size set in iOS; "scale" is the Aa button on top.
    @ScaledMetric(relativeTo: .body) private var unit: CGFloat = 1

    private var rtl: Bool { Languages.target(lang).isRTL }
    /// Reading in Arabic: the words as spoken and the "translation" are the same.
    private func sameLanguage(_ original: String) -> Bool { lang == "ar" && isArabicScript(original) }

    var body: some View {
        if let place {
            card.overlay(alignment: .leading) { BlockThread(place: place) }
                .padding(.bottom, place.last ? 22 : 0)
        } else { card }
    }

    @ViewBuilder private var card: some View {
        switch item {
        case .speech(_, let ar, let en):
            VStack(alignment: .leading, spacing: 8) {
                if showArabic && !sameLanguage(ar) { original(ar, size: 19, color: new ? InkColor.ink : InkColor.quiet) }
                translated(en, size: 20, weight: 520, color: new ? InkColor.ink : Theme.read)
            }
            .padding(.vertical, place == nil ? 12 : 8)
            .padding(.leading, 28)   // beside a block stands the thread
            .padding(.trailing, place == nil ? 28 : 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        case .quran(_, let verses):
            let first = QuranIndex.shared.translation(of: verses[0], in: lang)
            let arabicOnly = lang == "ar"
            quranBox(title: verses.count == 1 ? verses[0].reference : rangeTitle(verses),
                     label: arabicOnly ? "" : first.isRequestedLanguage ? first.translator : "\(first.translator) · English") {
                if let note { Text(verbatim: note).ink(.note).foregroundStyle(InkColor.quiet) }
                ForEach(verses) { v in
                    let t = QuranIndex.shared.translation(of: v, in: lang)
                    VStack(alignment: .leading, spacing: 4) {
                        original(v.arabic, size: 23, color: InkColor.ink)
                        if !arabicOnly {
                            translated("\(t.text) (\(v.ayah))", size: 19, weight: 400, color: InkColor.ink,
                                       rtl: t.isRequestedLanguage ? rtl : false)
                        }
                    }
                }
            }
        case .hadith(_, let hadith, let ar, let said):
            box {
                // With large text there is no room for both on one line.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        hadithTitle.lineLimit(1)
                        Spacer(minLength: 0)
                        source(hadith.source).lineLimit(1)
                    }
                    VStack(alignment: .leading, spacing: 0) { hadithTitle; source(hadith.source) }
                }
            } content: {
                if !said.isEmpty {
                    HStack(spacing: 8) {
                        Rectangle().fill(InkColor.markSwatch).frame(width: 20, height: 12).accessibilityHidden(true)
                        Text("This was said in your khutbah").ink(.small).foregroundStyle(InkColor.ink)
                    }
                }
                if showArabic { original(ar, size: 19, color: InkColor.quiet) }
                marked(hadith.german, said)
                Text(verbatim: "HadeethEnc.com").ink(.note).foregroundStyle(InkColor.quiet)
            }
        case .unverifiedQuran(_, let ar, let en):
            quranBox(title: String(localized: "Quran recitation"), label: String(localized: "AI translation")) {
                original(ar, size: 22, color: InkColor.ink)
                if !sameLanguage(ar) { translated(en, size: 19, weight: 400, color: InkColor.ink) }
            }
        }
    }

    private var hadithTitle: some View { Text(verbatim: "Hadith").ink(.smallStrong) }

    private func source(_ name: String) -> some View {
        Text(verbatim: name).ink(.note).foregroundStyle(InkColor.quiet)
    }

    /// Text to read: the size set here, times the one set in iOS.
    private func reading(_ text: Text, in script: String, size: CGFloat, weight: CGFloat, color: Color, right: Bool) -> some View {
        let role = InkRole(size: size, weight: weight)
        let real: CGFloat = size * CGFloat(scale) * unit
        let system = !isLatinScript(script)
        let font = InkFont.uiFont(role, size: real, bold: legibility == .bold, system: system)
        return text
            .font(Font(font as CTFont))
            .foregroundStyle(color)
            .lineSpacing(InkFont.isOwn(system: system) ? real * 0.12 : 2)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)
    }

    private func translated(_ text: String, size: CGFloat, weight: CGFloat, color: Color, rtl: Bool? = nil) -> some View {
        reading(Text(text), in: text, size: size, weight: weight, color: color, right: rtl ?? self.rtl)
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
            VStack(alignment: .leading, spacing: 0) {
                Text("Quran · \(title)").ink(.smallStrong)
                if !label.isEmpty { Text(label).ink(.note).foregroundStyle(InkColor.quiet) }
            }
        } content: { content() }
    }

    /// The German hadith, unchanged. What was said has a soft yellow ground.
    private func marked(_ text: String, _ said: [Range<Int>]) -> some View {
        let letters = Array(text.unicodeScalars)
        var out = AttributedString(), at = 0
        func add(_ to: Int, mark: Bool) {
            guard at < to, to <= letters.count else { return }
            var part = AttributedString(String(String.UnicodeScalarView(letters[at..<to])))
            if mark { part.backgroundColor = InkColor.mark; part.foregroundColor = InkColor.markedText }
            out += part
            at = to
        }
        for r in said { add(r.lowerBound, mark: false); add(r.upperBound, mark: true) }
        add(letters.count, mark: false)
        return reading(Text(out), in: text, size: 19, weight: 400, color: InkColor.ink, right: false)
    }

    private func box<H: View, C: View>(@ViewBuilder _ head: () -> H, @ViewBuilder content: () -> C) -> some View {
        let top = head(), inside = content()
        return InkVerseBlock {
            VStack(alignment: .leading, spacing: 8) {
                top.foregroundStyle(InkColor.ink)
                inside
            }
        }
        .padding(.leading, 28)
        .padding(.trailing, place == nil ? 28 : 14)
        .padding(.vertical, 7)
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
    @Environment(\.threadVoice) private var voice
    @ScaledMetric(relativeTo: .body) private var unit: CGFloat = 1

    var body: some View {
        let right = arabic.isEmpty ? direction == .rightToLeft : isArabicScript(arabic)
        HStack(alignment: .top, spacing: 3) {
            InkListening(paused: voice?.paused ?? true).padding(.top, 4)
            (arabic.isEmpty ? Text("Listening…") : Text(arabic))
                .font(words)
                .foregroundStyle(InkColor.quiet)
                .lineLimit(Self.lines)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.layoutDirection, right ? .rightToLeft : .leftToRight)
        }
        .padding(.leading, 27)
        .padding(.trailing, 20)
        .padding(.vertical, 10)
    }

    private var words: Font {
        let size: CGFloat = 17 * CGFloat(scale) * unit
        return Font(InkFont.uiFont(.body, size: size, system: !isLatinScript(arabic)) as CTFont)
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

    var body: some View {
        // Very large text scrolls.
        ViewThatFits(in: .vertical) {
            rows
            ScrollView { rows }.scrollBounceBehavior(.basedOnSize)
        }
    }

    private var rows: some View {
        VStack(spacing: 0) {
            InkTextSizeSlider(scale: $scale, look: .wool)
            if let language {
                InkLine()
                LanguageRow(title: String(localized: "Language"), languages: Languages.targets, selection: language,
                            color: InkColor.quiet, line: false)
            }
            if let link {
                InkLine()
                ShareLink(item: link) { label("Share live link") }
                    .buttonStyle(.plain)
                    .simultaneousGesture(TapGesture().onEnded { Analytics.track(.sharedLink) })
            }
            if let tv { row("TV in the mosque", tv) }
            if let report { row("Report khutbah", report) }
        }
        .padding(.horizontal, 28)
        .frame(maxWidth: .infinity)
    }

    private func label(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .ink(.body)
            .multilineTextAlignment(.leading)
            .foregroundStyle(InkColor.ink)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .contentShape(Rectangle())
    }

    @ViewBuilder private func row(_ title: LocalizedStringKey, _ action: @escaping () -> Void) -> some View {
        InkLine()
        Button(action: action) { label(title) }.buttonStyle(.plain)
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
