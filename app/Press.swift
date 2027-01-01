// What can be pressed in the first run.
// The big key translates: your Arabic stands on it, the English under it. Press it, and the Arabic goes down through the middle and comes out as English.
// That is the whole app in one key. The idea and its measures are from a design session with ChatGPT Astra, 31 December 2026.
import AppKit
import SwiftUI

private func rgb(_ h: UInt32) -> Color { Color(red: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255) }
private let ivory = rgb(0xFFF3DE), under = rgb(0xC8B292), ink = rgb(0x201921), dusk = rgb(0x302B38), duskUnder = rgb(0x1C1923), duskLine = rgb(0x817783), bone = rgb(0xF7EBD8)

// MARK: - Its words

/// What a person would say, and what the Mac understands by it. They are not a translation of each other word by word, and that is the point.
struct Spoken: Equatable {
    let arabic: String, english: String
    static let begin = Spoken(arabic: "يلا", english: "Begin"), fine = Spoken(arabic: "تمام", english: "Go on"), open = Spoken(arabic: "افتح قولها", english: "Open Sayit")
    static let read = Spoken(arabic: "اقراهم", english: "Read them"), file = Spoken(arabic: "هات الملف", english: "Choose the file"), enough = Spoken(arabic: "خلاص", english: "Stop waiting")
    static func ask(_ b: Brain) -> Spoken { Spoken(arabic: "اسأله", english: "Ask \(b.name)") }
    static func goOn(_ d: Know.Dialect) -> Spoken {
        let a = switch d { case .egyptian, .gulf, .iraqi: "نكمّل"; case .levantine: "منكمّل"; case .sudanese: "نواصل"; case .maghrebi: "نكملو" }
        return Spoken(arabic: a, english: "Go on")
    }
    static func me(_ d: Know.Dialect) -> Spoken {
        let a = switch d { case .egyptian: "أيوه، ده أنا"; case .gulf, .iraqi: "إي، هذا أنا"; case .levantine: "إي، هاد أنا"; case .sudanese: "أيوه، دا أنا"; case .maghrebi: "إيه، هادا أنا" }
        return Spoken(arabic: a, english: "That's me")
    }
    static func nice(_ d: Know.Dialect) -> Spoken {
        let a = switch d { case .egyptian: "كده حلو"; case .gulf: "كذا حلو"; case .levantine: "هيك منيح"; case .iraqi: "هيج زين"; case .sudanese: "كده كويس"; case .maghrebi: "هكا مزيان" }
        return Spoken(arabic: a, english: "Go on")
    }
    static func later(_ d: Know.Dialect) -> Spoken { Spoken(arabic: d == .maghrebi ? "من بعد" : "بعدين", english: "Skip") }
    static func another(_ d: Know.Dialect) -> Spoken {
        let a = switch d { case .egyptian, .sudanese: "زرار تاني"; case .gulf, .iraqi: "زر ثاني"; case .levantine: "زر تاني"; case .maghrebi: "زر آخر" }
        return Spoken(arabic: a, english: "Another key")
    }
    static var all: [Spoken] {
        [begin, fine, open, read, file, enough, ask(.claude)] + Know.Dialect.allCases.flatMap { [goOn($0), me($0), nice($0), later($0), another($0)] }
    }
}

