import SwiftUI
import UIKit

/// A finished picture and where it goes.
final class RugImage {
    let image: UIImage
    /// Size in points; top: from the base of the rug to the top edge.
    let width: CGFloat
    let height: CGFloat
    let top: CGFloat

    init(image: UIImage, width: CGFloat, height: CGFloat, top: CGFloat) {
        self.image = image
        self.width = width
        self.height = height
        self.top = top
    }
}

/// The rug that falls: without its fringe, which swings by itself.
struct RugParts {
    let body: RugImage
    let shadow: RugImage
    let tufts: [RugTuft]
}

/// Draws rugs in the background and keeps them: in memory, and in the folder
/// for caches, which iOS may empty. Every rug can be drawn again at any time.
@MainActor
final class RugPictures {
    static let shared = RugPictures()

    /// Goes up when the drawing changes, so that old pictures are not used any more.
    private static let edition = "rugs-1"
    private static let most = 240

    private let memory = NSCache<NSString, RugImage>()
    private let queue = OperationQueue()
    private var other: Task<Void, Never>?
    private let folder: URL?

    private init() {
        memory.totalCostLimit = 72 * 1024 * 1024
        queue.maxConcurrentOperationCount = 2
        queue.qualityOfService = .userInitiated
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
        let dir = caches?.appendingPathComponent(Self.edition, isDirectory: true)
        folder = dir
        if let dir, let caches {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let edition = Self.edition
            let most = Self.most
            DispatchQueue.global(qos: .utility).async { Self.tidy(caches, dir, edition, most) }
        }
    }

    static func key(_ piece: RugPiece, scale: CGFloat, night: Bool) -> String {
        key(piece.key, scale: scale, night: night)
    }

    private static func key(_ name: String, scale: CGFloat, night: Bool) -> String {
        "\(name)-\(Int(scale * 100))-\(night ? "n" : "d")"
    }

    static func spreadKey(_ name: String, scale: CGFloat, night: Bool) -> String {
        "open-\(RugMath.number(name))-\(name.utf16.count)-\(Int(scale * 100))-\(night ? "n" : "d")"
    }

    /// The picture, when it is there already.
    func ready(_ key: String) -> RugImage? { memory.object(forKey: key as NSString) }

    private static let topKey = "rugsOnTop"

    /// The rugs at the top of the stack, for the next start of the app.
    /// The other look, day or night, is drawn into the folder, for when it changes.
    func remember(_ pieces: [RugPiece], scale: CGFloat, night: Bool) {
        UserDefaults.standard.set(pieces.map { ["key": $0.key, "top": String(RugOutline($0).box.top)] }, forKey: Self.topKey)
        other?.cancel()
        other = Task {
            try? await Task.sleep(for: .seconds(4))
            let q = Double(scale)
            for piece in pieces {
                guard !Task.isCancelled, let file = folder?.appendingPathComponent(Self.key(piece, scale: scale, night: !night) + ".png") else { return }
                if FileManager.default.fileExists(atPath: file.path) { continue }
                let _: Bool? = await work {
                    try? Self.image(RugPainter.draw(piece, scale: q, night: !night).merged())?.pngData()?.write(to: file, options: .atomic)
                    return true
                }
            }
        }
    }

    /// Takes them out of the folder before anybody opens the archive.
    /// `width`: of the page, for the rugs of the newest khutbahs when they are opened.
    func warm(scale: CGFloat, night: Bool, width: CGFloat, newest ids: [String]) async {
        let known = UserDefaults.standard.array(forKey: Self.topKey) as? [[String: String]] ?? []
        for rug in known {
            guard let name = rug["key"], let top = rug["top"].flatMap({ Double($0) }), !Task.isCancelled else { return }
            let key = Self.key(name, scale: scale, night: night)
            guard ready(key) == nil, let file = folder?.appendingPathComponent(key + ".png"),
                  let image = await work({ Self.read(file) }) else { continue }
            keep(image, key, scale, top)
        }
        RugBook.shared.learn(ids)
        for id in ids.prefix(3) {
            if Task.isCancelled { return }
            _ = await spread(RugBook.shared.name(id), scale: Self.spreadScale(scale, width), night: night)
        }
    }

    @discardableResult
    private func keep(_ image: UIImage, _ key: String, _ scale: CGFloat, _ top: Double) -> RugImage? {
        guard let pixels = image.cgImage else { return nil }
        let made = RugImage(image: image, width: CGFloat(pixels.width) / scale, height: CGFloat(pixels.height) / scale, top: CGFloat(top))
        memory.setObject(made, forKey: key as NSString, cost: pixels.width * pixels.height * 4)
        return made
    }

    /// One rug of the stack, with its shadow and its fringe.
    func picture(of piece: RugPiece, scale: CGFloat, night: Bool) async -> RugImage? {
        let box = RugOutline(piece).box
        let q = Double(scale)
        return await picture(Self.key(piece, scale: scale, night: night), scale: scale, top: box.top) {
            RugPainter.draw(piece, scale: q, night: night).merged()
        }
    }

    static func spreadScale(_ display: CGFloat, _ width: CGFloat) -> CGFloat {
        max(1, (display * width / CGFloat(RugSpread.width) * 100).rounded() / 100)
    }

    /// The rug of an open khutbah. scale: pixels for each of the 402 points of the draft.
    func spread(_ name: String, scale: CGFloat, night: Bool) async -> RugImage? {
        let q = Double(scale)
        return await picture(Self.spreadKey(name, scale: scale, night: night), scale: scale, top: 0) {
            RugSpread.draw(name, scale: q, night: night)
        }
    }

