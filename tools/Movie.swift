// The first run as a video, played by a made-up person. Not part of the app: tools/movie.sh adds it only for this.
// The real screens in one hidden window, with a hand that is drawn. The sound is laid under it afterwards, from the moments the app would have played it.
import AVFoundation
import AppKit
import ScreenCaptureKit
import SwiftUI

private let wide: CGFloat = 1440, high: CGFloat = 810, box = CGRect(x: 180, y: 45, width: 1080, height: 720)

private final class Play: ObservableObject {
    @Published var hand = CGPoint(x: 1000, y: 860)
    @Published var pressed = false
    @Published var night = false
    @Published var morning = false
    @Published var name = false
    @Published var dark = false
    @Published var lights = false
}
/// Around the window: a morning before the film, the same lake at night during it, and morning again at the end.
private struct Wall: View {
    @ObservedObject var p: Play
    private static func sky(_ m: Mood, soft: Bool = false) -> NSImage {
        guard let c = Sky.shared.still(m, time: 20, 720, 405) else { return NSImage() }
        let size = NSSize(width: 720, height: 405), i = CIImage(cgImage: c)
        guard soft, let b = CIContext().createCGImage(i.clampedToExtent().applyingGaussianBlur(sigma: 26), from: i.extent) else { return NSImage(cgImage: c, size: size) }
        return NSImage(cgImage: b, size: size)
    }
    private let day = sky(Mood(dawn: 1, sun: 1, line: 0.4, depth: 3)), soft = sky(Mood(dawn: 1, sun: 1, line: 0.4, depth: 3), soft: true), dusk = sky(Mood(dawn: 0.05, line: 0.2, depth: 3), soft: true)
    var body: some View {
        ZStack {
            Image(nsImage: p.night ? soft : day).resizable()
            if p.night { Image(nsImage: dusk).resizable().overlay(Color.black.opacity(0.35)).opacity(p.morning ? 0 : 1).animation(.easeInOut(duration: 2.4), value: p.morning) }
        }
        .frame(width: wide, height: high).clipped()
    }
}
private struct Over: View {
    @ObservedObject var p: Play
    /// The last picture is painted once, before the recording.
    static let last: NSImage = {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("sayit-last-\(getpid()).png")
        png(Frame(t: Reel.answer + 3.2, still: true), NSSize(width: wide, height: high), u.path)
        defer { try? FileManager.default.removeItem(at: u) }
        return (try? Data(contentsOf: u)).flatMap { NSImage(data: $0) } ?? NSImage()
    }()
    var body: some View {
        ZStack(alignment: .topLeading) {
            // A heartbeat: a window that hardly shows is drawn only 15 times a second, unless something in it moves every time.
            TimelineView(.animation) { c in Rectangle().fill(Color.white.opacity(0.004 + 0.004 * abs(sin(c.date.timeIntervalSinceReferenceDate * 40)))).frame(width: 3, height: 3) }
            HStack(spacing: 8) { ForEach([0xFF5F57, 0xFEBC2E, 0x28C840], id: \.self) { h in Circle().fill(Color(red: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255)).frame(width: 12, height: 12) } }
                .offset(x: box.minX + 14, y: box.minY + 13).opacity(p.lights ? 1 : 0).animation(.easeOut(duration: 0.4), value: p.lights)
            Image(nsImage: NSCursor.arrow.image).resizable().interpolation(.high).frame(width: 24, height: 32).scaleEffect(p.pressed ? 0.86 : 1, anchor: .topLeading)
                .shadow(color: .black.opacity(0.35), radius: 3, y: 2).offset(x: p.hand.x - 5, y: p.hand.y - 4)
            Image(nsImage: Self.last).resizable().frame(width: wide, height: high).opacity(p.name ? 1 : 0).animation(.easeInOut(duration: 1.1), value: p.name)
            Color.black.opacity(p.dark ? 1 : 0).animation(.easeInOut(duration: 0.9), value: p.dark)
        }
        .frame(width: wide, height: high, alignment: .topLeading)
    }
}
private final class Glass<V: View>: NSHostingView<V> { override func hitTest(_ p: NSPoint) -> NSView? { nil } }
private final class Free: NSWindow {
    override func constrainFrameRect(_ r: NSRect, to s: NSScreen?) -> NSRect { r }  // it may stand outside the screen
    override var canBecomeKey: Bool { false }
}

