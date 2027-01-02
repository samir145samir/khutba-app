#if DEBUG
import AVFoundation
import KhutbaCore
import UIKit

/// Measures the recognisers on a real iPhone, without server and microphone:
///
///   -speechBench tr     loads the language as the app does, then writes
///                       Documents/bench-tr.wav (16 kHz, mono) piece by piece
///   -speechBenchBeside ar   with this one next to it, which hears every piece again
///   -speechBenchVerses 6    instead: the sound six times without a break, and the
///                           verses in it are looked for as in a khutbah (SecondEar)
///   -speechBenchClean YES   every piece is cleaned first (SoundCleaning)
///
/// The result is printed and lies in Documents/bench-tr.txt.
@MainActor
enum SpeechBench {
    static func run() async {
        guard let language = UserDefaults.standard.string(forKey: "speechBench"),
              let package = SpeechPackage.of(language), let model = SpeechModel.of(language) else { return }
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        var lines: [String] = []
        func note(_ line: String) {
            lines.append(line)
            print("BENCH", line)
            try? lines.joined(separator: "\n").write(to: documents.appendingPathComponent("bench-\(language).txt"), atomically: true, encoding: .utf8)
        }
        UIApplication.shared.isIdleTimerDisabled = true
        defer { UIApplication.shared.isIdleTimerDisabled = false }
        note("iOS \(UIDevice.current.systemVersion), memory \(footprint()) MB, heat \(heat)")

        // The real way: download, checksum, speed test.
        let second = UserDefaults.standard.string(forKey: "speechBenchBeside").flatMap { SpeechPackage.of($0) }
        for model in [model, second.flatMap { SpeechModel.of($0.language) }].compactMap({ $0 }) {
            let begun = Date()
            SpeechDownload.shared.turn(true)
            var last = ""
            while Date().timeIntervalSince(begun) < 900 {
                let state = "\(model.state)"
                if state != last { last = state; note("\(Int(Date().timeIntervalSince(begun))) s: \(state)") }
                if [.ready, .failed, .tooOld].contains(model.state) || model.lacksSpace { break }
                try? await Task.sleep(for: .milliseconds(300))
            }
            guard model.state == .ready else { note("END not ready"); return }
        }

        guard let samples = read(documents.appendingPathComponent("bench-\(language).wav")) else { note("END no sound"); return }
        LocalSpeech.shared.begin()
        defer { LocalSpeech.shared.end() }
        let loading = Date()
        LocalSpeech.shared.prepare(package)
        _ = await LocalSpeech.shared.transcribe([Float](repeating: 0, count: 16_000), package)
        note(String(format: "loaded in %.2f s, memory %d MB", Date().timeIntervalSince(loading), footprint()))
        if let second, UserDefaults.standard.integer(forKey: "speechBenchVerses") == 0 {
            let adding = Date()
            guard await LocalSpeech.shared.add(second) else { note("END second one does not load"); return }
            note(String(format: "second one loaded in %.2f s, memory %d MB", Date().timeIntervalSince(adding), footprint()))
        }
        let size = 14 * 16_000
        let times = UserDefaults.standard.integer(forKey: "speechBenchVerses")
        if times > 0 {
            let begun = Date()
            var most = 0
            let ear = SecondEar { step, what in
                note("   \(step) " + what.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " "))
            }
            await ear.start()
            defer { ear.finish() }
            for time in 1...times {
                ear.missed()   // the same verses count anew
                var found: [String] = []
                for start in stride(from: 0, to: samples.count, by: size) {
                    let piece = Array(samples[start..<min(start + size, samples.count)])
                    guard piece.count > 16_000 else { break }
                    guard let heard = await LocalSpeech.shared.transcribe(piece, package) else { note("ERROR at \(start / 16_000) s"); continue }
                    let parts = await ear.parts(of: piece, heard, behind: false)
                    found += parts.flatMap(\.verses)
                    most = max(most, footprint())
                    if time == 1 { note(String(format: "%d s, written in %.2f s: ", start / 16_000, heard.took) + parts.map { $0.text + ($0.verses.isEmpty ? "" : " [\($0.verses.joined(separator: " "))]") }.joined(separator: " | ")) }
                }
                note("ROUND \(time): \(found.joined(separator: " ")), \(Int(Date().timeIntervalSince(begun))) s, memory \(footprint()) MB, heat \(heat), off: \(ear.why ?? "no")")
            }
            note("END \(times) rounds, most memory \(most) MB, heat \(heat)")
            return
        }
        let cleans = UserDefaults.standard.bool(forKey: "speechBenchClean")
        if cleans {
            let there = await SoundCleaning.shared.load()
            guard there else { note("END cleaning does not load"); return }
            SoundCleaning.shared.begin()
        }
        var sound = 0.0, work = 0.0, workBeside = 0.0, cleaning = 0.0, top = 0
        for start in stride(from: 0, to: samples.count, by: size) {
            var piece = Array(samples[start..<min(start + size, samples.count)])
            guard piece.count > 16_000 else { break }
            if cleans {
                let begun = Date()
                let cleaned = await SoundCleaning.shared.cleaned(piece)
                let took = Date().timeIntervalSince(begun)
                if let cleaned { piece = cleaned } else { note("   NOT cleaned") }
                cleaning += took; top = max(top, footprint())
                note(String(format: "   cleaned in %.2f s (%@), memory %d MB, heat %@", took, SoundCleaning.shared.why ?? "ok", footprint(), heat))
            }
            guard let heard = await LocalSpeech.shared.transcribe(piece, package) else { note("ERROR at \(start / 16_000) s"); continue }
            let seconds = Double(piece.count) / 16_000
            sound += seconds; work += heard.took; top = max(top, footprint())
            note(String(format: "%.1f s in %.2f s, sure %.3f, tokens %d, memory %d MB, heat %@: ", seconds, heard.took, heard.sure, heard.tokens, footprint(), heat) + heard.text)
            guard let second else { continue }
            guard let again = await LocalSpeech.shared.transcribe(piece, second, beside: true) else { note("ERROR second one at \(start / 16_000) s"); continue }
            workBeside += again.took; top = max(top, footprint())
            note(String(format: "   again in %.2f s, memory %d MB, heat %@: ", again.took, footprint(), heat) + again.text)
        }
        if cleans { note(String(format: "cleaning took %.1f s", cleaning)) }
        if second != nil { note(String(format: "second one worked %.1f s", workBeside)) }
        note(String(format: "END %.0f s of sound in %.1f s, most memory %d MB, heat %@", sound, work, top, heat))
    }

    private static var heat: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return "none"
        case .fair: return "fair"
        case .serious: return "serious"
        default: return "critical"
        }
    }

    private static func read(_ url: URL) -> [Float]? {
        guard let file = try? AVAudioFile(forReading: url), file.processingFormat.sampleRate == 16_000,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buffer)) != nil, let data = buffer.floatChannelData else { return nil }
        return Array(UnsafeBufferPointer(start: data[0], count: Int(buffer.frameLength)))
    }

    private static func footprint() -> Int { SecondEar.used }
}
#endif