    /// The parts of the rug that falls. Used once, so they are not kept.
    func parts(of piece: RugPiece, scale: CGFloat, night: Bool) async -> RugParts? {
        let q = Double(scale)
        return await work { () -> RugParts? in
            let p = RugPainter.draw(piece, scale: q, night: night, fringe: false)
            guard let body = Self.image(p.body), let shadow = Self.image(p.shadow) else { return nil }
            func made(_ image: UIImage) -> RugImage {
                RugImage(image: image, width: CGFloat(p.width), height: CGFloat(p.height), top: CGFloat(p.top))
            }
            return RugParts(body: made(body), shadow: made(shadow), tufts: p.tufts)
        }
    }

    private func picture(_ key: String, scale: CGFloat, top: Double, draw: @escaping () -> RugCanvas) async -> RugImage? {
        if let hit = ready(key) { return hit }
        let file = folder?.appendingPathComponent(key + ".png")
        let image = await work { () -> UIImage? in
            var image = file.flatMap { Self.read($0) }
            if image == nil {
                image = Self.image(draw())
                if let file, let data = image?.pngData() { try? data.write(to: file, options: .atomic) }
            }
            return image
        }
        return image.flatMap { keep($0, key, scale, top) }
    }

    /// Runs in the background. A task that is cancelled before its turn does nothing.
    private func work<T>(_ job: @escaping () -> T?) async -> T? {
        let flag = Flag()
        let queue = self.queue
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (done: CheckedContinuation<T?, Never>) in
                queue.addOperation {
                    if flag.isSet {
                        done.resume(returning: nil)
                    } else {
                        done.resume(returning: autoreleasepool { job() })
                    }
                }
            }
        } onCancel: {
            flag.set()
        }
    }

    private final class Flag: @unchecked Sendable {
        private let lock = NSLock()
        private var value = false
        var isSet: Bool {
            lock.lock()
            defer { lock.unlock() }
            return value
        }
        func set() {
            lock.lock()
            value = true
            lock.unlock()
        }
    }

    nonisolated private static func image(_ canvas: RugCanvas) -> UIImage? {
        let data = Data(canvas.pixels) as CFData
        guard let provider = CGDataProvider(data: data),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let image = CGImage(width: canvas.width, height: canvas.height, bitsPerComponent: 8, bitsPerPixel: 32,
                                  bytesPerRow: canvas.width * 4, space: space,
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        return UIImage(cgImage: image)
    }

    nonisolated private static func read(_ file: URL) -> UIImage? {
        guard let data = try? Data(contentsOf: file), let image = UIImage(data: data) else { return nil }
        // Used just now: tidy keeps it.
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
        // Otherwise it would be unpacked while scrolling.
        return image.preparingForDisplay() ?? image
    }

    /// Removes older editions and the pictures that were not seen for longest.
    nonisolated private static func tidy(_ caches: URL, _ dir: URL, _ edition: String, _ most: Int) {
        let files = FileManager.default
        let all = (try? files.contentsOfDirectory(at: caches, includingPropertiesForKeys: nil)) ?? []
        for old in all where old.lastPathComponent.hasPrefix("rugs-") && old.lastPathComponent != edition {
            try? files.removeItem(at: old)
        }
        let pictures = (try? files.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        guard pictures.count > most else { return }
        let dated: [(URL, Date)] = pictures.map { url in
            let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            return (url, date ?? .distantPast)
        }
        for (url, _) in dated.sorted(by: { $0.1 < $1.1 }).prefix(pictures.count - most) {
            try? files.removeItem(at: url)
        }
    }
}

/// Remembers which rug each khutbah got, and which ones have fallen onto the
/// stack already. Holds ids and numbers only.
@MainActor
final class RugBook {
    static let shared = RugBook()

    private let store = UserDefaults.standard
    private let variantsKey = "rugVariants"
    private let landedKey = "rugsLanded"
    private var variants: [String: Int]
    private var landed: Set<String>?

    private init() {
        variants = (store.dictionary(forKey: variantsKey) as? [String: Int]) ?? [:]
        landed = store.stringArray(forKey: landedKey).map { Set($0) }
    }

    /// Gives a rug to every khutbah that has none yet. ids: all of them, newest first.
    func learn(_ ids: [String]) {
        guard ids.contains(where: { variants[$0] == nil }) else { return }
        variants = RugChoice.choose(ids, known: variants)
        store.set(variants, forKey: variantsKey)
    }

    /// The name the rug of a khutbah is drawn from.
    func name(_ id: String) -> String { RugChoice.name(id, variants[id] ?? 0) }

    /// Whether the newest one still has to fall.
    func awaits(_ ids: [String]) -> Bool {
        guard let newest = ids.first else { return false }
        if let landed { return !landed.contains(newest) }
        return ids.count == 1
    }

    /// The newest khutbah, when its rug has not been seen falling yet. Says so
    /// once. Those that were there before this design do not fall.
    func arrival(_ ids: [String]) -> String? {
        let known = landed
        let all = (known ?? []).union(ids)
        if known == nil || all.count != known?.count {
            landed = all
            store.set(Array(all), forKey: landedKey)
        }
        guard let newest = ids.first else { return nil }
        if let known { return known.contains(newest) ? nil : newest }
        return ids.count == 1 ? newest : nil
    }
}