/// A word as the shape of its ink, so it stands in the true middle and not where the font thinks the middle is.
struct Stamp: Shape {
    let s: String, letter: Letter, size: CGFloat
    /// English words share one line to stand on. Only the Arabic is put in the middle by its ink.
    var line = false
    private static var made: [String: Path] = [:]
    static func ink(_ s: String, _ l: Letter, _ size: CGFloat) -> Path {
        let k = "\(s) \(l.rawValue) \(size)"
        if let p = made[k] { return p }
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: l.ct(size)]))
        var all = Path()
        for r in CTLineGetGlyphRuns(line) as! [CTRun] {
            let f = (CTRunGetAttributes(r) as NSDictionary)[kCTFontAttributeName] as! CTFont, n = CTRunGetGlyphCount(r)
            var g = [CGGlyph](repeating: 0, count: n), p = [CGPoint](repeating: .zero, count: n)
            CTRunGetGlyphs(r, CFRange(), &g)
            CTRunGetPositions(r, CFRange(), &p)
            for i in 0..<n { if let q = CTFontCreatePathForGlyph(f, g[i], nil) { all.addPath(Path(q).applying(.init(a: 1, b: 0, c: 0, d: -1, tx: p[i].x, ty: -p[i].y))) } }
        }
        let b = all.boundingRect
        all = all.applying(.init(translationX: -b.midX, y: -b.midY))
        made[k] = all
        return all
    }
    func path(in r: CGRect) -> Path {
        let p = Self.ink(s, letter, size)
        guard line else { return p.applying(.init(translationX: r.midX, y: r.midY)) }
        // The capital letters are in the middle, whatever hangs below them.
        let top = CTFontGetCapHeight(letter.ct(size))
        return p.applying(.init(translationX: r.midX, y: r.midY + top / 2 - Self.foot(s, letter, size)))
    }
    /// From the middle of the ink down to the line the word stands on.
    private static func foot(_ s: String, _ l: Letter, _ size: CGFloat) -> CGFloat {
        let b = CTLineGetBoundsWithOptions(CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: l.ct(size)])), .useGlyphPathBounds)
        return b.midY
    }
}

// MARK: - The big key

/// The face of a key: a soft corner, and two small cuts at the sides where the Arabic turns into English.
private struct Cut: Shape {
    var r: CGFloat, at: CGFloat, deep: CGFloat
    func path(in z: CGRect) -> Path {
        var p = Path(roundedRect: z, cornerRadius: r, style: .continuous)
        guard deep > 0 else { return p }
        var v = Path()
        for (x, d) in [(z.minX, deep), (z.maxX, -deep)] {
            v.move(to: CGPoint(x: x - d * 0.4, y: z.minY + at - deep * 0.9))
            v.addLine(to: CGPoint(x: x + d, y: z.minY + at))
            v.addLine(to: CGPoint(x: x - d * 0.4, y: z.minY + at + deep * 0.9))
            v.closeSubpath()
        }
        p = p.subtracting(v)
        return p
    }
}

struct Key: View {
    let said: Spoken
    var main = true, on = true, busy = false
    let go: () -> Void
    @Environment(\.still) private var still
    @Environment(\.unit) private var unit

    /// What stands on it now, and what comes after it. A new word waits until the old one is through.
    private struct Look: Equatable { var said: Spoken, on: Bool, busy: Bool }
    private var now: Look { Look(said: said, on: on, busy: busy) }
    @State private var shown: Look?
    @State private var next: Look?
    @State private var held = false       // the finger is on it
    @State private var over = false
    @State private var down: CGFloat = 0  // how deep it is pressed
    @State private var through: CGFloat = 0  // the Arabic: 0 stands on top, 1 is through
    @State private var up: CGFloat = 0    // the English: 0 stands below, 1 is in the middle
    @State private var sign = 1.0         // the Return sign
    @State private var fresh = 1.0
    @State private var printing = false
    /// For pictures of the middle of it.
    var part: CGFloat?

    private var u: CGFloat { max(1, unit) }
    private static func print(_ t: Double) -> Animation { .timingCurve(0.22, 0.61, 0.36, 1, duration: t) }
    private static func settle(_ t: Double) -> Animation { .timingCurve(0.33, 0, 0.20, 1, duration: t) }

