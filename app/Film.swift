// The opening. Night falls over whatever is on their screen, somebody wants to say something, and the water answers in English.
// It plays once, and one click or key ends it. Then the night folds itself into the window.
import AppKit
import SwiftUI

/// What happens when. The music is written from the same numbers.
enum Reel {
    static let fall = 1.7, first = 1.9, each = 1.62, strike = first + each * 4 + 1.35, answer = strike + 0.75, end = strike + 4.9, fold = 1.05
    /// How far the night has come down.
    static func night(_ t: Double) -> Float { let x = min(1, max(0, t / fall)); return Float(x * x * (3 - 2 * x)) }
    static func begins(_ i: Int) -> Double { first + each * Double(i) }
    /// The title is written first. Its star comes down last, exactly on the strike.
    static let wait = 1.18, title = strike - wait
    static func drawn(_ l: Lines) -> Lines.Drawn { l.drawn(heavy: 100, light: 100) }
    static var stars: [Double] { Heads.film.enumerated().flatMap { i, l in Written.lands(drawn(l)).map { begins(i) + $0 } } }
}

/// One picture of the film, at this second.
struct Frame: View {
    let t: Double
    /// Drawn without the moving sky, for pictures.
    var still = false
    private let cream = Color(red: 1, green: 0.955, blue: 0.885), warm = Color(red: 1, green: 0.80, blue: 0.56)

    static let mood = Mood(dawn: 0.02, line: 0.85)
    /// The line moves while somebody speaks, and once more, hard, when the word lands.
    static func voice(_ t: Double) -> Float {
        for i in 0..<4 { let x = t - Reel.begins(i) - 0.05; if x > 0, x < 1.0 { return Float(sin(x * .pi) * (0.16 + 0.20 * abs(sin(x * 9.1)) * abs(cos(x * 3.7)))) } }
        let x = t - Reel.strike
        return x > 0 ? Float(0.95 * exp(-x * 1.5) * (0.7 + 0.3 * abs(cos(x * 6)))) : 0
    }
    private static let english = Sky.shared.word("Sayit", .medium)
    static func water(_ t: Double, _ z: CGSize) -> Reflected? {
        guard t > Reel.answer - 0.1, z.height > 0, let (texture, wide) = english else { return nil }
        let tall = 0.165, w = tall * wide * z.height / z.width, top = 0.40 - 0.085
        let x = t - Reel.answer, out = max(0, 1 - max(0, t - Reel.end + 0.45) / 0.45)
        return Reflected(texture: texture, box: [Float(0.5 - w / 2), Float(top - tall), Float(0.5 + w / 2), Float(top)], bright: Float(min(1, max(0, x / 0.9)) * out), calm: Float(1 - exp(-max(0, x) * 1.35)))
    }

    var body: some View {
        GeometryReader { g in
            let u = min(g.size.width / 1080, g.size.height / 720), line = g.size.height * 0.60
            ZStack {
                if still, let c = Sky.shared.still({ var m = Self.mood; m.voice = Self.voice(t); return m }(), word: Self.water(t, g.size), Int(g.size.width), Int(g.size.height)) { Image(decorative: c, scale: 1).resizable() }
                ForEach(0..<4, id: \.self) { i in
                    let x = t - Reel.begins(i), out = max(0, x - Reel.each + 0.34) / 0.34
                    if x > 0, out < 1 {
                        let d = Heads.film[i].drawn(heavy: 100 * u, light: 92 * u)
                        Written(d: d, t: x, ink: cream, star: warm, at: CGPoint(x: (g.size.width + d.size.width) / 2, y: line - 96 * u - 14 * u * out)).opacity(1 - out).blur(radius: 7 * out)
                    }
                }
                let d = Heads.title.drawn(heavy: 236 * u, light: 100 * u), x = t - Reel.title, out = max(0, t - Reel.end + 0.45) / 0.45
                if x > 0, out < 1 {
                    Written(d: d, t: x, ink: cream, star: warm, at: CGPoint(x: (g.size.width + d.size.width) / 2, y: line - 124 * u), last: Reel.wait).opacity(1 - out).blur(radius: 9 * out)
                }
            }
        }
    }
}

