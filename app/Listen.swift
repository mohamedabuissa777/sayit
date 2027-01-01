// From the microphone to their words, while they are still talking.
import AVFoundation
import AppKit
import CoreAudio

/// Any microphone format in, 16 kHz mono out. Built from the sound itself, so a headset that changes format is fine.
final class Squeeze {
    private let to = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true)!
    private var conv: AVAudioConverter?

    func feed(_ buf: AVAudioPCMBuffer) -> [Int16] {
        if conv?.inputFormat != buf.format { conv = AVAudioConverter(from: buf.format, to: to) }
        guard let conv,
            let out = AVAudioPCMBuffer(
                pcmFormat: to, frameCapacity: AVAudioFrameCount(Double(buf.frameLength) * 16000 / buf.format.sampleRate) + 64)
        else { return [] }
        var given = false
        conv.convert(to: out, error: nil) { _, status in
            status.pointee = given ? .noDataNow : .haveData
            defer { given = true }
            return given ? nil : buf
        }
        guard let s = out.int16ChannelData?[0] else { return [] }
        return Array(UnsafeBufferPointer(start: s, count: Int(out.frameLength)))
    }
}

func loudness(_ s: ArraySlice<Int16>) -> Float {
    guard !s.isEmpty else { return 0 }
    return (s.reduce(Float(0)) { $0 + (Float($1) / 32768) * (Float($1) / 32768) } / Float(s.count)).squareRoot()
}

/// Is there noise all the time? The same test as in voice.py: how far the soft moments are under the loud ones.
func loudRoom(_ pcm: [Int16]) -> Bool {
    let l = stride(from: 0, to: pcm.count - 480, by: 480).map { 20 * log10(loudness(pcm[$0..<$0 + 480]) + 1e-5) }.filter { $0 > -85 }.sorted()
    return l.count >= 50 && l[l.count * 9 / 10] - l[l.count / 50] < 28
}

// MARK: - Microphone

/// One microphone, set up ahead of time and off until they press the keys, so it opens at once.
final class Microphone {
    private let q = DispatchQueue(label: "sayit.mic", qos: .userInteractive)
    private var engine: AVAudioEngine?
    private var device: AudioDeviceID = 0
    private var watch: NSObjectProtocol?
    private var running = false
    private let lock = NSLock()
    private var sink: (([Int16]) -> Void)?

    /// Sets it up without turning it on.
    func ready() { q.async { if self.engine == nil { self.build() } } }

    private static func current() -> AudioDeviceID {
        var id = AudioDeviceID(0), size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var a = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice,
                                           mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id)
        return id
    }

    private func build() {
        if let watch { NotificationCenter.default.removeObserver(watch) }
        engine?.stop()
        engine = nil
        let e = AVAudioEngine()
        guard e.inputNode.inputFormat(forBus: 0).sampleRate > 0 else { return }
        let squeeze = Squeeze()
        e.inputNode.installTap(onBus: 0, bufferSize: 2048, format: nil) { [weak self] buf, _ in
            guard let self else { return }
            let s = squeeze.feed(buf)
            self.lock.lock()
            let to = self.sink
            self.lock.unlock()
            if !s.isEmpty { to?(s) }
        }
        e.prepare()
        device = Self.current()
        engine = e
        // AirPods switch format when their microphone opens, which stops the engine. Set it up again and go on.
        watch = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: e, queue: nil) { [weak self] _ in
            self?.q.async {
                guard let self, self.engine === e else { return }
                self.build()
                if self.running { do { try self.engine?.start() } catch { log("mic did not come back: \(error.localizedDescription)") } }
            }
        }
    }

    func start(_ to: @escaping ([Int16]) -> Void, failed: @escaping (String) -> Void) {
        q.async {
            let t = Date()
            self.lock.lock()
            self.sink = to
            self.lock.unlock()
            if self.engine == nil || self.device != Self.current() { self.build() }
            self.running = true
            do { try self.engine?.start() } catch {
                self.build()
                do { try self.engine?.start() } catch { return failed(error.localizedDescription) }
            }
            guard self.engine != nil else { return failed("no microphone") }
            log("mic open in \(seconds(since: t))s")
        }
    }

    /// Closes a blink later, so the last word is not cut.
    func stop(_ closed: @escaping () -> Void) {
        q.asyncAfter(deadline: .now() + 0.12) {
            self.running = false
            self.engine?.stop()
            self.lock.lock()
            self.sink = nil
            self.lock.unlock()
            closed()
            self.engine?.prepare()
        }
    }
}