    var body: some View {
        let w = shown ?? now
        Button(action: fire) { face(w) }
            .buttonStyle(Raw(held: $held))
            .disabled(!on)
            .onHover { over = $0 && on }
            .onChange(of: held) { _, d in
                guard on, !printing else { return }
                withAnimation(d ? .timingCurve(0.40, 0, 0.75, 0.40, duration: 0.07) : Self.settle(0.10)) { down = d ? 1 : 0 }
                if d { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
            }
            .onChange(of: now, initial: true) { was, n in
                next = n
                guard !printing else { return }
                if shown == nil || shown?.said == n.said { withAnimation(Self.settle(0.20)) { shown = n } } else { change() }
            }
            .accessibilityLabel("\(said.english), \(said.arabic)")
    }

    private func face(_ l: Look) -> some View {
        let w = l.said, on = l.on, busy = l.busy
        let wide = (main ? 236 : 116) * u, tall = 67 * u, edge = (on ? main ? 3.0 : 2.0 : 1.0) * u, mid = 36 * u
        let lift = over && on && !printing && !held ? -1.0 * u : 0, deep = (main ? 2.5 : 1.5) * u * down
        let color = !on ? rgb(0x403B48) : main ? ivory : dusk, letters = !on ? rgb(0xD2CBD2) : main ? ink : bone
        let a = part ?? through, e = part ?? up
        return ZStack(alignment: .top) {
            // What it stands on. It does not move, so the travel can be seen.
            RoundedRectangle(cornerRadius: 12 * u, style: .continuous).fill(!on ? rgb(0x2C2933) : main ? under : duskUnder)
                .frame(width: wide, height: tall).offset(y: edge).shadow(color: .black.opacity(on ? 0.30 - 0.16 * down : 0), radius: 6 * u, y: 4 * u)
            ZStack {
                Cut(r: 12 * u, at: mid, deep: 3.4 * u).fill(color)
                Cut(r: 12 * u, at: mid, deep: 3.4 * u).stroke(!on ? .clear : main ? rgb(0x30252A).opacity(0.55) : duskLine.opacity(0.8), lineWidth: main ? 0.75 : 1)
                // The Arabic goes behind the middle. It does not fade and it does not shrink: it goes through.
                Stamp(s: w.arabic, letter: .black, size: fit(w.arabic, main ? 25 : 20.5, main ? 176 : 92)).fill(letters).frame(width: wide, height: 1)
                    .position(x: wide / 2, y: (20 + 31 * a) * u).frame(width: wide, height: mid, alignment: .top).clipped().frame(width: wide, height: tall, alignment: .top)
                Stamp(s: w.english, letter: .sansBold, size: (main ? 14 : 12.5) * u, line: true).fill(letters).opacity(fresh).frame(width: wide, height: 1)
                    .position(x: wide / 2, y: (50 - 16 * e) * u)
                if main && on {
                    if busy { Waiting(color: letters.opacity(0.75), u: u).position(x: 208 * u, y: 50 * u) }
                    else { Image(systemName: "return").font(.system(size: 11.5 * u, weight: .semibold)).foregroundStyle(rgb(0x766554)).opacity(part.map { 1 - Double($0) } ?? sign).position(x: 211 * u, y: 50 * u) }
                }
            }
            .frame(width: wide, height: tall).offset(y: lift + deep)
        }
        .frame(width: wide, height: 70 * u, alignment: .top).contentShape(RoundedRectangle(cornerRadius: 12 * u, style: .continuous))
        .animation(.timingCurve(0.20, 0.75, 0.25, 1, duration: 0.11), value: over)
    }
    /// Every word keeps its room: 25 points high and as wide as the key allows. What is bigger gets smaller, and nothing is ever cut.
    static let high: CGFloat = 25.5
    static func fit(_ s: String, _ size: CGFloat, _ room: CGFloat) -> CGFloat {
        let b = Stamp.ink(s, .black, size).boundingRect
        return size * min(1, room / b.width, high / b.height)
    }
    private func fit(_ s: String, _ size: CGFloat, _ room: CGFloat) -> CGFloat { Self.fit(s, size, room) * u }

    /// The step goes on at once. The key takes its third of a second beside it.
    private func fire() {
        guard on, !printing else { return }
        // From here on the key shows what was pressed, even when the step behind it has already changed.
        shown = now
        printing = true
        Ripples.shared.press()
        if main { Tune.shared.wood() }
        go()
        guard still == nil, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { printing = false; return }
        func at(_ t: Double, _ f: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + t, execute: f) }
        let k = main ? 1.0 : 0.84
        withAnimation(.timingCurve(0.40, 0, 0.75, 0.40, duration: 0.05)) { down = 1 }
        withAnimation(Self.print(0.155 * k)) { through = 1 }
        at(0.055 * k) { withAnimation(Self.print(0.145 * k)) { up = 1 }; withAnimation(.linear(duration: 0.07)) { sign = 0 } }
        at(0.155 * k) { withAnimation(Self.settle(0.07)) { down = 0 } }
        at(0.42) { printing = false; change() }
    }
    /// The next word comes up out of the middle, and the English sinks to its place under it.
    private func change() {
        withAnimation(.linear(duration: 0.05)) { fresh = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            withAnimation(Self.settle(0.20)) { shown = next }
            through = 1
            withAnimation(.linear(duration: 0.09)) { fresh = 1 }
            withAnimation(Self.settle(0.18)) { up = 0 }
            withAnimation(Self.settle(0.23)) { through = 0; sign = 1 }
        }
    }

