#if !STORE
import KhutbaCore
import SwiftUI
import UIKit

// Only in builds for our own phones: the khutbah is translated on the iPhone
// itself (LocalKhutbah). Here are the switch for it and its download.

/// The switch. On the screen it only counts once the model is there.
@MainActor
final class LocalMode: ObservableObject {
    static let shared = LocalMode()
    /// OWNTEST is set for our own phones; the tests of the app ask with -localMode.
    static var offered: Bool {
        #if OWNTEST
        return true
        #else
        return UserDefaults.standard.object(forKey: "localMode") != nil
        #endif
    }

    /// The app shows the khutbah translated on this iPhone.
    @Published private(set) var active: Bool
    private static let key = "localTranslation"

    private init() {
        active = Self.offered && (LocalBench.asked || UserDefaults.standard.bool(forKey: Self.key) && LocalTranslator.isThere)
        #if DEBUG
        if UserDefaults.standard.string(forKey: "localMode") == "on" { active = true; LocalKhutbah.saveSample() }
        #endif
    }

    func turn(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: Self.key)
        if !on { Router.shared.liveHidesMenu = false }
        withAnimation(.easeOut(duration: 0.25)) { active = on && LocalTranslator.isThere }
    }
}

/// Loads the model: only over Wi-Fi, also while the app is closed, and goes on
/// after a break. The same loader as for the speech recognition.
@MainActor
final class LocalModel: ObservableObject {
    static let shared = LocalModel()
    enum State: Equatable { case off, loading(Int64), checking, ready, noSpace, failed }

    @Published private(set) var state = State.off
    private let package = SpeechPackage.translation
    private var file: SpeechPackage.File { package.files[0] }
    private var loader: SpeechLoader?
    private var busy = false
    private var tries = 0
    private static let key = "localModelWanted"
    private var wanted: Bool {
        get { UserDefaults.standard.bool(forKey: Self.key) }
        set { UserDefaults.standard.set(newValue, forKey: Self.key) }
    }

    static var gigabytes: String { size(SpeechPackage.translation.files[0].bytes) }
    static func size(_ bytes: Int64) -> String {
        (Double(bytes) / 1_000_000_000).formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "de")))
    }

    private init() {
        if LocalTranslator.isThere { state = .ready } else if wanted { state = .loading(0); step() }
    }

    func load() {
        guard state != .ready else { return }
        wanted = true; tries = 0
        state = .loading(0)
        step()
    }

    /// Also stops a download.
    func delete() {
        wanted = false
        state = .off
        LocalTranslator.shared.unload()
        let folder = package.folder
        guard let loader else { try? FileManager.default.removeItem(at: folder); return }
        loader.cancelAll { [weak self] in
            guard self?.wanted != true else { return }
            try? FileManager.default.removeItem(at: folder)
        }
    }

    func backgroundEvents(_ done: @escaping () -> Void) { open().whenDelivered = done }

    private func open() -> SpeechLoader {
        if let loader { return loader }
        let new = SpeechLoader(package, onProgress: { [weak self] _, bytes in
            Task { @MainActor in if let self, self.wanted, case .loading = self.state { self.state = .loading(bytes) } }
        }, onEnd: { [weak self] _, worked in
            Task { @MainActor in self?.ended(worked) }
        })
        loader = new
        return new
    }

    private func ended(_ worked: Bool) {
        guard wanted else { return }
        if worked { step(); return }
        // A missing connection is not a failure, iOS waits for it by itself.
        tries += 1
        guard tries < 4 else { wanted = false; state = .failed; return }
        Task { try? await Task.sleep(for: .seconds(tries * 3)); step() }
    }

    private func step() {
        guard wanted, !busy else { return }
        busy = true
        Task { await go(); busy = false }
    }

    private func go() async {
        if LocalTranslator.isThere { state = .ready; return }
        if SpeechModel.size(package.part(file)) > 0 {
            state = .checking
            let good = await SpeechModel.isWhole(package.part(file), file)
            guard wanted else { return }
            if good {
                try? FileManager.default.removeItem(at: package.whole(file))
                try? FileManager.default.moveItem(at: package.part(file), to: package.whole(file))
                state = LocalTranslator.isThere ? .ready : .failed
                return
            }
            try? FileManager.default.removeItem(at: package.part(file))
            tries += 1
            guard tries < 3 else { wanted = false; state = .failed; return }
            state = .loading(0)
        }
        let first = loader == nil
        let loader = open()
        // Just started: iOS first hands over what was finished meanwhile.
        if first { try? await Task.sleep(for: .seconds(1)) }
        guard wanted, !package.isThere(file) else { return }
        let running = await loader.running()
        if let bytes = running[file.name] { state = .loading(bytes); return }
        let free = await Task.detached { SpeechModel.freeSpace() }.value
        guard wanted else { return }
        // Room for the file, and a little for the phone itself.
        if let free, free < file.bytes + 1_000_000_000 { wanted = false; state = .noSpace; return }
        loader.start(file, mobile: false)
    }
}