// MARK: - Voice or room

/// Tells their voice from the place they are in. It looks at the last 10 seconds, so it knows a cafe after a moment,
/// and it does not care how big the pieces are that the microphone sends.
struct Room {
    static let frame = 320  // 0.02 s
    private var recent: [Float] = []  // loudness of the last frames, in dB
    private var rest: [Int16] = []
    private var run = 0
    private(set) var seen = 0  // samples looked at
    private(set) var lastVoice = 0  // where their voice was last heard
    private(set) var line: Float = -49  // above this it is voice

    mutating func hear(_ s: [Int16]) {
        rest += s
        var i = 0
        while i + Self.frame <= rest.count {
            let l = 20 * log10(loudness(rest[i..<i + Self.frame]) + 1e-6)
            i += Self.frame
            seen += Self.frame
            if l > -85 {  // a microphone that is still opening sends pure zeros, that says nothing about the room
                recent.append(l)
                if recent.count > 500 { recent.removeFirst() }
                if recent.count % 10 == 0 || recent.count < 50 { measure() }
            }
            run = l > line ? run + 1 : 0
            if run >= 3 { lastVoice = seen }  // a cup on a table is shorter than a word
        }
        rest.removeFirst(i)
    }

    private mutating func measure() {
        let s = recent.sorted()
        let low = s[s.count / 10], high = s[s.count * 95 / 100]
        // A third of the way from the room up to their voice. In a quiet room breathing stays below it.
        line = max(-49, min(low + 0.35 * (high - low), high - 6))
    }
}

// MARK: - Reading while they talk

/// SAYIT_LONG=12 and so on, only to try other numbers in a test.
func tune(_ k: String, _ d: Double) -> Double { ProcessInfo.processInfo.environment["SAYIT_" + k.uppercased()].flatMap(Double.init) ?? d }

/// What the ear heard, with the time of every word in seconds from the start of that sound.
struct Said {
    struct Word { let text: String, from: Double, to: Double }
    var text = ""
    var words: [Word]?

    static var ahead = tune("ahead", 3.0)  // a word is safe once this much more was heard after it

    /// Where the talk may be cut: the index of the first word that has to wait. At a pause, after a sentence if there is one.
    /// The end of a sound is never safe. They stop after "like" to think, and the ear makes up an ending for the sentence.
    static func safe(_ w: [Word], length: Double) -> Int? {
        var best: (score: Double, at: Int)?
        for i in w.indices.dropFirst() where w[i - 1].to >= 3 && w[i].from <= length - ahead {
            let gap = max(0, w[i].from - w[i - 1].to)
            let stop = w[i - 1].text.last.map { ".؟!?".contains($0) } == true
            let score = min(gap, 0.8) + (stop ? 0.3 : 0) + 0.03 * w[i].from
            if gap >= 0.1 || length > 20, score > best?.score ?? 0 { best = (score, i) }
        }
        return best?.at
    }
}

/// While they talk, the last stretch goes to the ear again and again: at every pause, and at least every 5 seconds.
/// Words become final only when 3 more seconds were heard after them. When they finish, the text is mostly there.
final class Live {
    private let hear: ([Int16], Int, URL, Bool) throws -> Said
    /// The same sound in a file that grows, for the ear to follow. Gone with this talk.
    let raw = FileManager.default.temporaryDirectory.appendingPathComponent("sayit-\(UUID().uuidString).raw")
    private let file: FileHandle?
    private let q = DispatchQueue(label: "sayit.live", qos: .userInitiated)
    private let lock = NSLock()
    private var pcm: [Int16] = []
    private var from = 0  // everything before this is already final text
    private var parts: [String] = []
    private var guess: (end: Int, text: String)?
    private var read = 0  // how far the ear has been
    private var room = Room()
    private var busy = false
    private var over = false
    private var last: Date?
    /// When sound last came in.
    var lastSound: Date? { lock.lock(); defer { lock.unlock() }; return last }
    private(set) var ahead = false  // the text was ready before they clicked
    /// Told about every part of a long talk as soon as its words are final.
    var settled: ((String) -> Void)?
    /// All the parts, once the talk is over.
    private(set) var all: [String] = []

    private let pause = Int(0.3 * 16000), long = Int(tune("long", 10) * 16000), often = Int(tune("often", 5) * 16000), most = 28 * 16000