    private struct Raw: ButtonStyle {
        @Binding var held: Bool
        func makeBody(configuration: Configuration) -> some View { configuration.label.onChange(of: configuration.isPressed) { _, p in held = p } }
    }
}

/// Three dots of the letters, lifting one after the other.
private struct Waiting: View {
    let color: Color, u: CGFloat
    @Environment(\.still) private var still
    var body: some View {
        TimelineView(.animation(paused: still != nil)) { c in
            let t = (still ?? c.date.timeIntervalSinceReferenceDate).truncatingRemainder(dividingBy: 0.9)
            HStack(spacing: 4 * u) {
                ForEach(0..<3, id: \.self) { i in
                    let x = min(1, max(0, (t - 0.11 * Double(i)) / 0.28))
                    Rectangle().fill(color).frame(width: 3.6 * u, height: 3.6 * u).rotationEffect(.degrees(45)).offset(y: -2.2 * u * sin(x * .pi))
                }
            }
        }
    }
}

// MARK: - The place of the keys

/// The big key stands in the middle of every step and never moves. The quiet one stands to its left.
struct Answer: Equatable {
    var main: Spoken, on = true, busy = false, side: Spoken? = nil
    var go: () -> Void = {}, other: () -> Void = {}
    static func == (a: Answer, b: Answer) -> Bool { a.main == b.main && a.on == b.on && a.busy == b.busy && a.side == b.side }
}
struct Keys: View {
    static let at = 0.871
    let answer: Answer?
    @Environment(\.unit) private var unit
    @State private var last: Answer?
    var body: some View {
        let a = answer ?? last, u = max(1, unit)
        GeometryReader { g in
            if let a {
                ZStack {
                    Key(said: a.main, on: a.on, busy: a.busy, go: a.go).keyboardShortcut(.defaultAction).position(x: g.size.width / 2, y: g.size.height * Self.at)
                    if let s = a.side { Key(said: s, main: false, go: a.other).position(x: g.size.width / 2 - (118 + 12 + 58) * u, y: g.size.height * Self.at).transition(.opacity) }
                }
                .opacity(answer == nil ? 0 : 1).offset(y: answer == nil ? 18 : 0).disabled(answer == nil)
                .animation(.easeOut(duration: 0.22), value: answer == nil).animation(.easeOut(duration: 0.18), value: a.side)
            }
        }
        .onChange(of: answer, initial: true) { _, n in if let n { last = n } }
    }
}

// MARK: - The small ones

/// The same thing, small: a solid face on a solid edge. In a row the row already says the rest.
struct Act: ButtonStyle {
    enum Kind { case small, smallMain }
    var kind = Kind.small
    func makeBody(configuration: Configuration) -> some View { Face(c: configuration, bright: kind == .smallMain) }
    struct Face: View {
        let c: ButtonStyleConfiguration, bright: Bool
        @State private var over = false
        var body: some View {
            let r = RoundedRectangle(cornerRadius: 8, style: .continuous)
            c.label.font(.our(.sansBold, 12.5)).lineLimit(1).fixedSize().foregroundStyle(bright ? ink : bone).padding(.horizontal, 15).frame(minWidth: 66).frame(height: 30)
                .background(r.fill(bright ? ivory : dusk)).overlay(r.strokeBorder(bright ? rgb(0x30252A).opacity(0.4) : duskLine.opacity(0.55), lineWidth: 0.75))
                .offset(y: c.isPressed ? 1.6 : over ? -0.5 : 0)
                .background(r.fill(bright ? under : duskUnder).offset(y: 2))
                .contentShape(r).onHover { over = $0 }
                .animation(.easeOut(duration: c.isPressed ? 0.05 : 0.11), value: c.isPressed).animation(.easeOut(duration: 0.09), value: over)
                .onChange(of: c.isPressed) { _, d in if d { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now); Tune.shared.wood(); Ripples.shared.press() } }
        }
    }
}

