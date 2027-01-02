#if !STORE
import CryptoKit
import CSpeech
import Foundation
import KhutbaCore
import SwiftUI

/// Takes echo and murmur out of each piece before the phone writes it
/// (clean.c: CleanMel S, 10 MB). Only on our own phones so far. Measured with
/// ten Turkish sermons in simulated rooms: wrong words in a hall 19 → 11 of
/// 100, clear sound unchanged. Whatever goes wrong, the piece stays as it was.
///
/// Only for the recogniser: what is kept, sent or measured stays as it was.
final class SoundCleaning: @unchecked Sendable {
    static let shared = SoundCleaning()

    /// OWNTEST is set for our own phones; tests ask with -cleanSound YES.
    static var offered: Bool {
        #if OWNTEST
        return true
        #else
        return UserDefaults.standard.object(forKey: key) != nil
        #endif
    }
    static let key = "cleanSound"
    /// On from the start, until switched off.
    static var on: Bool { offered && (UserDefaults.standard.object(forKey: key) as? Bool ?? true) }

    /// How much of the unchanged sound stays in it: the best of four tried.
    private static let keep: Float = 0.3
    /// Longer pieces do not come from SpeechChunker, and would take too much memory.
    private static let longest = 24 * 16_000

    private static let name = "offline_CleanMel_S_mask.ckpt", bytes = 10_101_704
    private static let sha256 = "2209e32bc37cba6c901ec3f04a31b0d12f60074b34816edca4bdb5d58ce33a72"
    private static let address = "https://huggingface.co/WestlakeAudioLab/CleanMel/resolve/131972f1ed1ba705a24c402fd054862b6a17e348/ckpts/CleanMel/"

    private let queue = DispatchQueue(label: "khutba.clean", qos: .userInitiated)
    // Used on the queue only.
    private var engine: OpaquePointer?
    private var slow = 0
    private let lock = NSLock()
    private var reason: String?
    /// Why this khutbah is not cleaned (any more). nil: it is.
    var why: String? { lock.withLock { reason } }

    /// A khutbah begins. Loads the file if it is missing; until then nothing is cleaned.
    func begin() {
        stop(Self.on ? nil : "off")
        queue.async { self.slow = 0 }
        guard Self.on, !Self.isThere else { return }
        Task { await load() }
    }

    /// Not again in this khutbah (nil: yes again).
    func stop(_ why: String?) {
        lock.withLock { reason = why }
        if why != nil { free() }
    }

    func free() { queue.async { ks_clean_free(self.engine); self.engine = nil } }

    /// TinyASR is surer of cleaned sound than it should be: the warning about
    /// unclear sound takes this off. With it all 12 of 36 measured Turkish
    /// khutbahs with more than 20 % wrong words are warned of (10 without).
    static let tooSure: Float = 0.03

    /// The piece without echo. nil: it stays as it is.
    func cleaned(_ samples: [Float]) async -> [Float]? {
        let info = ProcessInfo.processInfo
        guard why == nil, Self.isThere, samples.count <= Self.longest, samples.count >= 16_000,
              !info.isLowPowerModeEnabled, [.nominal, .fair].contains(info.thermalState) else { return nil }
        return await withCheckedContinuation { cont in
            queue.async { cont.resume(returning: self.run(samples)) }
        }
    }

    private func run(_ samples: [Float]) -> [Float]? {
        if engine == nil { engine = ks_clean_load(Self.file.path) }
        guard let engine else { lock.withLock { reason = "model" }; return nil }
        var sound = SoundLevel.raised(samples)
        let start = ProcessInfo.processInfo.systemUptime
        let worked = ks_clean(engine, &sound, Int32(sound.count), Self.keep) == 0
        // A phone this slow would fall behind and get warm. Twice in a row,
        // because one piece can have bad luck.
        let took = ProcessInfo.processInfo.systemUptime - start
        slow = took > Double(samples.count) / 16_000 * 0.6 ? slow + 1 : 0
        if slow > 1 {
            lock.withLock { reason = "slow" }
            ks_clean_free(engine)
            self.engine = nil
        }
        return worked ? sound : nil
    }

    // MARK: The file

    private static var file: URL {
        #if DEBUG
        if let path = UserDefaults.standard.string(forKey: "cleanModel"), !path.isEmpty { return URL(fileURLWithPath: path) }
        #endif
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("speech-clean", isDirectory: true).appendingPathComponent(name)
    }

    static var isThere: Bool {
        (try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int) == bytes
    }

    /// False: no internet, or not the right file. Tried again at the next khutbah.
    @discardableResult
    func load() async -> Bool {
        if Self.isThere { return true }
        guard let url = URL(string: Self.address + Self.name),
              let (data, answer) = try? await URLSession.shared.data(from: url),
              (answer as? HTTPURLResponse)?.statusCode == 200, data.count == Self.bytes,
              SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == Self.sha256 else { return false }
        var folder = Self.file.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var v = URLResourceValues()
        v.isExcludedFromBackup = true
        try? folder.setResourceValues(v)
        return (try? data.write(to: Self.file, options: .atomic)) != nil
    }
}

/// Only in builds for our own phones, so only in German.
struct SoundCleaningSection: View {
    /// The group has its name already when the local translation stands above.
    let title: Bool
    @AppStorage(SoundCleaning.key) private var on = true
    @State private var there = SoundCleaning.isThere
    @State private var failed = false

    private var state: String {
        if !on { return "Aus: Das iPhone schreibt den Ton so, wie er ankommt." }
        if there { return "Bereit. Gilt ab der nächsten Khutba." }
        return failed ? "Die Datei (10 MB) ließ sich nicht laden. Öffne diese Seite noch einmal." : "Lädt einmal 10 MB …"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if title { InkGroupTitle(LocalizedStringKey("Nur in deiner Version")) }
            InkSwitchLine(verbatim: "Hall und Gemurmel entfernen", isOn: $on)
            InkHint(verbatim: state)
        }
        .task(id: on) {
            guard on, !there else { return }
            failed = false
            there = await SoundCleaning.shared.load()
            failed = !there
        }
    }
}
#endif
