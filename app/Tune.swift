// The sounds of the first run. There is no sound file: every note is made here, on their Mac.
// The night is in maqam Bayati on D, with its second between E flat and E. The morning is in major.
import AVFoundation

/// Paints sound into two long rows of numbers, left and right.
final class Score {
    static let rate = 44100.0
    private(set) var l: [Float], r: [Float]
    private var seed: UInt64 = 0x5A17
    init(_ seconds: Double) { l = .init(repeating: 0, count: Int(seconds * Self.rate)); r = l }

    static let bayati: [Double] = [0, 150, 300, 500, 700, 800, 1000], major: [Double] = [0, 200, 400, 500, 700, 900, 1100]
    /// Step 0 is the D above middle C, 7 is the next D, -7 the one below.
    static func pitch(_ step: Int, _ scale: [Double] = bayati) -> Double {
        let o = Int((Double(step) / 7).rounded(.down)), n = step - o * 7
        return 293.665 * pow(2, Double(o) + scale[n] / 1200)
    }
    private func chance() -> Float { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Float(seed >> 40) / Float(1 << 24) * 2 - 1 }
    private func put(_ i: Int, _ v: Float, _ pan: Float) {
        guard i >= 0, i < l.count else { return }
        l[i] += v * (1 - max(0, pan)); r[i] += v * (1 + min(0, pan))
    }

    /// One plucked note, like a qanun: three strings side by side, a little apart.
    func pluck(_ hz: Double, at: Double, _ loud: Float = 0.3, pan: Float = 0, long: Double = 4, soft: Float = 0.58) {
        let from = Int(at * Self.rate), n = Int(long * Self.rate)
        for (k, off) in [1.0, 1.0013, 0.9989].enumerated() {
            let whole = Self.rate / (hz * off) - 0.5, size = Int(whole), rest = Float(whole - Double(size)), c = (1 - rest) / (1 + rest)
            guard size > 4 else { continue }
            var string = [Float](repeating: 0, count: size), low: Float = 0
            for i in 0..<size { low += (chance() - low) * (1 - soft); string[i] = low }
            // Plucked near the end of the string: that makes it bright and thin.
            let near = max(1, size / 8), whole0 = string
            for i in 0..<size { string[i] = whole0[i] - 0.85 * whole0[(i + size - near) % size] }
            let mid = string.reduce(0, +) / Float(size), top = max(0.001, string.map { abs($0 - mid) }.max() ?? 1)
            for i in 0..<size { string[i] = (string[i] - mid) / top }
            let keep = Float(pow(0.001, 1 / (hz * long * 1.5)))
            var p = 0, last: Float = 0, inA: Float = 0, outA: Float = 0
            let start = from + k * 60
            for i in 0..<n {
                let x = string[p], even = 0.5 * (x + last) * keep
                last = x
                let y = c * even + inA - c * outA
                inA = even; outA = y
                string[p] = y
                p = p + 1 == size ? 0 : p + 1
                let end = Float(min(1, Double(n - i) / (0.25 * Self.rate))), begin = Float(min(1, Double(i) / 90))
                put(start + i, x * loud * 0.36 * end * begin, pan + Float(k - 1) * 0.18)
            }
        }
    }

    /// A warm held sound under everything.
    func pad(_ hz: [Double], at: Double, long: Double, _ loud: Float = 0.05, rise: Double = 1.6, fall: Double = 2.2) {
        let size = 2048
        var table = [Float](repeating: 0, count: size)
        for h in 1...7 { for i in 0..<size { table[i] += Float(sin(2 * .pi * Double(h * i) / Double(size)) / pow(Double(h), 1.9)) } }
        let from = Int(at * Self.rate), n = Int(long * Self.rate)
        for (k, f) in hz.enumerated() {
            for (j, off) in [0.9978, 1.0, 1.0021].enumerated() {
                var phase = Double((k * 7 + j * 3) % 10) / 10 * Double(size)
                let go = f * off * Double(size) / Self.rate, pan = Float(j - 1) * 0.6
                for i in 0..<n {
                    let t = Double(i) / Self.rate, e = min(1, t / rise) * min(1, (long - t) / fall)
                    let breath = 0.82 + 0.18 * sin(t * (0.7 + 0.13 * Double(k)) + Double(j))
                    put(from + i, table[Int(phase) & (size - 1)] * loud * Float(e * e * (3 - 2 * e) * breath), pan)
                    phase += go
                    if phase >= Double(size) { phase -= Double(size) }
                }
            }
        }
    }