/// The film on the whole screen, on top of everything, for thirteen seconds.
final class Film: NSObject {
    private final class Screen: NSWindow {
        var stop: () -> Void = {}
        override var canBecomeKey: Bool { true }
        /// Only Escape. They were typing somewhere else when it opened, and the next letter had ended the film before they saw it.
        override func keyDown(with e: NSEvent) { if e.keyCode == 53 { stop() } }
    }
    final class Ends: ObservableObject { @Published var now = false }
    struct Show: View {
        let start: Double, stop: () -> Void
        @ObservedObject var ends: Ends
        var plain = false  // without the two small buttons, for the video
        @State private var muted = Tune.shared.muted
        @State private var shown = false
        var body: some View {
            ZStack {
                GeometryReader { g in SkyView(mood: Frame.mood, voice: { Frame.voice(CACurrentMediaTime() - start) }, word: { Frame.water(CACurrentMediaTime() - start, g.size) }, fall: { Reel.night(CACurrentMediaTime() - start) }) }
                TimelineView(.animation) { _ in Frame(t: CACurrentMediaTime() - start) }
                VStack {
                    Spacer()
                    HStack(spacing: 18) {
                        Spacer()
                        Button { muted.toggle(); Tune.shared.muted = muted } label: { Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill") }.help(muted ? "Sound on" : "Sound off").accessibilityLabel(muted ? "Sound on" : "Sound off")
                        Button("Skip") { stop() }
                    }
                    .buttonStyle(.plain).font(.our(.sansMedium, 14)).foregroundStyle(Color(red: 1, green: 0.955, blue: 0.885).opacity(0.55)).padding(34)
                    .opacity(ends.now || !shown || plain ? 0 : 1).animation(.easeOut(duration: 0.3), value: ends.now).animation(.easeIn(duration: 0.8), value: shown)
                }
            }
            .ignoresSafeArea().environment(\.colorScheme, .dark).onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) { shown = true } }
        }
    }

    private var screen: Screen?
    private var folding = false, quiet = false
    private let ends = Ends()
    private var began = Date()
    private var behind: () -> NSWindow? = { nil }
    private var done: () -> Void = {}, wake: () -> Void = {}
    private var away: NSObjectProtocol?

    /// `behind` opens the real window under the film. `done` comes when the night has gone into it.
    /// `small` is only for `--film`: the same film in a corner, without a sound and without taking the keyboard.
    func play(small: NSRect? = nil, behind: @escaping () -> NSWindow?, wake: @escaping () -> Void = {}, done: @escaping () -> Void) {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main, Sky.shared.works else { _ = behind(); return done() }
        (self.behind, self.wake, self.done) = (behind, wake, done)
        // Everything that is made once is made now, before the first picture: the shapes of the letters, the word in the water, the paint.
        let u = min((small ?? screen.frame).width / 1080, (small ?? screen.frame).height / 720)
        for h in Heads.film { _ = h.drawn(heavy: 100 * u, light: 92 * u) }
        _ = Heads.title.drawn(heavy: 236 * u, light: 100 * u)
        _ = Frame.water(Reel.end - 1, CGSize(width: 100, height: 100))
        _ = Sky.shared.still(Frame.mood, 64, 40)
        let frame = small ?? screen.frame
        let w = Screen(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        w.level = small == nil ? .screenSaver : .floating
        w.isOpaque = false
        w.backgroundColor = .clear
        w.isReleasedWhenClosed = false
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        w.stop = { [weak self] in self?.fold("skipped") }
        let root = NSView(frame: NSRect(origin: .zero, size: frame.size))
        root.wantsLayer = true
        let v = NSHostingView(rootView: Show(start: CACurrentMediaTime(), stop: { [weak self] in self?.fold("skipped") }, ends: ends))
        v.frame = root.bounds
        v.wantsLayer = true
        root.addSubview(v)
        w.contentView = root
        self.screen = w
        quiet = small != nil
        front(w)
        if !quiet { NSCursor.setHiddenUntilMouseMoves(true); Tune.shared.film() }
        after(Reel.fall + 0.3) { f in _ = f.behind(); if let w = f.screen { f.front(w) } }
        after(Reel.end - 0.4) { $0.wake() }
        after(Reel.end) { $0.fold("seen to the end") }
        after(Reel.end + 4) { $0.close() }  // whatever happens, their screen comes back
        if !quiet { away = NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in if let self, Date().timeIntervalSince(self.began) > 3 { self.fold("they went to another app") } } }
        began = Date()
        Pace.shared.begin()
        log("the film begins")
    }
    private func front(_ w: NSWindow) {
        if quiet { return w.orderFrontRegardless() }
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }
    private func after(_ s: Double, _ go: @escaping (Film) -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + s) { [weak self] in if let self, self.screen != nil { go(self) } } }

    /// The movement of it: from the whole screen to that place, with round corners at the end.
    static func shrink(_ v: CALayer, from full: CGRect, to: CGRect) {
        let sx = to.width / full.width, sy = to.height / full.height
        v.masksToBounds = true
        let end = CATransform3DConcat(CATransform3DMakeScale(sx, sy, 1), CATransform3DMakeTranslation(to.minX + v.anchorPoint.x * (to.width - full.width) , to.minY + v.anchorPoint.y * (to.height - full.height), 0))
        let g = CAAnimationGroup(), move = CABasicAnimation(keyPath: "transform"), corner = CABasicAnimation(keyPath: "cornerRadius")
        move.fromValue = CATransform3DIdentity
        move.toValue = end
        corner.fromValue = 0
        corner.toValue = 16 / min(sx, sy)
        g.animations = [move, corner]
        g.duration = Reel.fold
        g.timingFunction = CAMediaTimingFunction(controlPoints: 0.62, 0, 0.16, 1)
        g.fillMode = .forwards
        g.isRemovedOnCompletion = false
        v.add(g, forKey: "fold")
    }
    /// The whole night goes into the window. Both show the same sky at the same moment, so nobody sees where one becomes the other.
    private func fold(_ why: String) {
        guard !folding, let w = screen, let root = w.contentView, let v = root.subviews.first?.layer, let real = behind() else { return }
        folding = true
        log("the film ends after \(seconds(since: began))s: \(why). \(Pace.shared.end())")
        if Date().timeIntervalSince(began) < Reel.end - 0.5 { Tune.shared.fade() }
        ends.now = true
        wake()
        front(w)
        w.ignoresMouseEvents = true
        let to = real.contentRect(forFrameRect: real.frame).offsetBy(dx: -w.frame.minX, dy: -w.frame.minY), full = root.bounds
        Self.shrink(v, from: full, to: to)
        DispatchQueue.main.asyncAfter(deadline: .now() + Reel.fold) { [weak self] in
            if self?.quiet == false { real.makeKeyAndOrderFront(nil) }
            self?.done()
            self?.done = {}
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.35; w.animator().alphaValue = 0 }) { self?.close() }
        }
    }
    private func close() {
        if let away { NotificationCenter.default.removeObserver(away) }
        away = nil
        guard let w = screen else { return }
        screen = nil
        w.orderOut(nil)
        w.contentView = nil
        done()
        done = {}
    }
}