/// In the settings, only in builds for our own phones.
struct LocalModeSection: View {
    @ObservedObject private var model = LocalModel.shared
    @ObservedObject private var mode = LocalMode.shared
    @ObservedObject private var speech = SpeechDownload.shared
    @ObservedObject private var khutbah = LocalKhutbah.shared
    @EnvironmentObject private var session: LiveSession
    @State private var askToDelete = false

    private var hears: Bool { SpeechModel.of("ar")?.state == .ready }
    private var busy: Bool {
        switch khutbah.state {
        case .loading, .running, .ending: return true
        case .idle, .failed: return session.wantsToHost
        }
    }
    /// Switching off always works, unless a khutbah runs.
    private var ready: Bool { !busy && (mode.active || model.state == .ready && hears) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            InkGroupTitle(LocalizedStringKey("Nur in deiner Version"))
            InkSwitchLine(verbatim: "Auf dem iPhone übersetzen",
                          isOn: Binding(get: { mode.active }, set: { mode.turn($0) }))
                .disabled(!ready)
                .accessibilityIdentifier("localMode")
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "Übersetzungsmodell").ink(.body).foregroundStyle(InkColor.ink)
                    Text(verbatim: line).ink(.small).monospacedDigit().foregroundStyle(InkColor.quiet)
                    if case .loading(let bytes) = model.state {
                        ProgressView(value: min(Double(bytes) / Double(SpeechPackage.translation.files[0].bytes), 1))
                            .tint(InkColor.red)
                            .padding(.top, 6)
                            .accessibilityHidden(true)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                button
            }
            .padding(.vertical, 8)
            .overlay(alignment: .bottom) { InkLine() }
            .sheet(isPresented: $askToDelete) {
                InkQuestionSheet {
                    InkQuestion(title: "Übersetzungsmodell löschen?",
                                text: "Das macht \(LocalModel.gigabytes) GB frei. Deine Khutbahs bleiben.",
                                yes: "Löschen",
                                confirm: { askToDelete = false; model.delete() },
                                cancel: { askToDelete = false })
                }
            }
            InkHint(verbatim: footer)
        }
    }

    private var line: String {
        switch model.state {
        case .off: return "Nicht geladen, \(LocalModel.gigabytes) GB"
        case .loading(let bytes): return "Lädt im WLAN, \(LocalModel.size(bytes)) von \(LocalModel.gigabytes) GB"
        case .checking: return "Wird geprüft"
        case .ready: return "Geladen, \(LocalModel.gigabytes) GB"
        case .noSpace: return "Zu wenig Platz, \(LocalModel.gigabytes) GB und etwas Reserve nötig"
        case .failed: return "Laden ging nicht"
        }
    }

    private var footer: String {
        if !mode.active && model.state == .ready && !hears { return "Es fehlen noch die Sprachmodelle darüber. Lade sie, dann kannst du umschalten." }
        if busy { return "Umschalten geht, wenn die laufende Khutbah beendet ist." }
        return "Arabisch nach Deutsch, ohne Internet. Die App muss dabei offen bleiben. Solange das an ist, zeigt das Archiv die Khutbahs von diesem iPhone."
    }

    @ViewBuilder private var button: some View {
        switch model.state {
        case .off, .noSpace, .failed: small("Laden") { model.load() }
        case .loading: small("Abbrechen") { model.delete() }
        case .ready: small("Löschen") { askToDelete = true }.disabled(busy || mode.active)
        case .checking: ProgressView()
        }
    }

    private func small(_ title: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Text(verbatim: title) }.buttonStyle(InkWords())
    }
}
#endif
