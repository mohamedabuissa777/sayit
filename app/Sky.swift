// The sky of the first run: one night that turns into morning while a person sets Sayit up.
// Drawn on the graphics chip. The line between sky and water is the voice: it moves when they talk, and the sun comes up from it.
import MetalKit
import SwiftUI

/// What the sky should look like. The picture moves there by itself, softly.
struct Mood: Equatable {
    var dawn: Float = 0    // 0 deep night, 0.5 blue hour, 1 morning
    var sun: Float = 0     // 0 under the water, 1 up
    var line: Float = 0    // how bright the voice line is
    var voice: Float = 0   // how loud, 0 to 1
    var depth: Float = 0   // the camera goes slowly forward from step to step
    var hush: Float = 0    // darker and calmer behind something to read
}

/// A word that lies in the water like light. The film uses it: you say it above, and the water answers below.
struct Reflected {
    let texture: MTLTexture
    /// Where it lies, from 0 to 1 across the window, y up.
    var box: SIMD4<Float>
    var bright: Float = 0
    var calm: Float = 0    // 0 broken by the waves, 1 to be read
}

/// Where somebody touched the water. The last four, each a ring that grows and fades.
final class Ripples {
    static let shared = Ripples()
    private var rings: [(x: Float, y: Float, at: Double, strong: Float)] = []
    var pointer: CGPoint?
    private var last = 0.0
    /// From 0 to 1 across the window, y down.
    func drop(_ p: CGPoint, _ strong: Float) {
        rings.append((Float(p.x), 1 - Float(p.y), CACurrentMediaTime(), strong))
        if rings.count > 4 { rings.removeFirst() }
    }
    /// The pointer goes over the water.
    func pass(_ p: CGPoint) {
        pointer = p
        let t = CACurrentMediaTime()
        guard p.y > 0.61, t - last > 0.28 else { return }
        last = t
        drop(p, 0.34)
    }
    func press() { if let p = pointer { drop(p, 1) } }
    var four: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>) {
        let t = CACurrentMediaTime()
        func one(_ i: Int) -> SIMD4<Float> { i < rings.count ? [rings[i].x, rings[i].y, Float(t - rings[i].at), rings[i].strong] : [0, 0, 99, 0] }
        return (one(0), one(1), one(2), one(3))
    }
}

final class Sky {
    static let shared = Sky()
    private struct U { var size: SIMD2<Float>, time: Float, dawn: Float, sun: Float, line: Float, voice: Float, depth: Float, hush: Float, bright: Float = 0, calm: Float = 0, fall: Float = 1, box = SIMD4<Float>(), a = SIMD4<Float>(0, 0, 99, 0), b = SIMD4<Float>(0, 0, 99, 0), c = SIMD4<Float>(0, 0, 99, 0), d = SIMD4<Float>(0, 0, 99, 0) }
    let device: MTLDevice?
    private let queue: MTLCommandQueue?
    private var pipe: MTLRenderPipelineState?, slow: MTLRenderPipelineState?
    private var nothing: MTLTexture?
    /// The film and the window behind it show one and the same sky.
    let start = CACurrentMediaTime()
    var works: Bool { pipe != nil }