/// Where a choice is stamped: a small key with two empty seats. Chosen, it stays down and the two dots sit in it.
struct Seat: View {
    let on: Bool
    var u: CGFloat = 1
    var body: some View {
        let r = RoundedRectangle(cornerRadius: 6 * u, style: .continuous)
        ZStack {
            r.fill(duskUnder).offset(y: 2 * u)
            ZStack {
                r.fill(on ? ivory : dusk)
                r.strokeBorder(on ? .clear : duskLine.opacity(0.7), lineWidth: 1)
                HStack(spacing: 1.6 * u) {
                    ForEach(0..<2, id: \.self) { i in
                        ZStack {
                            Rectangle().strokeBorder(duskLine.opacity(on ? 0 : 0.8), lineWidth: 0.9)
                            Rectangle().fill(ink).scaleEffect(on ? 1 : 0.1).opacity(on ? 1 : 0).animation(.timingCurve(0.22, 0.61, 0.36, 1, duration: 0.12).delay(on ? 0.03 * Double(i) : 0), value: on)
                        }
                        .frame(width: 5.4 * u, height: 5.4 * u).rotationEffect(.degrees(45))
                    }
                }
            }
            .offset(y: on ? 2 * u : 0)
        }
        .frame(width: 24 * u, height: 24 * u).animation(.easeOut(duration: 0.09), value: on)
    }
}

/// One of a few ways to go.
struct Way<Icon: View>: View {
    let title: String, sub: String, on: Bool
    var here = true
    let go: () -> Void
    @ViewBuilder let icon: Icon
    @State private var over = false
    @Environment(\.unit) private var unit
    var body: some View {
        let u = max(1, unit), shape = RoundedRectangle(cornerRadius: 13 * u, style: .continuous)
        Button { Tune.shared.wood(); Ripples.shared.press(); NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now); go() } label: {
            HStack(spacing: 14 * u) {
                icon.frame(width: 24 * u, height: 24 * u)
                VStack(alignment: .leading, spacing: 3 * u) {
                    Text(title).font(.our(.sansBold, 13.5 * u)).foregroundStyle(rgb(0xFFF2DE))
                    Text(sub).font(.our(.sans, 11.5 * u)).foregroundStyle(rgb(0xD2CAD1)).lineLimit(1).minimumScaleFactor(0.85)
                }
                Spacer(minLength: 0)
                Seat(on: on, u: u)
            }
            .padding(.horizontal, 17 * u).frame(width: 326 * u, height: 62 * u)
            .background(shape.fill(rgb(over && !on ? 0x282535 : 0x211F2C))).overlay(shape.strokeBorder(on ? rgb(0xFFE1B6) : rgb(0x514B5A), lineWidth: on ? 1.5 : 1))
            .contentShape(shape).opacity(here ? 1 : 0.45)
        }
        .buttonStyle(.plain).disabled(!here).onHover { over = $0 }.animation(.easeOut(duration: 0.10), value: over).animation(.easeOut(duration: 0.12), value: on)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Moving

/// Floats up and down on the Mac's graphics side: smooth, whatever the app is doing.
struct Floating<V: View>: View {
    var late = 0.0
    @ViewBuilder let v: V
    @Environment(\.still) private var still
    var body: some View { if still != nil { v } else { Host(late: late, v: v) } }

    private struct Host: NSViewRepresentable {
        let late: Double, v: V
        final class Box: NSHostingView<V> {
            var late = 0.0
            override func viewDidMoveToWindow() {
                super.viewDidMoveToWindow()
                guard window != nil else { return }
                wantsLayer = true
                let a = CABasicAnimation(keyPath: "transform.translation.y")
                (a.fromValue, a.toValue, a.duration, a.autoreverses, a.repeatCount) = (-4.5, 4.5, 2.3, true, .infinity)
                a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                a.timeOffset = late
                a.isRemovedOnCompletion = false
                layer?.masksToBounds = false
                layer?.add(a, forKey: "float")
            }
        }
        func makeNSView(context: Context) -> Box { let b = Box(rootView: v); b.late = late; b.sizingOptions = []; return b }
        func updateNSView(_ b: Box, context: Context) { b.rootView = v }
    }
}

/// One page goes soft and the next one comes out of it, quick.
private struct Soft: ViewModifier {
    let r: CGFloat, o: Double
    func body(content: Content) -> some View { content.blur(radius: r).opacity(o) }
}
extension AnyTransition { static var soft: AnyTransition { .modifier(active: Soft(r: 13, o: 0), identity: Soft(r: 0, o: 1)) } }
