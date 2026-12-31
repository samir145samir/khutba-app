import Foundation
import KhutbaCore
import os

/// The Arabic recogniser next to the Turkish one: it hears again the places
/// without a Turkish word, where the imam may recite. Only verses found in the
/// Quran are passed on, as numbers. Whatever goes wrong here (heat, memory,
/// too slow) ends only this, never the Turkish text.
@MainActor
final class SecondEar {
    /// Megabytes iOS must still allow the app before the Arabic one is loaded,
    /// and while it is there.
    private static let toLoad = 900, toStay = 250
    /// Longer than the sound itself takes: too slow, the Turkish text would wait.
    private static let tooSlow = 0.8

    private let note: (String, [String: Any]) -> Void
    private var stopped = false
    /// Why it stopped, one word.
    private(set) var why: String?
    private var ready = false
    private var slow = 0
    private var clock: Task<Void, Never>?

    private var verses = Recitation.Follower(quran: .shared)

    /// nil unless the khutbah is Turkish and Arabic is loaded too.
    init?(for speech: SpeechPackage, run: TestRun?) {
        guard speech == .turkish else { return nil }
        guard SpeechModel.of("ar")?.canHear == true else { run?.note("arabic", ["off": "notLoaded"]); return nil }
        note = { run?.note($0, $1) }
    }

    #if DEBUG
    /// For SpeechBench: the same without a recording.
    init(note: @escaping (String, [String: Any]) -> Void) { self.note = note }
    #endif

    /// The simulator writes about as fast as people speak, far slower than any
    /// iPhone of the last years. Its test asks to go on all the same.
    private static var mayBeSlow: Bool {
        #if DEBUG && targetEnvironment(simulator)
        return UserDefaults.standard.bool(forKey: "secondEarSlow")
        #else
        return false
        #endif
    }

    func start() async {
        guard !stopped, !ready else { return }
        let free = Self.free
        guard free > Self.toLoad else { stop("noMemory"); return }
        let begun = ProcessInfo.processInfo.systemUptime
        let works = await LocalSpeech.shared.add(.arabic)
        // Stopped while it was loading: it must not stay.
        guard !stopped else { LocalSpeech.shared.unload(.arabic); return }
        guard works else { stop("failed"); return }
        ready = true
        note("arabic", state(["loadMs": Int((ProcessInfo.processInfo.systemUptime - begun) * 1000), "freeBefore": free]))
        clock = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 20_000_000_000)
                guard let self, !self.stopped, !Task.isCancelled else { return }
                self.note("phone", self.state())
                if Self.free < Self.toStay { self.stop("littleMemory") }
            }
        }
    }

    /// The Turkish text of a piece with the verses that were recited in it.
    func parts(of samples: [Float], _ turkish: LocalSpeech.Heard, behind: Bool) async -> [Recitation.Part] {
        let seconds = Double(samples.count) / 16_000
        let gaps = Recitation.gaps(turkish.words, seconds: seconds)
        if gaps.first?.first != true { verses.stop() }
        var found: [(gap: Recitation.Gap, verses: [QuranVerse])] = []
        for gap in gaps {
            guard ready, !stopped else { break }
            guard !behind else { note("arabic", ["skipped": "behind", "sec": gap.to - gap.from]); verses.stop(); break }
            guard Self.free >= Self.toStay else { stop("littleMemory"); break }
            let sound = Array(samples[Int(gap.from * 16_000)..<min(Int(gap.to * 16_000), samples.count)])
            guard let heard = await LocalSpeech.shared.transcribe(sound, .arabic, beside: true) else { stop("failed"); break }
            // Stopped meanwhile: it was loaded anew for this.
            guard !stopped else { LocalSpeech.shared.unload(.arabic); break }
            let new = verses.add(heard.text, gap)
            found.append((gap, new))
            note("arabic", state(["sec": gap.to - gap.from, "tookMs": Int(heard.took * 1000), "text": heard.text,
                                  "sure": heard.sure.isFinite ? Double(heard.sure) : -9, "verses": new.map { "\($0.surah):\($0.ayah)" }.joined(separator: " ")]))
            slow = heard.took > max(3, (gap.to - gap.from) * Self.tooSlow) ? slow + 1 : 0
            if slow > 1, !Self.mayBeSlow { stop("slow") }
        }
        return Recitation.parts(text: turkish.text, words: turkish.words, seconds: seconds, found: found)
    }

    /// A piece was not understood or given up: a recitation is not followed past it.
    func missed() { verses.stop() }

    /// For the rest of this recording. The Turkish one stays.
    func stop(_ why: String) {
        guard !stopped else { return }
        stopped = true
        self.why = why
        clock?.cancel()
        note("arabic", state(["off": why]))
        LocalSpeech.shared.unload(.arabic)
    }

    /// The recording is over.
    func finish() { clock?.cancel() }

    private func state(_ more: [String: Any] = [:]) -> [String: Any] {
        more.merging(["usedMB": Self.used, "freeMB": Self.free, "heat": ProcessInfo.processInfo.thermalState.rawValue]) { a, _ in a }
    }

    /// Megabytes the app may still take before iOS closes it.
    private static var free: Int {
        #if targetEnvironment(simulator)
        return 4000
        #else
        return os_proc_available_memory() / 1_000_000
        #endif
    }

    /// Megabytes, counted as iOS does when it closes apps.
    static var used: Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? Int(info.phys_footprint / 1_000_000) : -1
    }
}