    /// Night air. More felt than heard.
    func air(at: Double, long: Double, _ loud: Float = 0.02) {
        var a: Float = 0, b: Float = 0, c: Float = 0, d: Float = 0
        let from = Int(at * Self.rate), n = Int(long * Self.rate)
        for i in 0..<n {
            let t = Double(i) / Self.rate, e = Float(min(1, t / 2) * min(1, (long - t) / 2)), k = Float(0.035 + 0.022 * sin(t * 0.8))
            a += (chance() - a) * k; b += (a - b) * k; c += (chance() - c) * k; d += (c - d) * k
            guard from + i < l.count else { break }
            l[from + i] += b * loud * 9 * e; r[from + i] += d * loud * 9 * e
        }
    }

    /// The ground moves when the big word lands.
    func boom(at: Double, _ loud: Float = 0.5) {
        var phase = 0.0
        for i in 0..<Int(2.4 * Self.rate) {
            let t = Double(i) / Self.rate, f = 52 + 40 * exp(-t * 9)
            phase += 2 * .pi * f / Self.rate
            put(Int(at * Self.rate) + i, tanhf(Float(sin(phase)) * 1.6) * loud * Float(exp(-t * 2.3) * min(1, t * 200)), 0)
        }
    }

    /// Small lights, high up.
    func shimmer(at: Double, _ steps: [Int], _ scale: [Double] = Score.bayati, _ loud: Float = 0.02, spread: Double = 0.7) {
        for (k, s) in steps.enumerated() {
            let f = Self.pitch(s, scale), start = at + spread * Double(k) / Double(max(1, steps.count)), pan = Float((k * 5) % 7) / 3.5 - 0.95
            for i in 0..<Int(1.7 * Self.rate) {
                let t = Double(i) / Self.rate
                put(Int(start * Self.rate) + i, Float(sin(2 * .pi * f * t) + 0.35 * sin(2 * .pi * f * 2.76 * t) * exp(-t * 5)) * loud * Float(exp(-t * 3.2) * min(1, t * 90)), pan)
            }
        }
    }

    /// A small wooden touch. Four of them, a little different each, so it never sounds like a machine.
    func touch(at: Double, kind: Int, _ loud: Float = 0.22, deep: Bool = false) {
        let hz = (deep ? 150.0 : 290) * [1, 1.09, 0.93, 1.16][kind & 3], ring = (deep ? 640.0 : 1480) * [1, 0.94, 1.07, 1.12][kind & 3]
        for i in 0..<Int(0.16 * Self.rate) {
            let t = Double(i) / Self.rate
            let v = sin(2 * .pi * hz * t) * exp(-t * (deep ? 34 : 52)) + 0.42 * sin(2 * .pi * ring * t) * exp(-t * 130) + 0.30 * Double(chance()) * exp(-t * 620)
            put(Int(at * Self.rate) + i, Float(v * min(1, t * 1500)) * loud, 0)
        }
    }

    /// A wide room of stone.
    func room(_ wet: Float = 0.34, long: Float = 0.86) {
        func hall(_ dry: [Float], _ off: Int) -> [Float] {
            // Deep sound stays out of the room, or it piles up in there.
            var deep: Float = 0, deeper: Float = 0
            let x = dry.map { v -> Float in deep += (v - deep) * 0.034; let u = v - deep; deeper += (u - deeper) * 0.034; return u - deeper }
            var sum = [Float](repeating: 0, count: x.count)
            for d in [1557, 1617, 1491, 1422, 1277, 1356, 1188, 1116] {
                var line = [Float](repeating: 0, count: d + off), p = 0, low: Float = 0
                for i in 0..<x.count { let o = line[p]; low = o * 0.72 + low * 0.28; line[p] = x[i] * 0.055 + low * long; sum[i] += o; p = p + 1 == line.count ? 0 : p + 1 }
            }
            for d in [556, 441, 341, 225] {
                var line = [Float](repeating: 0, count: d + off), p = 0
                for i in 0..<x.count { let o = line[p]; line[p] = sum[i] + o * 0.5; sum[i] = o - sum[i]; p = p + 1 == line.count ? 0 : p + 1 }
            }
            return sum
        }
        let a = hall(l, 0), b = hall(r, 23)
        for i in l.indices { l[i] = l[i] * (1 - wet * 0.4) + a[i] * wet * 3; r[i] = r[i] * (1 - wet * 0.4) + b[i] * wet * 3 }
    }