/// Writes what the window shows, with the time of every picture.
private final class Recorder: NSObject, SCStreamOutput, SCStreamDelegate {
    private let writer: AVAssetWriter, input: AVAssetWriterInput
    private var stream: SCStream?
    private(set) var start: CMTime?, count = 0, late = 0, idle = 0, calls = 0, last = 0.0, gaps: [(Double, Double)] = []
    init(_ to: URL) throws {
        try? FileManager.default.removeItem(at: to)
        writer = try AVAssetWriter(outputURL: to, fileType: .mov)
        input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.hevc, AVVideoWidthKey: 1920, AVVideoHeightKey: 1080,
                                                                      AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 45_000_000, AVVideoExpectedSourceFrameRateKey: 60]])
        input.expectsMediaDataInRealTime = true
        writer.add(input)
        super.init()
    }
    func begin(_ window: Int) async throws {
        let all = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        guard let w = all.windows.first(where: { $0.windowID == CGWindowID(window) }) else { throw Trouble("the window is not in the list") }
        let c = SCStreamConfiguration()
        c.width = 1920
        c.height = 1080
        c.minimumFrameInterval = CMTime(value: 1, timescale: 60)
        c.showsCursor = false
        c.queueDepth = 8
        c.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        c.ignoreShadowsSingleWindow = true
        let s = SCStream(filter: SCContentFilter(desktopIndependentWindow: w), configuration: c, delegate: self)
        try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: DispatchQueue(label: "movie"))
        writer.startWriting()
        try await s.startCapture()
        stream = s
    }
    func stream(_ s: SCStream, didOutputSampleBuffer b: CMSampleBuffer, of type: SCStreamOutputType) {
        calls += 1
        guard b.isValid, let a = (CMSampleBufferGetSampleAttachmentsArray(b, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]])?.first, (a[.status] as? Int) == SCFrameStatus.complete.rawValue else { idle += 1; return }
        let t = CMSampleBufferGetPresentationTimeStamp(b)
        if start == nil { start = t; writer.startSession(atSourceTime: t) }
        let s = CMTimeGetSeconds(t)
        if last > 0, s - last > 0.04 { gaps.append((s - last, last - CMTimeGetSeconds(start!))) }
        last = s
        if input.isReadyForMoreMediaData { input.append(b); count += 1 } else { late += 1 }
    }
    func stream(_ s: SCStream, didStopWithError e: Error) { print("stopped: \(e.localizedDescription)") }
    func end() async { try? await stream?.stopCapture(); input.markAsFinished(); await writer.finishWriting() }
}