    private init() {
        device = MTLCreateSystemDefaultDevice()
        queue = device?.makeCommandQueue()
        guard let device, let lib = try? device.makeLibrary(source: Self.source, options: nil) else { log("no sky: the graphics chip said no"); return }
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = lib.makeFunction(name: "corner")
        d.fragmentFunction = lib.makeFunction(name: "sky")
        d.colorAttachments[0].pixelFormat = .bgra8Unorm
        pipe = try? device.makeRenderPipelineState(descriptor: d)
        d.fragmentFunction = lib.makeFunction(name: "far")
        d.colorAttachments[0].pixelFormat = .rgba16Float
        slow = try? device.makeRenderPipelineState(descriptor: d)
        nothing = texture([0], 1, 1)
    }
    private func texture(_ bytes: [UInt8], _ w: Int, _ h: Int) -> MTLTexture? {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: w, height: h, mipmapped: false)
        let t = device?.makeTexture(descriptor: d)
        t?.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: bytes, bytesPerRow: w)
        return t
    }
    /// A word as light. Also says how wide it is for its height.
    func word(_ s: String, _ l: Letter) -> (MTLTexture, CGFloat)? {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: l.ct(260), .foregroundColor: NSColor.white]))
        let b = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds).insetBy(dx: -14, dy: -14), w = Int(b.width), h = Int(b.height)
        guard w > 0, h > 0, let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        c.textPosition = CGPoint(x: -b.minX, y: -b.minY)
        CTLineDraw(line, c)
        guard let d = c.data, let t = texture([UInt8](UnsafeBufferPointer(start: d.assumingMemoryBound(to: UInt8.self), count: w * h)), w, h) else { return nil }
        return (t, b.width / b.height)
    }

    /// The soft and slow part of the picture: air, clouds, hills, water. It is painted small and half as often, and nobody sees it.
    /// What has an edge is painted on top of it, sharp, every time: the line, the stars, the word in the water.
    final class Plate {
        fileprivate var texture: MTLTexture?
        fileprivate var turn = 0
    }

    func draw(_ m: Mood, word: Reflected? = nil, rings: Bool = false, fall: Float = 1, time: Float, size: CGSize, plate: Plate, soft: CGSize, pass: MTLRenderPassDescriptor, then: (MTLCommandBuffer) -> Void) {
        guard let pipe, let slow, let b = queue?.makeCommandBuffer() else { return }
        var u = U(size: [Float(soft.width), Float(soft.height)], time: time, dawn: m.dawn, sun: m.sun, line: m.line, voice: m.voice, depth: m.depth, hush: m.hush, fall: fall)
        if let word { u.box = word.box; u.bright = word.bright; u.calm = word.calm }
        if rings { (u.a, u.b, u.c, u.d) = Ripples.shared.four }
        let w = max(1, Int(soft.width)), h = max(1, Int(soft.height))
        if plate.texture?.width != w || plate.texture?.height != h {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: w, height: h, mipmapped: false)
            d.usage = [.renderTarget, .shaderRead]
            d.storageMode = .private
            plate.texture = device?.makeTexture(descriptor: d)
            plate.turn = 0
        }
        guard let far = plate.texture else { return }
        if plate.turn % 2 == 0 {
            let p = MTLRenderPassDescriptor()
            p.colorAttachments[0].texture = far
            p.colorAttachments[0].loadAction = .dontCare
            p.colorAttachments[0].storeAction = .store
            guard let e = b.makeRenderCommandEncoder(descriptor: p) else { return }
            e.setRenderPipelineState(slow)
            e.setFragmentBytes(&u, length: MemoryLayout<U>.stride, index: 0)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            e.endEncoding()
        }
        plate.turn += 1
        guard let e = b.makeRenderCommandEncoder(descriptor: pass) else { return }
        u.size = [Float(size.width), Float(size.height)]
        e.setRenderPipelineState(pipe)
        e.setFragmentTexture(word?.texture ?? nothing, index: 0)
        e.setFragmentTexture(far, index: 1)
        e.setFragmentBytes(&u, length: MemoryLayout<U>.stride, index: 0)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        e.endEncoding()
        then(b)
        b.commit()
    }

    /// One moment as a picture, twice as sharp as asked: for the checks, and for a Mac that does not want things to move.
    func still(_ m: Mood, word: Reflected? = nil, time: Float = 20, _ wide: Int = 1080, _ high: Int = 720) -> CGImage? {
        let w = wide * 2, h = high * 2
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]
        d.storageMode = .shared
        guard let t = device?.makeTexture(descriptor: d) else { return nil }
        let p = MTLRenderPassDescriptor()
        p.colorAttachments[0].texture = t
        p.colorAttachments[0].loadAction = .clear
        p.colorAttachments[0].storeAction = .store
        var done: MTLCommandBuffer?
        draw(m, word: word, time: time, size: CGSize(width: w, height: h), plate: Plate(), soft: CGSize(width: wide, height: high), pass: p) { done = $0 }
        done?.waitUntilCompleted()
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        t.getBytes(&bytes, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        guard let c = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue), provider: c, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    static let source = """
    #include <metal_stdlib>
    using namespace metal;
    struct U { float2 size; float time, dawn, sun, line, voice, depth, hush, bright, calm, fall; float4 box, a, b, c, d; };
    struct V { float4 at [[position]]; };
    vertex V corner(uint i [[vertex_id]]) { float2 p = float2((i << 1) & 2, i & 2); V v; v.at = float4(p * 2.0 - 1.0, 0, 1); return v; }

    static float hash(float2 p) { p = fract(p * float2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
    static float noise(float2 p) {
        float2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash(i), hash(i + float2(1, 0)), f.x), mix(hash(i + float2(0, 1)), hash(i + float2(1, 1)), f.x), f.y);
    }
    static float fbm(float2 p, int n) { float v = 0, a = 0.5; for (int i = 0; i < n; i++) { v += a * noise(p); p = p * 2.03 + float2(17.1, 9.2); a *= 0.5; } return v; }

    constant float horizon = 0.40;

    // Three times of one night, from the water up to the top.
    static float3 air(float h, float dawn) {
        float3 n0 = float3(0.085, 0.080, 0.165), n1 = float3(0.030, 0.038, 0.098), n2 = float3(0.008, 0.010, 0.030);
        float3 b0 = float3(0.560, 0.360, 0.430), b1 = float3(0.150, 0.180, 0.390), b2 = float3(0.030, 0.052, 0.150);
        float3 d0 = float3(1.000, 0.700, 0.440), d1 = float3(0.700, 0.480, 0.560), d2 = float3(0.170, 0.250, 0.450);
        float a = smoothstep(0.0, 0.55, dawn), b = smoothstep(0.5, 1.0, dawn);
        float3 c0 = mix(mix(n0, b0, a), d0, b), c1 = mix(mix(n1, b1, a), d1, b), c2 = mix(mix(n2, b2, a), d2, b);
        return mix(mix(c0, c1, smoothstep(0.0, 0.32, h)), c2, smoothstep(0.22, 1.0, h));
    }

    static float3 stars(float2 p, float time, float scale, float keep) {
        float2 g = p * scale, i = floor(g), f = fract(g) - 0.5;
        float r = hash(i + scale);
        if (r < keep) return float3(0);
        float2 o = (float2(hash(i + 3.1), hash(i + 7.7)) - 0.5) * 0.7;
        float big = pow(hash(i + 11.3), 6.0), d = length(f - o);
        float tw = 0.65 + 0.35 * sin(time * (0.6 + 2.2 * hash(i + 5.5)) + r * 60.0);
        float s = exp(-d * d * mix(900.0, 160.0, big)) * mix(0.35, 1.5, big) * tw;
        return s * mix(float3(0.75, 0.84, 1.0), float3(1.0, 0.86, 0.70), hash(i + 1.7));
    }

    static float3 allStars(float2 p, constant U &u) {
        float2 sp = p + float2(u.depth * 0.015, 0);
        return stars(sp, u.time, 46.0, 0.86) + stars(sp + 3.7, u.time, 88.0, 0.88) * 0.7 + stars(sp + 9.1, u.time, 150.0, 0.90) * 0.4;
    }

    static float ridge(float x, float seed, float rough) { return fbm(float2(x * rough + seed, seed * 1.7), 5); }

    // Where the voice is, at this place along the line.
    static float wave(float x, constant U &u) {
        float e = exp(-pow((x - 0.5) * 2.9, 2.0)), t = u.time;
        float w = sin(x * 38.0 - t * 5.2) * 0.50 + sin(x * 71.0 + t * 7.9) * 0.28 + sin(x * 19.0 - t * 2.1) * 0.42 + sin(x * 127.0 - t * 11.0) * 0.14;
        float breath = 0.0022 * sin(t * 0.9 + x * 6.0);
        return e * (w * (0.0012 + 0.075 * u.voice) + breath);
    }

    // `seen`: how much of a star would show here. The stars of the sky itself are painted later, sharp.
    static float3 scene(float2 uv, constant U &u, float asp, bool mirror, thread float &seen) {
        float h = (uv.y - horizon) / (1.0 - horizon);
        float2 p = float2((uv.x - 0.5) * asp, uv.y);
        float t = u.time, night = 1.0 - smoothstep(0.25, 0.85, u.dawn);
        float3 c = air(clamp(h, 0.0, 1.0), u.dawn);

        // Slow light in the night sky, like breath in cold air.
        float2 q = p * 1.5 + float2(t * 0.006 + u.depth * 0.25, u.depth * 0.05);
        float w1 = fbm(q + float2(t * 0.011, 0), 4), w2 = fbm(q * 1.7 + w1 * 1.7 - t * 0.008, 5);
        float veil = smoothstep(0.42, 0.92, w2) * smoothstep(0.02, 0.35, h) * (1.0 - 0.55 * h);
        float3 veilC = mix(float3(0.10, 0.30, 0.36), float3(0.34, 0.16, 0.46), smoothstep(0.35, 0.65, w1));
        c += veil * veilC * (0.62 * night + 0.05);
        // Long thin clouds that take the light of the morning from below.
        float cl = fbm(float2(p.x * 1.3 + t * 0.010 + u.depth * 0.2, h * 7.0 + w1 * 1.2), 5);
        float cloud = smoothstep(0.50, 0.80, cl) * smoothstep(0.03, 0.16, h) * (1.0 - smoothstep(0.35, 0.95, h));
        c = mix(c, mix(float3(0.045, 0.045, 0.095), mix(float3(0.62, 0.36, 0.44), float3(1.0, 0.74, 0.55), smoothstep(0.55, 1.0, u.dawn)), smoothstep(0.15, 0.7, u.dawn)), cloud * mix(0.35, 0.62, u.dawn));

        seen = night * smoothstep(0.02, 0.30, h) * (1.0 - cloud * 0.8);
        if (mirror) c += allStars(p, u) * seen;

        // The sun comes out of the line.
        float2 sc = float2(0, horizon - 0.10 + 0.19 * u.sun);
        float sd = length(p - sc), up = smoothstep(0.0, 0.25, u.sun);
        c += up * (exp(-sd * 3.2) * float3(1.0, 0.52, 0.26) * 0.62 + exp(-sd * 9.0) * float3(1.0, 0.76, 0.48) * 0.55);
        c = mix(c, mirror ? float3(1.0, 0.80, 0.56) : float3(1.0, 0.95, 0.84), up * (mirror ? 0.62 : 1.0) * smoothstep(0.0855, 0.0815, sd));

        // Two rows of hills, the far one in mist.
        float x = p.x + u.depth * 0.05;
        float r1 = horizon + 0.012 + 0.150 * pow(ridge(x + 4.0, 2.3, 1.7), 1.7) * (0.45 + 0.55 * smoothstep(0.05, 0.65, abs(p.x)));
        float r2 = horizon - 0.002 + 0.135 * pow(ridge(x * 1.15 + 9.0, 7.9, 2.6), 2.1) * smoothstep(0.10, 0.85, abs(p.x));
        float3 low = air(0.02, u.dawn);
        float k1 = smoothstep(0.0016, -0.0016, uv.y - r1), k2 = smoothstep(0.0016, -0.0016, uv.y - r2);
        c = mix(c, low * mix(0.42, 0.66, u.dawn) + float3(0.004, 0.006, 0.016), k1);
        c = mix(c, low * mix(0.13, 0.30, u.dawn) + float3(0.002, 0.003, 0.009), k2);
        seen *= (1.0 - k1) * (1.0 - k2);
        float mist = exp(-max(0.0, uv.y - horizon) * 26.0) * (0.55 + 0.45 * fbm(float2(p.x * 2.2 - t * 0.02, 3.0), 3));
        c = mix(c, low * 1.12, mist * mix(0.36, 0.60, u.dawn));
        return c;
    }

    // A ring on the water, flat like the water is.
    static float ring(float4 r, float2 at, float asp) {
        if (r.w <= 0.0 || r.z > 5.0 || r.y >= horizon) return 0.0;
        float z = 1.0 / ((horizon - r.y) / horizon + 0.045);
        float2 p = float2((r.x - 0.5) * asp * z * 1.6, z * 3.4), d = at - p;
        float far = length(d * float2(1.0, 0.75)), front = r.z * 2.6;
        return sin((far - front) * 7.5) * exp(-pow((far - front * 0.86) * 1.1, 2.0)) * exp(-r.z * 1.15) * r.w;
    }

    // First: the soft picture. Its fourth number is what the sharp one needs: how much of a star shows, and in the water how the waves stand.
    fragment float4 far(V in [[stage_in]], constant U &u [[buffer(0)]]) {
        float2 uv = float2(in.at.x / u.size.x, 1.0 - in.at.y / u.size.y);
        float asp = u.size.x / u.size.y, seen = 0;
        if (uv.y >= horizon) { float3 c = scene(uv, u, asp, false, seen); return float4(c, seen); }
        // The water: the same sky upside down, broken by small waves that get longer toward us.
        float d = (horizon - uv.y) / horizon, t = u.time;
        float z = 1.0 / (d + 0.045);
        float2 flat = float2((uv.x - 0.5) * asp * z * 1.6, z * 3.4), g = flat + float2(0, t * 0.16);
        float rip = (fbm(g * float2(1.0, 1.5) + t * 0.05, 4) - 0.47);
        rip += (ring(u.a, flat, asp) + ring(u.b, flat, asp) + ring(u.c, flat, asp) + ring(u.d, flat, asp)) * 0.24;
        float2 m = float2(uv.x + rip * 0.030 * (0.25 + d), horizon + (horizon - uv.y) * 0.86 + rip * 0.105 * (0.10 + d));
        m.y = max(m.y, horizon + 0.001);
        float3 c = scene(m, u, asp, true, seen) * mix(float3(0.80), mix(float3(0.46), float3(0.66, 0.50, 0.46), u.sun), d);
        c += air(0.05, u.dawn) * pow(max(0.0, rip + 0.20), 3.0) * 1.7 * (1.0 - d * 0.7);
        // Light on the waves, under the sun and under the voice.
        float col = exp(-pow((uv.x - 0.5) * asp * (3.4 - 1.6 * d), 2.0));
        c += col * smoothstep(0.02, 0.30, rip + 0.10) * (u.sun * float3(1.0, 0.66, 0.38) * 0.62 + u.line * (0.05 + 0.55 * u.voice) * float3(1.0, 0.76, 0.50)) * (1.0 - d * 0.55);
        return float4(c, rip);
    }

    // Reads the soft picture with a curve instead of straight lines, so its edges have no steps.
    static float4 smooth(texture2d<float> x, float2 uv, float2 z) {
        constexpr sampler s(filter::linear, address::clamp_to_edge);
        float2 at = uv * z, c = floor(at - 0.5) + 0.5, f = at - c;
        float2 w0 = f * (-0.5 + f * (1.0 - 0.5 * f)), w1 = 1.0 + f * f * (-2.5 + 1.5 * f), w2 = f * (0.5 + f * (2.0 - 1.5 * f)), w3 = f * f * (-0.5 + 0.5 * f);
        float2 w = w1 + w2, a = (c - 1.0) / z, b = (c + w2 / w) / z, d = (c + 2.0) / z;
        float4 r = x.sample(s, float2(b.x, a.y)) * w.x * w0.y + x.sample(s, float2(a.x, b.y)) * w0.x * w.y + x.sample(s, b) * w.x * w.y + x.sample(s, float2(d.x, b.y)) * w3.x * w.y + x.sample(s, float2(b.x, d.y)) * w.x * w3.y;
        return r / (w.x * w0.y + w0.x * w.y + w.x * w.y + w3.x * w.y + w.x * w3.y);
    }

    // Then: everything with an edge, as sharp as the screen is.
    fragment float4 sky(V in [[stage_in]], constant U &u [[buffer(0)]], texture2d<float> word [[texture(0)]], texture2d<float> soft [[texture(1)]]) {
        float2 uv = float2(in.at.x / u.size.x, 1.0 - in.at.y / u.size.y), z = float2(soft.get_width(), soft.get_height());
        float asp = u.size.x / u.size.y, edge = 2.5 / z.y;
        bool up = uv.y >= horizon;
        // Sky and water never bleed into each other: each is read only on its own side.
        float4 far = smooth(soft, float2(uv.x, 1.0 - (up ? max(uv.y, horizon + edge) : min(uv.y, horizon - edge))), z);
        float3 c = max(far.rgb, 0.0);
        if (up) c += allStars(float2((uv.x - 0.5) * asp, uv.y), u) * clamp(far.a, 0.0, 1.0);
        else if (u.bright > 0.0 && uv.x > u.box.x - 0.10 && uv.x < u.box.z + 0.10 && uv.y > u.box.y - 0.12 && uv.y < u.box.w + 0.12) {
            // The answer lies in the water, and the waves run through it.
            constexpr sampler s(filter::linear, address::clamp_to_zero);
            float loose = 1.0 - u.calm, rip = 0;
            // The small shivers of the water would give the letters teeth: the word feels only the longer waves.
            constexpr sampler wide(filter::linear, address::clamp_to_edge);
            for (int j = -3; j <= 3; j++) for (int i = -1; i <= 1; i++) rip += soft.sample(wide, float2(uv.x + float(i) * 2.0 / z.x, 1.0 - min(uv.y, horizon - edge) + float(j) * 1.5 / z.y)).a;
            rip /= 21.0;
            float2 q = (uv + float2(rip * (0.0045 + 0.10 * loose), rip * (0.0030 + 0.16 * loose)) - u.box.xy) / (u.box.zw - u.box.xy);
            if (all(q > -0.35) && all(q < 1.35)) {
                float2 at = float2(q.x, 1.0 - q.y);
                float ink = smoothstep(0.30, 0.70, word.sample(s, at).r), halo = 0;
                // A glow without an edge: three rings, each weaker than the one inside it.
                for (int r = 1; r <= 3; r++) for (int i = 0; i < 8; i++) { float k = (float(i) + 0.33 * float(r)) * 0.7854; halo += word.sample(s, at + float2(cos(k), sin(k)) * float2(0.011, 0.034) * float(r) * (1.0 + 1.5 * loose)).r * (4.0 - float(r)); }
                c += u.bright * (ink * (0.82 + 0.7 * rip) * float3(1.0, 0.90, 0.74) + (1.0 - ink) * halo / 48.0 * 0.20 * float3(1.0, 0.72, 0.44));
            }
        }
        // The voice.
        float y = horizon + wave(uv.x, u), e = exp(-pow((uv.x - 0.5) * 2.35, 2.0)), dy = abs(uv.y - y);
        float3 warm = mix(float3(1.0, 0.80, 0.56), float3(1.0, 0.92, 0.78), u.voice);
        c += u.line * e * warm * (exp(-dy * 1100.0) * 1.15 + exp(-dy * 190.0) * 0.34 + exp(-dy * 26.0) * (0.085 + 0.20 * u.voice));

        c *= mix(1.0, 0.50, u.hush);
        float2 v = uv - 0.5; c *= 1.0 - dot(v, v) * 0.62;
        c = c / (1.0 + max(0.0, max(c.r, max(c.g, c.b)) - 0.92));         // no hard white
        c += (hash(in.at.xy + fract(u.time) * 91.7) - 0.5) * 0.018;        // grain, so the dark has no steps in it
        // Night comes down over whatever was there.
        float here = u.fall >= 1.0 ? 1.0 : smoothstep(0.0, 1.0, (uv.y - 1.0) / 0.75 + u.fall * (1.0 + 1.0 / 0.75));
        return float4(saturate(c) * here, here);
    }
    """
}