    /// Never louder than this, and round at the top instead of cut.
    func finish(_ top: Float = 0.8, end: Double = 0.4) {
        let peak = max(l.map(abs).max() ?? 0, r.map(abs).max() ?? 0)
        guard peak > 0 else { return }
        let k = min(top / peak, 1.6), tail = Int(end * Self.rate)
        for i in l.indices { let e = min(1, Float(l.count - i) / Float(tail)); l[i] *= k * e; r[i] *= k * e }
    }
    var buffer: AVAudioPCMBuffer? {
        guard let f = AVAudioFormat(standardFormatWithSampleRate: Self.rate, channels: 2), let b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(l.count)), let c = b.floatChannelData else { return nil }
        b.frameLength = b.frameCapacity
        l.withUnsafeBufferPointer { c[0].update(from: $0.baseAddress!, count: l.count) }
        r.withUnsafeBufferPointer { c[1].update(from: $0.baseAddress!, count: r.count) }
        return b
    }

    /// Lays another piece into this one.
    func add(_ o: Score, at: Double, _ loud: Float) {
        let from = Int(at * Self.rate)
        for i in o.l.indices where from + i >= 0 && from + i < l.count { l[from + i] += o.l[i] * loud; r[from + i] += o.r[i] * loud }
    }

    // MARK: the pieces

    /// Under the opening film. `stars` are the moments a star becomes a dot, and each one is a note.
    static func film(_ stars: [Double], strike: Double, long: Double) -> Score {
        let s = Score(long)
        let song = [0, 1, 2, 1, 2, 3, 4, 3, 2, 3, 4, 5, 4, 3, 4, 6]  // it asks four times, and climbs
        s.air(at: 0, long: long, 0.022)
        s.pad([pitch(-14), pitch(-10)], at: 0.4, long: strike - 0.5, 0.036, rise: 2.4, fall: 0.5)
        s.pad([pitch(-7), pitch(-4)], at: 3.4, long: strike - 3.5, 0.022, rise: 2.6, fall: 0.4)
        for (i, t) in stars.enumerated() {
            let n = song[i % song.count]
            s.pluck(pitch(n), at: t, 0.42 + 0.018 * Float(i), pan: Float(i % 3 - 1) * 0.3)
            s.shimmer(at: t, [n + 14], bayati, 0.010, spread: 0)
        }
        // The answer.
        s.boom(at: strike, 0.34)
        for (i, n) in [-14, -7, -3, 0, 4, 7].enumerated() { s.pluck(pitch(n), at: strike + 0.028 * Double(i), 0.52 - 0.03 * Float(i), pan: Float(i) * 0.22 - 0.55, long: 5, soft: 0.42) }
        s.pad([pitch(-14), pitch(-7), pitch(-3), pitch(0)], at: strike, long: long - strike, 0.040, rise: 0.5, fall: 2.8)
        s.shimmer(at: strike + 0.05, [14, 18, 21, 16, 25, 21, 28], bayati, 0.018, spread: 0.9)
        for (i, n) in [4, 3, 1, 0].enumerated() { s.pluck(pitch(n), at: strike + 1.55 + [0, 0.42, 0.84, 1.4][i], 0.34, pan: 0.2, long: 4) }
        s.room(0.42, long: 0.935)
        s.finish(0.84, end: 1.6)
        return s
    }
    static func star(_ step: Int) -> Score {
        let s = Score(4)
        s.pluck(pitch(step), at: 0, 0.26, long: 3.6)
        s.shimmer(at: 0, [step + 14], bayati, 0.012, spread: 0)
        s.room(0.46, long: 0.92)
        s.finish(0.34, end: 1)
        return s
    }
    /// The same strings, and now the scale is major: morning.
    static func sunrise() -> Score {
        let s = Score(9)
        s.pad([pitch(-14, major), pitch(-7, major), pitch(-3, major), pitch(2, major)], at: 0, long: 8.6, 0.026, rise: 2.6, fall: 3.4)
        for (i, n) in [-7, -3, 0, 2, 4, 7, 9, 11].enumerated() { s.pluck(pitch(n, major), at: 0.55 + 0.21 * Double(i), 0.36 + 0.014 * Float(i), pan: Float(i % 4) * 0.3 - 0.45, long: 4.4) }
        for (i, n) in [9, 7, 8, 7].enumerated() { s.pluck(pitch(n, major), at: 3.3 + [0, 0.42, 0.84, 1.5][i], 0.36, pan: -0.15, long: 4.4) }
        s.shimmer(at: 2.2, [14, 16, 18, 21, 23, 25, 28], major, 0.014, spread: 1.6)
        s.room(0.42, long: 0.93)
        s.finish(0.50, end: 1.8)
        return s
    }
    static func wood(_ kind: Int, deep: Bool = false) -> Score { let s = Score(0.5); s.touch(at: 0, kind: kind, deep: deep); s.room(0.10, long: 0.6); s.finish(deep ? 0.34 : 0.20, end: 0.1); return s }
}

