import CoreGraphics
import Foundation
import ImageIO
import Metal

/// The shaders, compiled on the phone.
enum InkTreeShader {
    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct Page {
        float4 place;   // x and y: size, z and w: move
        float4 paper;
    };

    // Stamps and plain areas.
    struct Corner {
        packed_float2 at;
        packed_float2 uv;
        uint color;
    };
    struct Ink {
        float4 position [[position]];
        float2 uv;
        float4 color;
    };

    vertex Ink stampCorner(uint i [[vertex_id]],
                           const device Corner *corners [[buffer(0)]],
                           constant Page &page [[buffer(1)]]) {
        Corner c = corners[i];
        Ink out;
        out.position = float4(float2(c.at) * page.place.xy + page.place.zw, 0.0, 1.0);
        out.uv = float2(c.uv);
        out.color = unpack_unorm4x8_to_float(c.color);
        return out;
    }

    fragment float4 stampInk(Ink in [[stage_in]],
                             constant Page &page [[buffer(1)]],
                             texture2d<float> sheet [[texture(0)]],
                             sampler soft [[sampler(0)]]) {
        // red: ink, green: opacity. What is opaque without ink is paper.
        float2 t = sheet.sample(soft, in.uv, bias(-0.5)).rg;
        float3 color = page.paper.rgb * (t.g - t.r) + in.color.rgb * t.r;
        return float4(color, t.g) * in.color.a;
    }

    // The rug.
    struct Wool {
        float4 position [[position]];
        float2 uv;
        float shade;
    };

    vertex Wool rugPoint(uint i [[vertex_id]],
                         const device float4 *points [[buffer(0)]],
                         constant Page &page [[buffer(1)]],
                         const device float2 *pattern [[buffer(2)]],
                         constant float &depth [[buffer(3)]]) {
        float4 p = points[i];
        Wool out;
        out.position = float4(p.xy * page.place.xy + page.place.zw, depth - p.z / 1600.0, 1.0);
        out.uv = pattern[i];
        out.shade = p.w;
        return out;
    }

    static float wash(float from, float width, float shade) {
        float f = clamp((shade - from) / width, 0.0, 1.0);
        return f * f * (3.0 - 2.0 * f);
    }