/// The moving sky. It draws only while somebody can see it.
struct SkyView: NSViewRepresentable {
    var mood: Mood
    let voice: () -> Float
    /// The word in the water, asked for at every picture.
    var word: () -> Reflected? = { nil }
    /// From 0 to 1 while night comes down over the screen. Only the film uses it.
    var fall: (() -> Float)?
    /// Nobody can see it yet: then it does not draw.
    var sleeps: () -> Bool = { false }

    final class Painter: NSObject, MTKViewDelegate {
        var goal = Mood(), now = Mood(), voice: () -> Float = { 0 }, word: () -> Reflected? = { nil }, fall: (() -> Float)?, sleeps: () -> Bool = { false }
        private let plate = Sky.Plate()
        private var last = CACurrentMediaTime()
        func mtkView(_ v: MTKView, drawableSizeWillChange size: CGSize) {}
        func draw(in v: MTKView) {
            guard !sleeps(), v.window?.occlusionState.contains(.visible) == true, let p = v.currentRenderPassDescriptor, let d = v.currentDrawable else { return }
            let t = CACurrentMediaTime(), dt = Float(min(0.1, t - last))
            last = t
            func ease(_ a: inout Float, _ b: Float, _ speed: Float) { a += (b - a) * (1 - exp(-dt * speed)) }
            ease(&now.dawn, goal.dawn, 0.9); ease(&now.sun, goal.sun, 0.55); ease(&now.line, goal.line, 1.6); ease(&now.depth, goal.depth, 0.8); ease(&now.hush, goal.hush, 2.2)
            let loud = max(goal.voice, voice())
            ease(&now.voice, loud, loud > now.voice ? 16 : 5)  // quick to rise, slow to fall
            let here = fall?() ?? 1, wide = v.bounds.width, k = min(1, 1080 / max(1, wide))
            if here >= 1, v.layer?.isOpaque == false { v.layer?.isOpaque = true }
            if fall != nil { Pace.shared.tick(t) }
            Sky.shared.draw(now, word: word(), rings: true, fall: here, time: Float(t - Sky.shared.start) + 12, size: v.drawableSize, plate: plate, soft: CGSize(width: (wide * k).rounded(), height: (v.bounds.height * k).rounded()), pass: p) { $0.present(d) }
        }
    }
    func makeCoordinator() -> Painter { Painter() }
    func makeNSView(context: Context) -> MTKView {
        let v = MTKView(frame: .zero, device: Sky.shared.device)
        v.delegate = context.coordinator
        v.colorPixelFormat = .bgra8Unorm
        v.preferredFramesPerSecond = 60
        v.layer?.isOpaque = fall == nil
        v.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        v.autoResizeDrawable = true
        context.coordinator.now = mood
        context.coordinator.goal = mood
        context.coordinator.voice = voice
        context.coordinator.word = word
        context.coordinator.fall = fall
        context.coordinator.sleeps = sleeps
        return v
    }
    func updateNSView(_ v: MTKView, context: Context) { context.coordinator.goal = mood; context.coordinator.voice = voice; context.coordinator.word = word }
}

/// Counts how evenly the pictures come, so a stutter on somebody's Mac is a number in the log and not a feeling.
final class Pace {
    static let shared = Pace()
    private var start = 0.0, last = 0.0, n = 0, worst: [(gap: Double, at: Double)] = []
    func begin() { start = CACurrentMediaTime(); last = 0; n = 0; worst = [] }
    func tick(_ t: Double) {
        guard start > 0 else { return }
        if last > 0, t - last > 0.030 { worst.append((t - last, last - start)) }
        last = t
        n += 1
    }
    func end() -> String {
        let long = max(0.001, last - start), w = worst.sorted { $0.gap > $1.gap }.prefix(3).map { "\(Int($0.gap * 1000)) ms at \(String(format: "%.1f", $0.at))s" }
        start = 0
        return "\(Int((Double(n) / long).rounded())) pictures a second, \(worst.count) stops over 30 ms\(w.isEmpty ? "" : ": " + w.joined(separator: ", "))"
    }
}