/// Plays them. Silent until somebody sees the first run, silent while the microphone is open, and silent when they already hear something else.
final class Tune {
    static let shared = Tune()
    enum Piece: Hashable { case film, star(Int), sunrise, wood(Int), key }
    /// Their own switch, on the first screen.
    var muted = UserDefaults.standard.bool(forKey: "noSetupSound") { didSet { UserDefaults.standard.set(muted, forKey: "noSetupSound"); if muted { quiet() } } }
    /// The microphone listens now: a note of ours would be heard as their voice.
    var micOpen = false { didSet { if micOpen && !oldValue { quiet() } } }
    private(set) var on = false
    /// For the video: what would be played, and how loud. Then nothing sounds on this Mac.
    var told: ((Piece, Float) -> Void)?
    private var made: [Piece: AVAudioPCMBuffer] = [:]
    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var turn = 0, kind = 0, filming = 0, last = Date.distantPast
    private let q = DispatchQueue(label: "sayit.tune", qos: .userInitiated)
    private var stars: [Double] = [], strike = 0.0, long = 0.0

    /// Makes the notes ahead of time. `then` comes when the film can start.
    func ready(stars: [Double], strike: Double, long: Double, then: @escaping () -> Void) {
        (self.stars, self.strike, self.long) = (stars, strike, long)
        q.async { [self] in
            let busy = Hush.macLook()?.playing == true  // they are listening to something: then we say nothing
            if !busy { for p in [Piece.film, .wood(0), .wood(1), .wood(2), .wood(3)] { make(p) } }
            DispatchQueue.main.async { self.on = !busy; then() }
            Thread.sleep(forTimeInterval: 3)  // the film opens now, and gets the Mac for itself
            if !busy { for n in -3...9 { make(.star(n)) }; make(.sunrise); make(.key) }
        }
    }
    private func make(_ p: Piece) {
        guard made[p] == nil else { return }
        let s: Score = switch p {
        case .film: .film(stars, strike: strike, long: long)
        case .star(let n): .star(n)
        case .sunrise: .sunrise()
        case .wood(let k): .wood(k)
        case .key: .wood(1, deep: true)
        }
        let b = s.buffer
        DispatchQueue.main.async { self.made[p] = b }
    }
    private func play(_ p: Piece, _ loud: Float = 1) {
        if let told { if !micOpen { told(p, loud) }; return }
        guard on, !muted, !micOpen, let b = made[p] else { return }
        if players.isEmpty {
            for _ in 0..<10 { let n = AVAudioPlayerNode(); engine.attach(n); engine.connect(n, to: engine.mainMixerNode, format: b.format); players.append(n) }
            engine.mainMixerNode.outputVolume = 0.6
        }
        if !engine.isRunning { guard (try? engine.start()) != nil else { return } }
        let n = players[turn % players.count]
        turn += 1
        n.stop()
        n.volume = loud
        n.scheduleBuffer(b, at: nil)
        n.play()
    }
    func film() { filming = turn % 10; play(.film) }
    /// The film was left early: its music goes away softly.
    func fade() {
        guard players.indices.contains(filming) else { return }
        let n = players[filming]
        for i in 1...20 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.05 * Double(i)) { n.volume = 1 - Float(i) / 20; if i == 20 { n.stop() } } }
    }
    func star(_ step: Int, _ loud: Float = 1) { play(.star(max(-3, min(9, step))), loud) }
    /// Words come in fast. Not every one gets a note, or it turns into rain on a tin roof.
    func word(_ i: Int) {
        guard Date().timeIntervalSince(last) > 0.13 else { return }
        last = Date()
        star([0, 2, 4, 3, 5, 4, 7, 6, 4, 2, 3, 1][i % 12], 0.34)
    }
    func wood() { kind += 1; play(.wood(kind & 3)) }
    func key() { play(.key) }
    func sunrise() { play(.sunrise) }
    func quiet() { for n in players { n.stop() } }
    /// The first run is over: give everything back.
    func end() { on = false; DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [self] in guard !on else { return }; quiet(); engine.stop(); made = [:] } }
}