func movie(_ to: String) {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .latencyCritical], reason: "recording")
    try? FileManager.default.createDirectory(atPath: to, withIntermediateDirectories: true)
    _ = Over.last
    let p = Play(), store = sampleStore("shorelight")
    store.name = "Sara"
    // A Mac that does not exist. Its chats take for ever to read, so the words can be handed in one by one here.
    let mac = FirstRun.Probe(brain: { _ in .ready }, chats: { Thread.sleep(forTimeInterval: 900); return [] }, mic: { nil }, access: { false }, other: { false }, name: { "Sara" })
    let since = Calendar.current.date(from: DateComponents(year: 2026, month: 9, day: 3)), f = FirstRun(store: store, probe: mac, start: false)
    let both: [Brain: FirstRun.Here] = [.claude: .ready, .chatgpt: .ready]
    f.set(.hello, brains: both, pick: .claude, counts: [(.claude, 3412, since), (.chatgpt, 208, since)])
    f.film = true

    // One window holds everything. Only its corner is on the screen: enough for the Mac to keep it moving, too little to be in their way.
    let screen = NSScreen.screens[0].frame
    let w = Free(contentRect: NSRect(x: screen.maxX - 3, y: screen.minY + 3 - high, width: wide, height: high), styleMask: .borderless, backing: .buffered, defer: false)
    w.isReleasedWhenClosed = false
    w.level = .floating
    w.backgroundColor = .black
    w.appearance = NSAppearance(named: .darkAqua)
    let root = NSView(frame: NSRect(x: 0, y: 0, width: wide, height: high))
    root.wantsLayer = true
    func put(_ v: NSView, _ r: NSRect) { v.frame = r; v.wantsLayer = true; root.addSubview(v) }
    put(Glass(rootView: Wall(p: p)), root.bounds)
    let shade = NSView()
    put(shade, box)
    shade.layer?.shadowPath = CGPath(roundedRect: CGRect(origin: .zero, size: box.size), cornerWidth: 14, cornerHeight: 14, transform: nil)
    shade.layer?.shadowOpacity = 0
    shade.layer?.shadowRadius = 38
    shade.layer?.shadowOffset = CGSize(width: 0, height: -20)
    shade.layer?.masksToBounds = false
    let real = NSHostingView(rootView: FirstRunView(f: f, store: store))
    put(real, box)
    real.layer?.cornerRadius = 14
    real.layer?.masksToBounds = true
    real.isHidden = true
    let ends = Film.Ends()
    w.contentView = root
    let over = Glass(rootView: Over(p: p))
    put(over, root.bounds)
    w.orderFrontRegardless()

    var sounds: [(Double, Tune.Piece, Float)] = [], zero = 0.0
    Tune.shared.told = { sounds.append((CACurrentMediaTime() - zero, $0, $1)) }
    let raw = URL(fileURLWithPath: "\(to)/raw.mov"), rec: Recorder
    do { rec = try Recorder(raw) } catch { return print("no recorder: \(error)") }

    func at(_ t: Double, _ go: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + t, execute: go) }
    func spot(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: box.minX + x, y: box.minY + y) }
    func move(_ t: Double, _ x: CGFloat, _ y: CGFloat, _ long: Double = 0.75) {
        at(t) {
            withAnimation(.timingCurve(0.45, 0.05, 0.25, 1, duration: long)) { p.hand = spot(x, y) }
            for i in 1...4 { at(long * Double(i) / 5) { Ripples.shared.pass(CGPoint(x: x / box.width, y: (y + 60 - 15 * CGFloat(i)) / box.height)) } }
            at(long) { Ripples.shared.pointer = CGPoint(x: x / box.width, y: y / box.height) }
        }
    }
    /// The hand goes down on that place. `real` sends the click to the app too, but only where it is safe.
    func press(_ t: Double, _ x: CGFloat, _ y: CGFloat, click: Bool = true, then: @escaping () -> Void = {}) {
        func mouse(_ k: NSEvent.EventType) {
            guard click, let e = NSEvent.mouseEvent(with: k, location: NSPoint(x: box.minX + x, y: high - (box.minY + y)), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { return }
            w.sendEvent(e)
        }
        at(t) { withAnimation(.easeOut(duration: 0.06)) { p.pressed = true }; mouse(.leftMouseDown); if !click { Tune.shared.wood(); Ripples.shared.press() } }
        at(t + 0.10) { withAnimation(.easeOut(duration: 0.12)) { p.pressed = false }; mouse(.leftMouseUp); then() }
    }
    func talk(_ t: Double, _ long: Double) {
        for i in 0..<Int(long * 30) { at(t + Double(i) / 30) { let x = Double(i) / 30; f.level = Float((0.24 + 0.42 * abs(sin(x * 7.1)) * abs(sin(x * 2.3 + 0.5))) * min(1, (long - x) * 3, x * 5)) } }
        at(t + long + 0.05) { f.level = 0 }
    }
    let main = CGPoint(x: 600, y: 646), e = Reel.end, z = e + Reel.fold   // z: the first step stands there
    func plan() {
        zero = CACurrentMediaTime()
        // 1. The film, over a quiet morning.
        let film = Film.Show(start: CACurrentMediaTime() + 0.9, stop: {}, ends: ends, plain: true), v = Glass(rootView: film)
        put(v, root.bounds)
        root.addSubview(over)
        let o = 0.9
        at(o) { Tune.shared.film() }
        at(o + 3) { p.night = true; real.isHidden = false; shade.layer?.shadowOpacity = 0.6 }
        at(o + e - 0.4) { f.wakes = true }
        at(o + e) { v.layer.map { Film.shrink($0, from: root.bounds, to: box) } }
        at(o + z) { f.film = false; p.lights = true; NSAnimationContext.runAnimationGroup({ $0.duration = 0.35; v.animator().alphaValue = 0 }) { v.removeFromSuperview() } }
        // 2. Hello.
        var t = o + z
        move(t + 5.6, main.x, main.y, 0.95)
        press(t + 7.0, main.x, main.y)
        // 3. Who writes.
        t += 7.1
        move(t + 1.6, 620, 560, 0.9)
        move(t + 3.0, main.x, main.y, 0.6)
        press(t + 4.0, main.x, main.y)
        // 4. The words come in.
        t += 4.1
        move(t + 1.8, 470, 480, 0.8)
        move(t + 3.0, main.x, main.y, 0.7)
        press(t + 4.0, main.x, main.y)
        for (i, x) in madeUp.enumerated() { at(t + 5.0 + 6.4 * pow(Double(i) / Double(madeUp.count), 0.82)) { f.shine(x) } }
        at(t + 8.2) { f.meet(someone) }
        at(t + 11.9) { f.set(.know, knowing: .done) }
        press(t + 14.2, main.x, main.y)
        // 5. Two permissions. These two are only shown: nothing is asked on this Mac.
        t += 14.3
        move(t + 2.4, 540, 468, 0.8)
        press(t + 3.6, 540, 468, click: false) { f.set(.hear, mic: true) }
        talk(t + 4.4, 2.0)
        move(t + 6.2, 540, 540, 0.6)
        press(t + 7.2, 540, 540, click: false) { f.set(.hear, mic: true, access: true) }
        move(t + 7.9, main.x, main.y, 0.7)
        press(t + 9.0, main.x, main.y)
        // 6. The key.
        t += 9.1
        at(t + 2.3) { f.tried(); Tune.shared.key() }
        at(t + 3.1) { f.tried(); Tune.shared.key() }
        press(t + 4.4, main.x, main.y)
        // 7. The first sentence, and the sun.
        t += 4.5
        move(t + 0.8, 900, 660, 1.1)
        at(t + 3.0) { f.starts() }
        talk(t + 3.1, 3.4)
        at(t + 6.6) { f.ends() }
        at(t + 7.7) {
            f.got("النهارده قفلت الديزاين بتاع صحارى فودز وبعته لرنا، وبكرة هنبدأ في الموبايل", "Today I finished the Sahara Foods design and sent it to Rana. Tomorrow we start on mobile.")
            Tune.shared.sunrise()
            p.morning = true
        }
        // 8. The name.
        at(t + 16.4) { p.name = true }
        at(t + 19.6) { p.dark = true }
        at(t + 20.8) { finish(t + 20.8) }
    }
    func finish(_ long: Double) {
        Task {
            await rec.end()
            let first = rec.start.map { CMTimeGetSeconds($0) } ?? zero
            let song = Score(long)
            var made: [Tune.Piece: Score] = [:]
            for (t, piece, loud) in sounds {
                let s = made[piece] ?? { switch piece {
                    case .film: .film(Reel.stars, strike: Reel.strike, long: Reel.end + 2.4)
                    case .star(let n): .star(n)
                    case .sunrise: .sunrise()
                    case .wood(let k): .wood(k)
                    case .key: .wood(1, deep: true)
                } }()
                made[piece] = s
                song.add(s, at: t + zero - first, loud)
            }
            song.finish(0.89, end: 1.0)
            if let b = song.buffer, let file = try? AVAudioFile(forWriting: URL(fileURLWithPath: "\(to)/sound.wav"), settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: Score.rate, AVNumberOfChannelsKey: 2, AVLinearPCMBitDepthKey: 16]) { try? file.write(from: b) }
            print("came \(rec.calls), empty \(rec.idle), not written \(rec.late), stops in what came: \(rec.gaps.count), longest \(rec.gaps.map(\.0).max() ?? 0)")
            print("\(rec.count) pictures in \(Int(long))s, \(sounds.count) sounds")
            ProcessInfo.processInfo.endActivity(awake)
            exit(0)
        }
    }
    // Everything that is made once is made before the first picture.
    for h in Heads.film { _ = h.drawn(heavy: 112.5, light: 103.5) }
    _ = Heads.title.drawn(heavy: 236 * 1.125, light: 112.5)
    _ = Frame.water(Reel.end - 1, CGSize(width: 100, height: 100))
    at(1.2) { Task { do { try await rec.begin(w.windowNumber); await MainActor.run { at(0.3) { plan() } } } catch { print("no recording: \(error.localizedDescription)"); exit(1) } } }
    app.run()
}