    // Three washes with a soft edge, paper between them. The weave breaks their edges.
    fragment float4 rugWool(Wool in [[stage_in]],
                            constant float4 *wool [[buffer(0)]],
                            texture2d<float> rug [[texture(0)]],
                            sampler soft [[sampler(0)]]) {
        float3 t = rug.sample(soft, in.uv, bias(-0.5)).rgb;
        float s = in.shade + t.b - 0.5;
        float dark = 0.27 * wash(-0.1, 0.3, s) + 0.36 * wash(0.4, 0.2, s) + 0.37 * wash(0.88, 0.24, s);
        float3 color = mix(wool[0].rgb, wool[1].rgb, dark);
        color = mix(color, mix(wool[2].rgb, wool[3].rgb, dark), t.r);
        color = mix(color, mix(wool[4].rgb, wool[5].rgb, dark), t.g);
        return float4(color, 1.0);
    }
    """
}

/// What is the same for every picture: made once, off the main thread.
final class InkTreeEngine {
    static let shared: InkTreeEngine? = InkTreeEngine()
    static let samples = 4
    static let pixels: MTLPixelFormat = .bgra8Unorm
    static let depthPixels: MTLPixelFormat = .depth32Float

    let device: MTLDevice
    let queue: MTLCommandQueue
    let stamps: MTLRenderPipelineState
    let rug: MTLRenderPipelineState
    let flat: MTLDepthStencilState
    let deep: MTLDepthStencilState
    let sampler: MTLSamplerState

    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(),
              device.supportsTextureSampleCount(Self.samples),
              let queue = device.makeCommandQueue(),
              let library = try? device.makeLibrary(source: InkTreeShader.source, options: nil),
              let stamps = Self.pipeline(device, library, "stampCorner", "stampInk"),
              let rug = Self.pipeline(device, library, "rugPoint", "rugWool") else { return nil }
        let look = MTLSamplerDescriptor()
        look.minFilter = .linear
        look.magFilter = .linear
        look.mipFilter = .linear
        look.maxAnisotropy = 4
        look.sAddressMode = .clampToEdge
        look.tAddressMode = .clampToEdge
        let over = MTLDepthStencilDescriptor()
        over.depthCompareFunction = .always
        over.isDepthWriteEnabled = false
        let nearer = MTLDepthStencilDescriptor()
        nearer.depthCompareFunction = .less
        nearer.isDepthWriteEnabled = true
        guard let sampler = device.makeSamplerState(descriptor: look),
              let flat = device.makeDepthStencilState(descriptor: over),
              let deep = device.makeDepthStencilState(descriptor: nearer) else { return nil }
        self.device = device
        self.queue = queue
        self.stamps = stamps
        self.rug = rug
        self.sampler = sampler
        self.flat = flat
        self.deep = deep
    }

    private static func pipeline(_ device: MTLDevice, _ library: MTLLibrary, _ corner: String, _ color: String) -> MTLRenderPipelineState? {
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = library.makeFunction(name: corner)
        d.fragmentFunction = library.makeFunction(name: color)
        d.rasterSampleCount = samples
        d.depthAttachmentPixelFormat = depthPixels
        guard let target = d.colorAttachments[0] else { return nil }
        target.pixelFormat = pixels
        // The colours are already multiplied with their opacity.
        target.isBlendingEnabled = true
        target.sourceRGBBlendFactor = .one
        target.sourceAlphaBlendFactor = .one
        target.destinationRGBBlendFactor = .oneMinusSourceAlpha
        target.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        return try? device.makeRenderPipelineState(descriptor: d)
    }
}

/// A sheet on the graphics card. Its smaller sizes are made with the first picture,
/// because nothing may be drawn while the app is in the background.
final class InkTreeSheet {
    let texture: MTLTexture
    var hasSmallSizes = false

    private init(_ texture: MTLTexture) { self.texture = texture }

    private static let kept = NSCache<NSString, InkTreeSheet>()

    /// `two`: only red and green are used.
    static func load(_ name: String, two: Bool, _ device: MTLDevice) -> InkTreeSheet? {
        if let sheet = kept.object(forKey: name as NSString) { return sheet }
        guard let url = InkTreeFiles.url(name, "png"),
              let file = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(file, 0, nil),
              let sheet = InkTreeSheet(image, two: two, device) else { return nil }
        kept.setObject(sheet, forKey: name as NSString)
        return sheet
    }

    private convenience init?(_ image: CGImage, two: Bool, _ device: MTLDevice) {
        let w: Int = image.width
        let h: Int = image.height
        // The numbers as they are in the file: drawn in the file's own colour space.
        var space: CGColorSpace = CGColorSpaceCreateDeviceRGB()
        if let own = image.colorSpace, own.model == .rgb { space = own }
        guard let page = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                   space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        page.interpolationQuality = .none
        page.setBlendMode(.copy)
        page.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let raw = page.data else { return nil }
        defer { withExtendedLifetime(page) {} }

        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: two ? .rg8Unorm : .rgba8Unorm, width: w, height: h, mipmapped: true)
        d.usage = .shaderRead
        guard let texture = device.makeTexture(descriptor: d) else { return nil }
        let all = MTLRegionMake2D(0, 0, w, h)
        if two {
            // Squeezed together in place: red and green move to the front.
            let bytes = raw.assumingMemoryBound(to: UInt8.self)
            for i in 0..<(w * h) {
                bytes[i * 2] = bytes[i * 4]
                bytes[i * 2 + 1] = bytes[i * 4 + 1]
            }
            texture.replace(region: all, mipmapLevel: 0, withBytes: raw, bytesPerRow: w * 2)
        } else {
            texture.replace(region: all, mipmapLevel: 0, withBytes: raw, bytesPerRow: w * 4)
        }
        self.init(texture)
    }
}

enum InkTreeFiles {
    static func url(_ name: String, _ type: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: type)
            ?? Bundle.main.url(forResource: name, withExtension: type, subdirectory: "Ink")
    }

    static let data: InkTreeData? = {
        guard let file = InkTreeFiles.url("tree", "json"), let bytes = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(InkTreeData.self, from: bytes)
    }()
}

/// Everything one view needs to draw: its own scene, the shared sheets.
final class InkTreeKit {
    let engine: InkTreeEngine
    let scene: InkTreeScene
    private let sheet: InkTreeSheet
    private let wool: InkTreeSheet?
    private var patterns: [MTLBuffer] = []
    private var triangles: [MTLBuffer] = []
    private let colors: [[SIMD4<Float>]]
    private let paper: SIMD4<Float>

    /// The card may still read one picture while the next is laid out.
    private static let inFlight = 3
    private let places = DispatchSemaphore(value: InkTreeKit.inFlight)
    private var buffers: [MTLBuffer?] = [nil, nil, nil]
    private var turn = 0
    private var smooth: MTLTexture?
    private var depth: MTLTexture?

    private struct Page {
        var place: SIMD4<Float>
        var paper: SIMD4<Float>
    }

    /// Slow: call it off the main thread. Nil: this phone cannot draw it.
    init?(_ motif: InkTreeScene.Motif, night: Bool) {
        guard let engine = InkTreeEngine.shared, let data = InkTreeFiles.data,
              let sheet = InkTreeSheet.load(night ? "tree-stamps-night" : "tree-stamps-day", two: true, engine.device) else { return nil }
        self.engine = engine
        self.sheet = sheet
        scene = InkTreeScene(data, motif: motif, night: night)
        paper = Self.color(night ? 0x0D0B0B : 0xF5F4F2)
        // Paper, red and ink, each in the light and in the shade; first the front, then the side behind.
        let front: [UInt32] = night ? [0x1B1414, 0x070505, 0xC83646, 0x4A0C18, 0xF0EAE0, 0x7C706A]
                                    : [0xFDFCF9, 0x8A888F, 0xB21E34, 0x54091A, 0x181314, 0x0A0608]
        let back: [UInt32] = night ? [0x140F0F, 0x050404, 0x78202C, 0x300911, 0x8C847C, 0x3E3734]
                                   : [0xC4C1C0, 0x706D72, 0x801A2A, 0x420A17, 0x221C1D, 0x0C080A]
        colors = [front.map { Self.color($0) }, back.map { Self.color($0) }]
        guard motif == .tree else {
            wool = nil
            return
        }
        guard let wool = InkTreeSheet.load(night ? "tree-rug-night" : "tree-rug-day", two: false, engine.device) else { return nil }
        self.wool = wool
        for rug in [scene.front, scene.behind] {
            guard let pattern = engine.device.makeBuffer(bytes: rug.pattern, length: rug.pattern.count * 4, options: []),
                  let list = engine.device.makeBuffer(bytes: rug.triangles, length: rug.triangles.count * 2, options: []) else { return nil }
            patterns.append(pattern)
            triangles.append(list)
        }
    }

    /// The tree is on the screen again after every khutbah. iOS may take it when memory is short.
    private static let trees = NSCache<NSNumber, InkTreeKit>()
    static func ready(night: Bool) -> InkTreeKit? { trees.object(forKey: night as NSNumber) }

    /// Slow the first time: call it off the main thread.
    static func tree(night: Bool) -> InkTreeKit? {
        if let kit = ready(night: night) { return kit }
        guard let kit = InkTreeKit(.tree, night: night) else { return nil }
        trees.setObject(kit, forKey: night as NSNumber)
        return kit
    }

    private static func color(_ hex: UInt32) -> SIMD4<Float> {
        SIMD4<Float>(Float((hex >> 16) & 0xFF) / 255, Float((hex >> 8) & 0xFF) / 255, Float(hex & 0xFF) / 255, 1)
    }

    /// Lays out and draws the moment t. `size` is the view in points.
    func draw(_ t: Double, layout: InkTreeLayout, size: CGSize, on drawable: MTLDrawable, _ target: MTLTexture,
              voice: (Double) -> Double) {
        guard prepare(target.width, target.height) else { return }
        scene.ground = layout.ground
        scene.lay(out: t, voice: voice)

        let places = self.places
        places.wait()
        guard let buffer = fill(), let commands = engine.queue.makeCommandBuffer() else {
            places.signal()
            return
        }
        commands.addCompletedHandler { _ in places.signal() }
        makeSmallSizes(commands)

        let pass = MTLRenderPassDescriptor()
        if let color = pass.colorAttachments[0] {
            color.texture = smooth
            color.resolveTexture = target
            color.loadAction = .clear
            color.storeAction = .multisampleResolve
            color.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        }
        if let far = pass.depthAttachment {
            far.texture = depth
            far.loadAction = .clear
            far.storeAction = .dontCare
            far.clearDepth = 1
        }
        if let encoder = commands.makeRenderCommandEncoder(descriptor: pass) {
            encode(encoder, buffer, layout, size)
            encoder.endEncoding()
        }
        commands.present(drawable)
        commands.commit()
    }

    /// The four fold smoothing and the depth stay inside the chip and need no memory.
    private func prepare(_ w: Int, _ h: Int) -> Bool {
        if let smooth, smooth.width == w, smooth.height == h, depth != nil { return true }
        func make(_ format: MTLPixelFormat) -> MTLTexture? {
            let d = MTLTextureDescriptor()
            d.textureType = .type2DMultisample
            d.pixelFormat = format
            d.width = w
            d.height = h
            d.sampleCount = InkTreeEngine.samples
            d.usage = .renderTarget
            #if targetEnvironment(simulator)
            d.storageMode = .private
            #else
            d.storageMode = .memoryless
            #endif
            return engine.device.makeTexture(descriptor: d)
        }
        guard w > 0, h > 0 else { return false }
        smooth = make(InkTreeEngine.pixels)
        depth = make(InkTreeEngine.depthPixels)
        return smooth != nil && depth != nil
    }

    private var stampsAt: Int { (scene.front.points + scene.behind.points) * 16 }

    /// Copies the picture to the card: the front of the rug, the part behind, the stamps.
    private func fill() -> MTLBuffer? {
        turn = (turn + 1) % Self.inFlight
        let bytes: Int = scene.stamps.count * MemoryLayout<InkTreeVertex>.stride
        let need: Int = stampsAt + bytes
        if (buffers[turn]?.length ?? 0) < need {
            buffers[turn] = engine.device.makeBuffer(length: need + need / 4, options: .storageModeShared)
        }
        guard let buffer = buffers[turn] else { return nil }
        let to: UnsafeMutableRawPointer = buffer.contents()
        memcpy(to, scene.front.moved, scene.front.points * 16)
        memcpy(to + scene.front.points * 16, scene.behind.moved, scene.behind.points * 16)
        scene.stamps.withUnsafeBytes { from in
            if let base = from.baseAddress { memcpy(to + stampsAt, base, bytes) }
        }
        return buffer
    }

    private func makeSmallSizes(_ commands: MTLCommandBuffer) {
        let waiting: [InkTreeSheet] = [sheet, wool].compactMap { $0 }.filter { !$0.hasSmallSizes }
        guard !waiting.isEmpty, let blit = commands.makeBlitCommandEncoder() else { return }
        for s in waiting {
            blit.generateMipmaps(for: s.texture)
        }
        commands.addCompletedHandler { done in
            guard done.status == .completed else { return }
            DispatchQueue.main.async { waiting.forEach { $0.hasSmallSizes = true } }
        }
        blit.endEncoding()
    }

    private func encode(_ e: MTLRenderCommandEncoder, _ buffer: MTLBuffer, _ layout: InkTreeLayout, _ size: CGSize) {
        let w = Double(size.width)
        let h = Double(size.height)
        let place = SIMD4<Float>(Float(2 * layout.scale / w), Float(-2 * layout.scale / h),
                                 Float(2 * layout.left / w - 1), Float(1 + 2 * layout.above * layout.scale / h))
        var page = Page(place: place, paper: paper)
        let pageSize: Int = MemoryLayout<Page>.stride
        e.setVertexBytes(&page, length: pageSize, index: 1)
        e.setFragmentSamplerState(engine.sampler, index: 0)
        e.setCullMode(.none)

        func stamps(_ from: Int, _ to: Int) {
            if to <= from { return }
            e.setRenderPipelineState(engine.stamps)
            e.setDepthStencilState(engine.flat)
            e.setVertexBuffer(buffer, offset: stampsAt, index: 0)
            e.setFragmentBytes(&page, length: pageSize, index: 1)
            e.setFragmentTexture(sheet.texture, index: 0)
            e.drawPrimitives(type: .triangle, vertexStart: from, vertexCount: to - from)
        }
        func rug(_ n: Int) {
            guard let wool, patterns.count == 2 else { return }
            let piece: InkTreeRug = n == 0 ? scene.front : scene.behind
            // The front always lies before the part behind.
            var far: Float = n == 0 ? 0.25 : 0.75
            e.setRenderPipelineState(engine.rug)
            e.setDepthStencilState(engine.deep)
            e.setVertexBuffer(buffer, offset: n == 0 ? 0 : scene.front.points * 16, index: 0)
            e.setVertexBuffer(patterns[n], offset: 0, index: 2)
            e.setVertexBytes(&far, length: 4, index: 3)
            e.setFragmentBytes(colors[n], length: colors[n].count * 16, index: 0)
            e.setFragmentTexture(wool.texture, index: 0)
            e.drawIndexedPrimitives(type: .triangle, indexCount: piece.triangles.count, indexType: .uint16,
                                    indexBuffer: triangles[n], indexBufferOffset: 0)
        }
        stamps(0, scene.behindRug)
        rug(1)
        stamps(scene.behindRug, scene.beforeRug)
        rug(0)
        stamps(scene.beforeRug, scene.stamps.count)
    }
}