    /// hear: a part of the talk, where it starts, the recording it is from, and whether it is the end.
    init(hear: @escaping ([Int16], Int, URL, Bool) throws -> Said) {
        self.hear = hear
        FileManager.default.createFile(atPath: raw.path, contents: nil, attributes: [.posixPermissions: 0o600])
        file = try? FileHandle(forWritingTo: raw)
    }

    deinit {
        try? file?.close()
        try? FileManager.default.removeItem(at: raw)
    }

    /// Returns how loud this bit was, for the bars.
    @discardableResult
    func feed(_ s: [Int16]) -> Float {
        let l = loudness(s[...])
        try? file?.write(contentsOf: s.withUnsafeBytes { Data($0) })
        lock.lock()
        pcm += s
        last = Date()
        room.hear(s)
        let end = pcm.count, voice = room.lastVoice
        let paused = end - voice >= pause && (guess == nil || guess!.end < voice)
        let due = !busy && !over && voice > from && (paused || end - max(read, from) >= often)
        if due { busy = true }
        let a = from
        let cut = due ? Array(pcm[a..<end]) : []
        lock.unlock()
        if due { q.async { self.look(cut, a, end) } }
        return l
    }

    private func look(_ cut: [Int16], _ start: Int, _ end: Int) {
        let t = try? hear(cut, start, raw, false)
        lock.lock()
        busy = false
        read = end
        var new: String?
        if let t {
            if cut.count >= long, let w = t.words, let k = Said.safe(w, length: Double(cut.count) / 16000) {
                new = w[..<k].map(\.text).joined(separator: " ")
                // Right after the last word, so a small first word like "ما" is not lost.
                from = start + Int((w[k - 1].to + min(tune("lead", 0.12), max(0, w[k].from - w[k - 1].to) / 2)) * 16000)
                guess = (end, w[k...].map(\.text).joined(separator: " "))
            } else if cut.count >= most {  // no word times: better a cut in a bad place than a talk that grows without end
                new = t.text
                from = end
                guess = nil
            } else { guess = (end, t.text) }
        }
        if let n = new {
            new = Words.still(n, first: parts.isEmpty)
            parts.append(new!)
        }
        lock.unlock()
        if let new, !new.isEmpty { settled?(new) }
    }

    func finish() throws -> String {
        lock.lock()
        over = true
        lock.unlock()
        q.sync {}  // a reading that already started is worth waiting for
        lock.lock()
        let rest = Array(pcm[from...]), start = from, first = parts.isEmpty
        var tail: String?
        if let g = guess {
            // Only trust it if nothing at all was said after that pause, not even quietly.
            let after = pcm[g.end...]
            var loud: Float = 0
            var i = after.startIndex
            while i < after.endIndex { let j = min(i + 640, after.endIndex); loud = max(loud, loudness(after[i..<j])); i = j }
            if room.lastVoice <= g.end, 20 * log10(loud + 1e-6) < max(-52, room.line) { tail = g.text }
        } else if room.lastVoice <= from, !parts.isEmpty { tail = "" }
        let done = parts
        lock.unlock()
        ahead = tail != nil
        all = done.filter { !$0.isEmpty }
        do {
            let end = Words.still(try tail ?? hear(rest, start, raw, true).text, first: first)
            if !end.isEmpty { all.append(end) }
        } catch let e as NoWords {
            if all.isEmpty { throw e }
            log("no words in the last \(Double(rest.count / 1600) / 10)s, the rest is written")
        }
        return all.joined(separator: " ")
    }

    /// For tests: waits until a reading that started is over.
    func settle() { q.sync {} }

    var sound: Data {
        lock.lock()
        defer { lock.unlock() }
        return pcm.withUnsafeBytes { Data($0) }
    }
}

func wav(_ pcm: Data) -> Data {
    var d = Data()
    func s(_ x: String) { d.append(Data(x.utf8)) }
    func u32(_ x: Int) { withUnsafeBytes(of: UInt32(x).littleEndian) { d.append(contentsOf: $0) } }
    func u16(_ x: Int) { withUnsafeBytes(of: UInt16(x).littleEndian) { d.append(contentsOf: $0) } }
    s("RIFF"); u32(36 + pcm.count); s("WAVEfmt "); u32(16); u16(1); u16(1); u32(16000); u32(32000); u16(2); u16(16)
    s("data"); u32(pcm.count)
    d.append(pcm)
    return d
}
