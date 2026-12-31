import Foundation
import KhutbaCore
import os

/// The Arabic recogniser next to the Turkish one: it hears again the pieces in
/// which hardly any Turkish was understood, where the imam may recite. For now
/// it only measures, for the log of a test run: nothing it hears is shown or
/// sent. Whatever goes wrong here ends only this, never the Turkish text.
@MainActor
final class SecondEar {
    /// Megabytes iOS must still allow the app before the Arabic one is loaded,
    /// and while it is there.
    private static let toLoad = 900, toStay = 250
    /// Longer than the sound itself takes: too slow, the Turkish text would wait.
    private static let tooSlow = 0.8

    private let note: (String, [String: Any]) -> Void
    private var stopped = false
    private var ready = false
    private var slow = 0
    private var clock: Task<Void, Never>?

    /// nil unless this is a test run in Turkish and the Arabic files are there.
    init?(for speech: SpeechPackage, run: TestRun?) {
        guard let run, speech == .turkish else { return nil }
        guard SpeechModel.of("ar")?.state == .ready else { run.note("arabic", ["off": "notLoaded"]); return nil }
        note = { run.note($0, $1) }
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

    func hear(_ chunk: TimedChunk, turkish: String, behind: Bool) async {
        guard ready, !stopped, Recitation.maybe(turkish: turkish, seconds: chunk.seconds) else { return }
        guard !behind else { note("arabic", ["skipped": "behind", "sec": chunk.seconds]); return }
        guard Self.free >= Self.toStay else { stop("littleMemory"); return }
        guard let heard = await LocalSpeech.shared.transcribe(chunk.samples, .arabic, beside: true) else { stop("failed"); return }
        guard !stopped else { LocalSpeech.shared.unload(.arabic); return }
        note("arabic", state(["sec": chunk.seconds, "tookMs": Int(heard.took * 1000), "text": heard.text,
                              "sure": heard.sure.isFinite ? Double(heard.sure) : -9]))
        slow = heard.took > max(3, chunk.seconds * Self.tooSlow) ? slow + 1 : 0
        if slow > 1 { stop("slow") }
    }

    /// For the rest of this recording. The Turkish one stays.
    func stop(_ why: String) {
        guard !stopped else { return }
        stopped = true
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
