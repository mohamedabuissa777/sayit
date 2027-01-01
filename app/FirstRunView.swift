// How the first run looks. The sky does the talking, the words are few.
import AppKit
import SwiftUI

private let cream = Color(red: 1, green: 0.955, blue: 0.885), warm = Color(red: 1, green: 0.80, blue: 0.56), deep = Color(red: 0.10, green: 0.075, blue: 0.10)

private struct StillKey: EnvironmentKey { static let defaultValue: Double? = nil }
extension EnvironmentValues {
    /// Set for pictures and for a Mac that wants no motion: everything stands where it ends.
    var still: Double? { get { self[StillKey.self] } set { self[StillKey.self] = newValue } }
    /// For pictures of the middle of a movement: this many seconds into the headline.
    var part: Double? { get { self[PartKey.self] } set { self[PartKey.self] = newValue } }
    /// How big the window is against 1080 x 720.
    var unit: CGFloat { get { self[UnitKey.self] } set { self[UnitKey.self] = newValue } }
}
private struct PartKey: EnvironmentKey { static let defaultValue: Double? = nil }
private struct UnitKey: EnvironmentKey { static let defaultValue: CGFloat = 1 }

// MARK: - Words that rise

/// Each letter comes out of the dark a blink after the one before it.
struct Rise: TextRenderer, Animatable {
    var t: Double
    var step = 0.024, long = 0.55
    var animatableData: Double { get { t } set { t = newValue } }
    func draw(layout: Text.Layout, in c: inout GraphicsContext) {
        var i = 0
        for line in layout {
            for run in line {
                for g in run {
                    let x = max(0, min(1, (t - Double(i) * step) / long)), e = 1 - pow(1 - x, 3)
                    i += 1
                    if x <= 0 { continue }
                    var k = c
                    k.opacity = e
                    k.translateBy(x: 0, y: (1 - e) * 16)
                    if e < 0.98 { k.addFilter(.blur(radius: (1 - e) * 9)) }
                    k.draw(g, options: .disablesSubpixelQuantization)
                }
            }
        }
    }
}
struct Rising: View {
    let s: String, font: Font
    var after = 0.0, color = cream, step = 0.024, side = TextAlignment.center
    @Environment(\.still) private var still
    @Environment(\.part) private var part
    @State private var t = 0.0
    init(_ s: String, _ font: Font, after: Double = 0, color: Color = cream, step: Double = 0.024, side: TextAlignment = .center) { self.s = s; self.font = font; self.after = after; self.color = color; self.step = step; self.side = side }
    var body: some View {
        let long = Double(s.count) * step + 0.55
        Text(s).font(font).foregroundStyle(color).multilineTextAlignment(side)
            .textRenderer(Rise(t: still == nil ? t : part.map { $0 - after } ?? long, step: step))
            .task(id: s) {
                t = 0
                try? await Task.sleep(for: .seconds(after))
                withAnimation(.linear(duration: long)) { t = long }
            }
            .accessibilityLabel(s.replacingOccurrences(of: "\n", with: " "))
    }
}
/// A line of Arabic as it is being said, from right to left.
private struct Told: View {
    let s: String, font: Font
    var long = 1.9, color = cream
    @Environment(\.still) private var still
    @State private var t = 0.0
    var body: some View {
        Text(s).font(font).foregroundStyle(color).environment(\.layoutDirection, .rightToLeft).multilineTextAlignment(.leading)
            .textRenderer(Ink(t: still == nil ? t : 1))
            .onAppear { withAnimation(.linear(duration: long)) { t = 1 } }
    }
}

/// Every step is one poster, and it says what Sayit does: on the right your Arabic, big. On the left the English, small and quiet.
struct Poster: View {
    let arabic: Lines, english: String
    var small = ""
    /// Half the size and higher, when something below needs the room.
    var tight = false
    /// The notes of its stars, from right to left.
    var song = [0, 2, 3, 4, 3, 2, 4, 5]
    @Environment(\.still) private var still
    @Environment(\.part) private var part
    @Environment(\.unit) private var u
    @State private var t = 0.0

    static func edge(_ u: CGFloat) -> CGFloat { 74 * u }
    var body: some View {
        let one = arabic.lines.count == 1
        let k: CGFloat = tight ? 0.52 : 1, d = arabic.drawn(heavy: (one ? 160 : 150) * u * k, light: 66 * u * k)
        let base = (tight ? 126 : one ? 244 : 280) * u, long = Written.long(d.rows.count)
        GeometryReader { g in
            ZStack(alignment: .topLeading) {
                Written(d: d, t: still == nil ? t : part ?? long, ink: cream, star: warm, at: CGPoint(x: g.size.width - Self.edge(u), y: base))
                    .frame(width: g.size.width, height: g.size.height)
                    .accessibilityElement().accessibilityLabel(arabic.said)
                Rising(english, .our(.light, (tight ? 27 : 41) * u), after: 0.95, side: .leading).lineSpacing(1 * u).fixedSize()
                    .alignmentGuide(.top) { $0[.lastTextBaseline] - base }
                    .padding(.leading, Self.edge(u))
                if !small.isEmpty && !tight {
                    Rising(small, .our(.sans, 14.5 * u), after: 1.5, color: cream.opacity(0.74), step: 0.004, side: .leading).lineSpacing(4 * u).frame(maxWidth: 330 * u, alignment: .leading)
                        .alignmentGuide(.top) { $0[.firstTextBaseline] - base - 42 * u }
                        .padding(.leading, Self.edge(u))
                }
            }
        }
        .allowsHitTesting(false)
        .task(id: arabic.said) {
            t = 0
            try? await Task.sleep(for: .milliseconds(120))  // the step before is still going
            guard !Task.isCancelled, still == nil else { return }
            withAnimation(.linear(duration: long)) { t = long }
            // Every star that becomes a dot is a note.
            let start = Date()
            for (i, land) in Written.lands(d).enumerated() {
                try? await Task.sleep(for: .seconds(max(0, land - Date().timeIntervalSince(start))))
                if Task.isCancelled { return }
                Tune.shared.star(song[i % song.count], 0.8)
            }
        }
    }
}

// MARK: - Things to press

private struct Quiet: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.our(.sansMedium, 12.5)).foregroundStyle(cream.opacity(configuration.isPressed ? 0.9 : 0.58)).padding(8).contentShape(Rectangle())
    }
}
extension View {
    /// Dark glass on the water.
    func glass(_ r: CGFloat = 18, lit: Bool = false) -> some View {
        background {
            RoundedRectangle(cornerRadius: r, style: .continuous).fill(Color(red: 0.035, green: 0.035, blue: 0.075).opacity(0.58))
                .overlay(RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(LinearGradient(colors: [cream.opacity(lit ? 0.62 : 0.24), cream.opacity(0.06)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
                .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
        }
    }
}

/// The moon grows from step to step. At the end it is the sun.
struct Moon: View {
    let part: Double, now: Bool
    var body: some View {
        Canvas { c, z in
            let r = z.width / 2 - 1, m = CGPoint(x: z.width / 2, y: z.height / 2)
            let disc = Path(ellipseIn: CGRect(x: m.x - r, y: m.y - r, width: 2 * r, height: 2 * r))
            c.fill(disc, with: .color(cream.opacity(0.10)))
            // The lit side: a half circle, and an ellipse that adds to it or takes from it.
            var lit = Path()
            lit.addArc(center: m, radius: r, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
            let k = (1 - 2 * part) * r
            lit.addCurve(to: CGPoint(x: m.x, y: m.y - r), control1: CGPoint(x: m.x + k * 1.33, y: m.y + r * 0.72), control2: CGPoint(x: m.x + k * 1.33, y: m.y - r * 0.72))
            if part > 0.02 { c.fill(lit, with: .color(now ? cream : cream.opacity(0.5))) }
            c.stroke(disc, with: .color(cream.opacity(now ? 0.75 : 0.22)), lineWidth: 1)
        }
        .frame(width: 15, height: 15).shadow(color: warm.opacity(now ? 0.9 : 0), radius: 7).scaleEffect(now ? 1.25 : 1)
        .animation(.spring(duration: 0.5, bounce: 0.3), value: now)
    }
}

// MARK: - The whole

struct FirstRunView: View {
    @ObservedObject private var fresh = Fresh.shared
    @ObservedObject var f: FirstRun
    @ObservedObject var store: Store
    /// For pictures: this moment, and nothing moves.
    var still: Double?
    var part: Double?
    @Environment(\.accessibilityReduceMotion) private var calm

    private var mood: Mood {
        let n = Float(f.step.rawValue)
        var m = Mood(dawn: [0.02, 0.10, 0.17, 0.34, 0.52, 0.66][f.step.rawValue], line: 0.85, depth: n)
        switch f.step {
        case .know: m.line = f.knowing == .reading ? 0.55 : 0.4
        case .hear: m.line = 1
        case .key: m.line = 0.8
        case .say:
            m.line = 1
            if !f.wrote.isEmpty { m.dawn = 1; m.sun = 1; m.line = 0.5 }
        default: break
        }
        return m
    }

    /// What the big key says and does now. It stands above the steps and stays where it is while they change.
    private var answer: Answer? {
        let d = f.dialect
        switch f.step {
        case .hello: return Answer(main: .begin, go: f.next)
        case .brain:
            let h = f.pick.flatMap { f.brains[$0] }
            // While it still has to be linked, the guide has the only button.
            if let h, h != .ready, h != .looking { return nil }
            return Answer(main: .goOn(d), on: f.canGoOn, go: f.next)
        case .know:
            if f.knowing == .done { return Answer(main: .me(d), go: f.next) }
            if f.knowing == .reading { return Answer(main: .goOn(d), busy: true, go: f.next) }
            if f.waitsForCopy { return Answer(main: .enough, go: f.stopWaiting) }
            let says: Spoken = switch f.source { case .mac: .read; case .chatgpt: .ask(.chatgpt); case .claude: .ask(.claude); case .export: .file }
            return Answer(main: says, side: .later(d), go: f.learnNow, other: f.next)
        case .hear: return Answer(main: .fine, on: f.canGoOn, go: f.next)
        case .key: return Answer(main: .nice(d), on: f.canGoOn && !store.choosing, side: store.choosing ? nil : .another(d), go: f.next, other: store.chooseKeys)
        case .say: return f.wrote.isEmpty ? nil : Answer(main: .open, go: f.finish)
        }
    }
    private var steps: some View {
            Group {
                switch f.step {
                case .hello: Hello(f: f)
                case .brain: PickBrain(f: f)
                case .know: KnowYou(f: f)
                case .hear: Hear(f: f)
                case .key: PickKey(f: f, store: store)
                case .say: Say(f: f, store: store)
                }
            }
            .id(f.step)
            .transition(.soft)

    }
    private var bar: some View {
            VStack {
                Spacer()
                HStack(alignment: .center) {
                    Button { f.previous() } label: { Label("Back", systemImage: "chevron.left") }.buttonStyle(Quiet()).opacity(f.step == .hello ? 0 : 1).disabled(f.step == .hello)
                    Spacer()
                    // A newer Sayit is out while they are still in the setup: it may be the fix for what stops them.
                    if case .new(let v) = fresh.state { Button("Sayit \(v) is out. Update") { (NSApp.delegate as? App)?.update() }.buttonStyle(Act(kind: .small)) }
                    if case .getting(let v) = fresh.state { Text("Getting \(v)…").font(.our(.sansMedium, 12)).foregroundStyle(cream.opacity(0.7)) }
                    if f.step != .hello && f.step != .know && !f.canGoOn { Button("Later") { f.skip() }.buttonStyle(Quiet()) }
                }
                .overlay {
                    HStack(spacing: 13) { ForEach(FirstRun.Step.allCases, id: \.self) { s in Moon(part: Double(s.rawValue) / 5, now: s == f.step) } }
                        .accessibilityElement().accessibilityLabel("Step \(f.step.rawValue + 1) of 6")
                }
                .padding(.horizontal, 22).padding(.bottom, 16)
            }
    }

    var body: some View {
        let still = still ?? (calm ? 20 : nil)
        GeometryReader { g in ZStack {
            if let still {
                if let c = Sky.shared.still(mood, time: Float(still)) { Image(decorative: c, scale: 1).resizable() } else { deep }
            } else if Sky.shared.works {
                SkyView(mood: mood, voice: { f.level }, sleeps: { f.film && !f.wakes })
            } else { LinearGradient(colors: [deep, Color(red: 0.2, green: 0.14, blue: 0.3)], startPoint: .top, endPoint: .bottom) }

            if !f.film {
                steps
                Keys(answer: answer)
                bar
                // Top left: the Arabic headlines stand on the right, and nothing may come near their letters. In the last step the plate below says the same.
                if f.step != .say { VStack { HStack { EarLine(f: f).padding(.leading, 84).padding(.top, 12); Spacer() }; Spacer() } }
            if still == nil { HStack(spacing: 4) { if f.step == .hello { Button { f.replay() } label: { Label("Watch again", systemImage: "play.fill") }.buttonStyle(Quiet()).help("Plays the opening again") }; SoundSwitch() }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(.top, 12).padding(.trailing, 18) }
            }
        }
        .onContinuousHover { p in if case .active(let q) = p { Ripples.shared.pass(CGPoint(x: q.x / max(1, g.size.width), y: q.y / max(1, g.size.height))) } else { Ripples.shared.pointer = nil } }
        .environment(\.unit, min(1.5, max(0.86, min(g.size.width / 1080, g.size.height / 720)))) }
        .animation(.easeInOut(duration: 0.36), value: f.step)
        .environment(\.still, still).environment(\.part, part).environment(\.colorScheme, .dark).tint(warm)
        .ignoresSafeArea().frame(minWidth: 940, minHeight: 620)
    }
}

/// Sound off, for a cafe or a quiet room. It remembers.
private struct SoundSwitch: View {
    @State private var muted = Tune.shared.muted
    var body: some View {
        Button { muted.toggle(); Tune.shared.muted = muted; if !muted { Tune.shared.star(4) } } label: { Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill").frame(width: 18) }
            .buttonStyle(Quiet()).help(muted ? "Sound on" : "Sound off").accessibilityLabel(muted ? "Sound on" : "Sound off")
    }
}

/// While the part that hears comes: a plate at the top that nobody can miss, with how far it is and how long it still takes.
/// It was a thin grey line once. People did not see it, pressed their key, nothing happened, and they thought Sayit was broken.
private struct EarLine: View {
    @ObservedObject var f: FirstRun
    var body: some View {
        Group {
            switch f.ear {
            case .ready: EmptyView()
            case .getting(let p): plate("Getting the part that hears you", "1.7 GB, one time. Your key works when it is here.", p, nil)
            case .waiting(let p): plate("Your internet is away", "The part that hears you waits and goes on by itself.", p, nil)
            case .failed(let why): plate(why, "Nothing is lost. It goes on where it stopped.", 0, "Try again")
            }
        }
        .transition(.opacity.combined(with: .offset(y: -10)))
    }
    private func plate(_ s: String, _ small: String, _ p: Double, _ again: String?) -> some View {
        let left = f.fetch.left
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(s).font(.our(.sansBold, 13.5)).foregroundStyle(cream)
                    if p > 0 { Text("\(Int(p * 100))%" + (left.isEmpty ? "" : " · \(left)")).font(.our(.sansMedium, 13)).monospacedDigit().foregroundStyle(warm) }
                }
                Capsule().fill(cream.opacity(0.16)).frame(width: 290, height: 6).overlay(alignment: .leading) { Capsule().fill(warm).frame(width: 290 * max(0.02, p), height: 6) }.animation(.easeOut(duration: 0.8), value: p)
                Text(small).font(.our(.sans, 11.5)).foregroundStyle(cream.opacity(0.66))
            }
            if let again { Button(again) { f.fetch.again() }.buttonStyle(Act(kind: .small)) }
        }
        .padding(.horizontal, 18).padding(.vertical, 11).glass(16, lit: true)
        .accessibilityElement(children: .combine)
    }
}

/// Where things stand: the poster in the sky, the rest on the water.
private struct Stand<Mid: View, Low: View>: View {
    let top: Poster
    var midAt = 0.60, lowAt = 0.785
    @Environment(\.unit) private var u
    @ViewBuilder var mid: Mid
    @ViewBuilder var low: Low
    var body: some View {
        GeometryReader { g in
            ZStack {
                top.id(top.arabic.said).transition(.opacity)
                mid.scaleEffect(max(1, u)).frame(width: g.size.width).position(x: g.size.width / 2, y: g.size.height * midAt)
                low.scaleEffect(max(1, u)).frame(width: g.size.width).position(x: g.size.width / 2, y: g.size.height * lowAt)
            }
        }
    }
}

// MARK: 1. Hello

private struct Hello: View {
    @ObservedObject var f: FirstRun
    @Environment(\.still) private var still
    @State private var n = 0
    @State private var turned = false
    @State private var says = false
    private let talks = [("خلينا نأجل الميتنج لبكرة، الأرقام لسه مخلصتش", "Let's push the meeting to tomorrow, the numbers aren't done yet."),
                         ("أبغى أرد على العميل الحين، بس مدري وش أقول له", "I want to answer the client now, I just don't know what to say."),
                         ("بدي ياك تبعتلي الديزاين قبل ما تفل", "I need you to send me the design before you leave.")]
    @Environment(\.unit) private var u
    var body: some View {
        let done = turned || still != nil
        GeometryReader { g in
            let line = g.size.height * 0.60, edge = Poster.edge(u)
            ZStack(alignment: .topLeading) {
                Poster(arabic: Heads.hello, english: "Talk the way\nyou talk.", small: "You speak your own Arabic.\nClear English lands where you type.")
                // It goes into the line on the right and comes out of it on the left.
                ZStack { if says || still != nil { Told(s: talks[n].0, font: .our(.text, 22 * u)).opacity(done ? 0.62 : 1).id(n).transition(.opacity) } }
                    .frame(width: g.size.width - 2 * edge, alignment: .trailing).position(x: g.size.width / 2, y: line - 40 * u)
                ZStack { if done { Rising(talks[n].1, .our(.text, 22 * u), color: warm, step: 0.013, side: .leading).transition(.opacity) } }
                    .frame(width: g.size.width - 2 * edge, alignment: .leading).position(x: g.size.width / 2, y: line + 44 * u)
            }
        }
        .task {
            guard still == nil else { return }
            try? await Task.sleep(for: .seconds(2.7))
            while !Task.isCancelled {
                // The line moves as if somebody was saying it, and the words come with it.
                says = true
                let start = Date()
                while Date().timeIntervalSince(start) < 1.9 {
                    let t: Double = Date().timeIntervalSince(start)
                    let fast: Double = abs(sin(t * 7.3)), slow: Double = abs(sin(t * 2.1))
                    f.level = Float(0.22 + 0.34 * fast * slow)
                    try? await Task.sleep(for: .seconds(0.05))
                    if Task.isCancelled { f.level = 0; return }
                }
                f.level = 0
                withAnimation(.easeOut(duration: 0.4)) { turned = true }
                try? await Task.sleep(for: .seconds(3.4))
                withAnimation(.easeInOut(duration: 0.5)) { turned = false; says = false; n = (n + 1) % talks.count }
                try? await Task.sleep(for: .seconds(0.7))
            }
        }
    }
}

// MARK: 2. Your AI

private struct Orb: View {
    let b: Brain, here: FirstRun.Here, on: Bool
    static func says(_ h: FirstRun.Here) -> String {
        switch h { case .looking: "Looking"; case .missing: "Not here yet"; case .signedOut: "Not signed in"; case .ready: "Ready on this Mac"; case .refused: "It said no" }
    }
    let go: () -> Void
    @State private var over = false
    @Environment(\.still) private var still
    var body: some View {
        let ready = here == .ready
        Button { Tune.shared.wood(); Ripples.shared.press(); go() } label: {
            VStack(spacing: 18) {
                Floating(late: b == .claude ? 0 : 1.6) {
                    ZStack {
                        Circle().fill(Color(red: 0.129, green: 0.122, blue: 0.173)).frame(width: 106, height: 106)
                            .overlay(Circle().strokeBorder(on ? Color(red: 1, green: 0.882, blue: 0.714) : Color(red: 0.318, green: 0.294, blue: 0.353), lineWidth: on ? 2 : 1))
                            .background { Circle().fill(RadialGradient(colors: [.black.opacity(0.42), .black.opacity(0)], center: .center, startRadius: 40, endRadius: 74)).frame(width: 148, height: 148).offset(y: 9) }
                        BrandMark(brain: b).fill(BrandMark.color(b)).frame(width: 53, height: 53).opacity(ready || here == .looking ? 1 : 0.62)
                        Seat(on: on).offset(y: 53)
                    }
                    .frame(width: 190, height: 190)
                }
                .frame(width: 190, height: 190)
                .frame(width: 140, height: 132).scaleEffect(on ? 1.1 : over ? 1.03 : 0.94)
                VStack(spacing: 6) {
                    Text(b.name).font(.our(.medium, 23)).foregroundStyle(cream.opacity(on ? 1 : 0.72))
                    HStack(spacing: 6) {
                        Circle().fill(ready ? Color(red: 0.55, green: 0.95, blue: 0.62) : here == .looking ? cream.opacity(0.4) : warm).frame(width: 6, height: 6).shadow(color: ready ? .green : .clear, radius: 5)
                        Text(Orb.says(here)).font(.our(.sansMedium, 12)).foregroundStyle(cream.opacity(0.7))
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { over = $0 }.animation(.spring(duration: 0.32, bounce: 0.30), value: on).animation(.spring(duration: 0.2), value: over)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct PickBrain: View {
    @ObservedObject var f: FirstRun
    @Environment(\.still) private var still
    /// Written once. After that it only changes its size.
    @State private var read = false
    @Environment(\.unit) private var u
    var body: some View {
        let here = f.pick.flatMap { f.brains[$0] }
        let guide: Bool = { switch here { case .missing, .signedOut, .refused: true; default: false } }()
        GeometryReader { g in
            ZStack {
                Poster(arabic: Heads.brain, english: "Who writes\nfor you?", small: "Use the one you already have.\nYour voice stays on this Mac,\nonly the words go there.", tight: guide)
                    .environment(\.still, read ? 20 : still).id(guide).transition(.opacity)
                HStack(spacing: 90) {
                    ForEach(Brain.allCases, id: \.self) { b in Orb(b: b, here: f.brains[b] ?? .looking, on: f.pick == b) { withAnimation(.spring(duration: 0.32, bounce: 0.2)) { f.choose(b) } } }
                }
                .scaleEffect((guide ? 0.80 : 1) * max(1, u)).position(x: g.size.width / 2, y: g.size.height * (guide ? 0.355 : 0.575))
                Group {
                    if let b = f.pick, guide { Guide(f: f, b: b, here: here!).id(b).transition(.opacity.combined(with: .offset(y: 22))) }
                    else if let b = f.pick { Text("Whether \(b.name) may learn from your words is your own switch, in your \(b.name) settings.").font(.our(.sans, 11.5)).foregroundStyle(cream.opacity(0.5)) }
                    else if !f.brains.values.contains(.looking) { Text("Which one do you have an account with? Click it, and I set it up.").font(.our(.sansMedium, 14)).foregroundStyle(warm) }
                }
                .scaleEffect(max(1, u)).position(x: g.size.width / 2, y: g.size.height * (guide ? 0.72 : 0.785))

            }
            .animation(.spring(duration: 0.6, bounce: 0.16), value: guide)
            .task { try? await Task.sleep(for: .seconds(3)); read = true }
        }
    }
}

/// Linking the one they want, with one press. Sayit starts the maker's own installer and sign-in, their browser opens, and it lights up here by itself.
struct Guide: View {
    @ObservedObject var f: FirstRun
    let b: Brain, here: FirstRun.Here
    @ObservedObject private var link = Link.shared
    @State private var copied = false
    private var found: Brain.Found? { Brain.found(b) }
    var body: some View {
        let stage = link.at(b)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(title(stage)).font(.our(.sansBold, 14.5)).foregroundStyle(cream)
                    Text(sub(stage)).font(.our(.sansMedium, 12.5)).foregroundStyle(cream.opacity(0.74)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                switch stage {
                case .getting: Watching().scaleEffect(1.3).padding(.trailing, 14)
                case .signing: Button("Open it again") { f.linkNow(b) }.buttonStyle(Act(kind: .small))
                default:
                    if case .refused(let why) = here, Guide.kind(why) != .plan { Button("Try again") { f.tryAgain(b) }.buttonStyle(Act(kind: .smallMain)) }
                    else { Button(here == .missing ? "Link \(b.name)" : here == .signedOut ? "Sign in" : "Sign in with another account") { f.linkNow(b) }.buttonStyle(Act(kind: .smallMain)) }
                }
            }
            .padding(.vertical, 13)
            Rectangle().fill(cream.opacity(0.08)).frame(height: 1)
            HStack(spacing: 14) {
                Text(plan).font(.our(.sans, 11.5)).foregroundStyle(cream.opacity(0.55)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Button(copied ? "Copied" : "Copy the line for Terminal") {
                    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(Link.line(b), forType: .string); copied = true
                }
                .buttonStyle(Quiet()).help("The same thing by hand: paste it in Terminal and press Return")
            }
            .padding(.top, 10).padding(.bottom, 2)
        }
        .padding(.horizontal, 24).padding(.vertical, 10).frame(width: 680).glass(18)
        .onChange(of: stage) { _, _ in copied = false }
    }
    private func title(_ s: Link.Stage) -> String {
        switch s {
        case .getting: return "Getting \(b.tool) from \(b.maker)…"
        case .signing: return "Your browser is open. Sign in there, then press Authorize."
        case .failed(let why): return why
        case .idle: break
        }
        switch here {
        case .missing: return "\(b.name) is not linked to this Mac yet."
        case .refused(let why): return "\(b.name) said: “\(why.replacingOccurrences(of: "\n", with: " ").prefix(120))”"
        default: return found?.from == .app ? "You have the \(b.name) app. One more sign-in, only once." : "\(b.tool) is here. It only needs your sign-in."
        }
    }
    private func sub(_ s: Link.Stage) -> String {
        switch s {
        case .getting: return "It is \(b.maker)'s own program, from their own page. About a minute."
        case .signing: return "It may be another browser than the one you use. Sign in there once, with your \(b.name) account. \(b.name) lights up here by itself."
        case .failed: return "Nothing is broken. Try once more, or use the line for Terminal."
        case .idle: break
        }
        switch here {
        case .missing: return "One press gets \(b.tool), \(b.maker)'s own program, and opens your browser to sign in. Sayit never sees your login."
        case .refused(let why):
            switch Guide.kind(why) {
            case .plan: return b == .claude ? "Claude writes for other apps only on a paid plan: Pro or higher. Sign in with such an account, or pick ChatGPT." : "This account may not use it. Sign in with another one, or pick Claude."
            case .limit: return "It is at its limit for now. Try again later, or pick the other one."
            case .quiet: return "It did not answer. Check your internet, then try again."
            case .other: return "Try again. If it stays like this, copy a report from the Sayit menu and send it to us."
            }
        default: return found?.from == .app ? "The app keeps its sign-in to itself. The part that writes for other apps asks once more, in your browser." : "Your browser opens. If you are signed in there already, it is one click."
        }
    }
    private var plan: String { b == .claude ? "Claude needs a paid plan: Pro or higher." : "ChatGPT: sign in with the account you use." }
    /// What kind of no it was, read from the AI's own words.
    enum Kind { case plan, limit, quiet, other }
    static func kind(_ why: String) -> Kind {
        let w = why.lowercased()
        func has(_ s: String...) -> Bool { s.contains { w.contains($0) } }
        return has("plan", "subscription", "upgrade", "does not include", "not included", "not available for your", "billing", "not allowed", "forbidden", "403") ? .plan
            : has("limit", "too many", "429", "quota", "credits") ? .limit
            : has("did not answer", "did not start", "disconnected", "connection", "network", "timed out", "offline") ? .quiet : .other
    }
}
private struct Watching: View {
    @Environment(\.still) private var still
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: still != nil)) { t in
            let x = (still ?? t.date.timeIntervalSinceReferenceDate).truncatingRemainder(dividingBy: 1.8) / 1.8
            ZStack { Circle().stroke(warm.opacity(1 - x), lineWidth: 1.2).scaleEffect(0.4 + 0.9 * x); Circle().fill(warm).frame(width: 5, height: 5) }.frame(width: 18, height: 18)
        }
    }
}

// MARK: 3. Your words are the stars

enum Stars {
    struct Spot: Equatable { let at: CGRect, size: CGFloat, named: Bool }
    /// A place in the sky for every word: the important ones near the middle and bigger, none over another, none over the middle where the number stands.
    static func place(_ words: [String], _ z: CGSize, hole: CGSize = CGSize(width: 250, height: 128)) -> [Spot] {
        let mid = CGPoint(x: z.width / 2, y: z.height / 2)
        var taken = [CGRect(x: mid.x - hole.width / 2, y: mid.y - hole.height / 2, width: hole.width, height: hole.height)]
        return words.enumerated().map { i, w in
            let size: CGFloat = i < 8 ? 18 : i < 24 ? 14.5 : 12
            let wide = (w as NSString).size(withAttributes: [.font: Letter.sansMedium.ct(size) as NSFont]).width + 22, tall = size + 10
            for k in 0..<260 {
                let a = Double(k + i * 7) * 2.39996, r = 0.20 + 0.80 * (Double(k) / 260).squareRoot()
                let p = CGPoint(x: mid.x + cos(a) * r * (z.width / 2 - wide / 2 - 14), y: mid.y + sin(a) * r * (z.height / 2 - tall / 2 - 4))
                let q = CGRect(x: p.x - wide / 2, y: p.y - tall / 2, width: wide, height: tall)
                if !taken.contains(where: { $0.insetBy(dx: -5, dy: -3).intersects(q) }) { taken.append(q); return Spot(at: q, size: size, named: true) }
            }
            // The sky is full: it is a small star without its name, in a gap. Pointing at it tells.
            var q = CGRect.zero
            for k in 0..<160 {
                let a = Double(i * 5 + k) * 2.39996, r = 0.35 + 0.65 * Double((i * 37 + k * 11) % 100) / 100
                q = CGRect(x: mid.x + cos(a) * r * (z.width / 2 - 12) - 6, y: mid.y + sin(a) * r * (z.height / 2 - 10) - 6, width: 12, height: 12)
                if !taken.contains(where: { $0.intersects(q) }) { break }
            }
            taken.append(q)
            return Spot(at: q, size: 3, named: false)
        }
    }
}

private struct KnowYou: View {
    @ObservedObject var f: FirstRun
    @Environment(\.still) private var still
    @State private var over: String?
    private var tells: String {
        switch f.source {
        case .mac: "Read here, on this Mac. Passwords and numbers are thrown away first. Names and short pieces of your messages go to \(f.pick?.name ?? "your AI")."
        case .chatgpt, .claude: "It opens with my question written, you see it first. Press Return there, then Copy under the answer. I take it from there."
        case .export: "ChatGPT: Settings, Data controls, Export. Claude: Settings, Privacy, Export data. It comes by email, sometimes after days. Drop the ZIP here, or bring it later."
        }
    }
    @Environment(\.unit) private var u
    var body: some View {
        GeometryReader { g in
            let sky = CGSize(width: g.size.width - 40, height: g.size.height * 0.52)
            let seen = f.knowing == .reading || f.knowing == .done
            ZStack {
                if seen { constellation(sky).frame(width: sky.width, height: sky.height).position(x: g.size.width / 2, y: 44 + sky.height / 2).transition(.opacity) }
                else {
                    Poster(arabic: Heads.know, english: "Let me get\nto know you.", small: tells).transition(.opacity)
                }
                Group { if seen { about.scaleEffect(max(1, u)) } else if f.waitsForCopy { waits.scaleEffect(max(1, u)) } else { ways } }.position(x: g.size.width / 2, y: g.size.height * (seen ? 0.715 : 0.692))

            }
            .animation(.easeInOut(duration: 0.7), value: seen)
            .onChange(of: f.stars.count) { was, now in if now > was { Tune.shared.word(now) } }
            .dropDestination(for: URL.self) { u, _ in u.first.map { f.bring($0) }; return !u.isEmpty }
        }
    }

    private struct Lit: Identifiable { let w: Word, s: Stars.Spot; var id: String { w.id } }

    private func constellation(_ z: CGSize) -> some View {
        let spots = Stars.place(f.stars.map(\.word), z)
        let lit: [Lit] = zip(f.stars, spots).map { Lit(w: $0, s: $1) }
        return ZStack(alignment: .topLeading) {
            threads(spots)
            ForEach(lit) { x in star(x) }
            count.position(x: z.width / 2, y: z.height / 2)
        }
    }
    private func star(_ x: Lit) -> some View {
        let id = x.w.id
        return Star(w: x.w, s: x.s, over: over == id) { withAnimation(.easeIn(duration: 0.35)) { f.forget(x.w) } }
            .onHover { inside in if inside { over = id } else if over == id { over = nil } }
            .position(x: x.s.at.midX, y: x.s.at.midY).zIndex(over == id ? 2 : 0)
            .transition(.asymmetric(insertion: .identity, removal: .opacity.combined(with: .offset(x: 40, y: 150))))
    }
    /// A thin thread from each star to the nearest one that was there before.
    private func threads(_ spots: [Stars.Spot]) -> some View {
        Canvas { c, _ in
            var before: [CGPoint] = []
            for s in spots where s.named {
                let a = CGPoint(x: s.at.minX + 6, y: s.at.midY)
                func far(_ p: CGPoint) -> CGFloat { hypot(p.x - a.x, p.y - a.y) }
                if let n = before.min(by: { far($0) < far($1) }), far(n) < 170 {
                    var p = Path()
                    p.move(to: a)
                    p.addLine(to: n)
                    c.stroke(p, with: .color(cream.opacity(0.10)), lineWidth: 0.7)
                }
                before.append(a)
            }
        }
    }
    private var count: some View {
        VStack(spacing: 2) {
            Text("\(f.stars.count)").font(.our(.medium, 62)).monospacedDigit().foregroundStyle(cream)
                .contentTransition(.numericText())
            Text(f.knowing == .done ? "words of yours" : "words of yours so far").font(.our(.sansMedium, 12.5)).foregroundStyle(cream.opacity(0.72))
            Text("click one to let it go").font(.our(.sans, 11)).foregroundStyle(cream.opacity(0.46))
        }
        .animation(.spring(duration: 0.4), value: f.stars.count)
    }

    private var about: some View {
        VStack(spacing: 14) {
            VStack(spacing: 10) {
                if let p = f.person, !p.about.isEmpty {
                    Rising(p.about, .our(.text, 15), color: cream.opacity(0.94), step: 0.006).lineSpacing(4).lineLimit(4).frame(maxWidth: 800)
                } else { HStack(spacing: 9) { Watching(); Text("Reading what you typed, not what you pasted").font(.our(.sansMedium, 13)).foregroundStyle(cream.opacity(0.72)) } }
            }
            .frame(minHeight: 66)
            HStack(spacing: 7) {
                Text("You talk").font(.our(.sansMedium, 12.5)).foregroundStyle(cream.opacity(0.62))
                ForEach(Know.Dialect.allCases, id: \.self) { d in
                    let on = f.dialect == d
                    Button { f.dialect = d } label: {
                        Text(d.arabic).font(.our(on ? .sansBold : .sans, 13.5)).foregroundStyle(on ? deep : cream.opacity(0.75)).padding(.horizontal, 12).frame(height: 27)
                            .background(on ? AnyShapeStyle(warm) : AnyShapeStyle(cream.opacity(0.08)), in: Capsule())
                    }
                    .buttonStyle(.plain).help(d.name).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
        .animation(.easeOut(duration: 0.4), value: f.person?.about)
    }

    private var waits: some View {
        VStack(spacing: 11) {
            Watching().scaleEffect(1.4).padding(.bottom, 2)
            Text("Your browser has the question ready").font(.our(.medium, 21)).foregroundStyle(cream)
            Text("Press Return there. When the answer is finished, press Copy under it.").font(.our(.sansMedium, 13.5)).foregroundStyle(cream.opacity(0.72))
        }
        .padding(.vertical, 20).frame(width: 540).glass(18, lit: true)
    }
    private var ways: some View {
        let k = max(1, u), many = f.messages >= 15
        return VStack(spacing: 10 * k) {
            HStack(spacing: 10 * k) {
                Way(title: "My chats on this Mac", sub: many ? "\(f.messages.formatted()) messages to \(f.counts.map { $0.brain == .claude ? "Claude Code" : "Codex" }.joined(separator: " and "))" : "None here yet", on: f.source == .mac, here: many) { f.source = .mac } icon: { Image(systemName: "laptopcomputer").font(.system(size: 18 * k, weight: .medium)).foregroundStyle(warm) }
                Way(title: "My export file", sub: "The ZIP that ChatGPT or Claude sent you", on: f.source == .export) { f.source = .export } icon: { Image(systemName: "doc.zipper").font(.system(size: 18 * k, weight: .medium)).foregroundStyle(warm) }
            }
            HStack(spacing: 10 * k) {
                ForEach([Brain.chatgpt, .claude], id: \.self) { b in
                    Way(title: "Ask my \(b.name)", sub: "In your browser, about a minute", on: f.source == (b == .claude ? .claude : .chatgpt)) { f.source = b == .claude ? .claude : .chatgpt } icon: { BrandMark(brain: b).fill(BrandMark.color(b)).padding(2 * k) }
                }
            }
            switch f.knowing {
            case .tooFew: note("There was too little to learn from. Try another way, or skip it. I learn while we work.")
            case .failed(let why):
                HStack(spacing: 12) {
                    note(f.writer ? "\(why). Try again, or skip it for now." : "\(why).")
                    if !f.writer { Button("Link it now") { f.go(to: .brain) }.buttonStyle(Act(kind: .small)) }
                }
            default: EmptyView()
            }
        }
    }
    private func note(_ s: String) -> some View { Text(s).font(.our(.sansMedium, 12)).foregroundStyle(warm) }
}

private struct Star: View {
    let w: Word, s: Stars.Spot, over: Bool
    let go: () -> Void
    @Environment(\.still) private var still
    @State private var born = false
    var body: some View {
        let on = born || still != nil
        Button(action: go) {
            HStack(spacing: 5) {
                Rectangle().fill(over ? cream : warm).frame(width: s.named ? 4.4 : 3, height: s.named ? 4.4 : 3).rotationEffect(.degrees(45))
                    .background { Circle().fill(RadialGradient(colors: [warm.opacity(0.55), warm.opacity(0.14), .clear], center: .center, startRadius: 0, endRadius: 9)).frame(width: 18, height: 18).scaleEffect(on ? 1 : 2.6) }
                if s.named { Text(w.word).font(.our(.sansMedium, s.size)).foregroundStyle(over ? warm : cream.opacity(s.size > 15 ? 0.98 : s.size > 13 ? 0.84 : 0.66)).strikethrough(over, color: warm.opacity(0.7)).fixedSize() }
            }
            .padding(.horizontal, 4).padding(.vertical, 3).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help("\(w.word)\(w.note.isEmpty ? "" : ": \(w.note)")")
        .scaleEffect(on ? 1 : 1.9).opacity(on ? 1 : 0)
        .onAppear { withAnimation(.spring(duration: 0.75, bounce: 0.25)) { born = true } }
    }
}

// MARK: 4. Two permissions

private struct Hear: View {
    @ObservedObject var f: FirstRun
    var body: some View {
        Stand(top: f.mic == true
            ? Poster(arabic: Heads.hear, english: "I can hear you.", small: "Say something and watch the line.\n\(AVName.mic)")
            : Poster(arabic: Heads.may, english: "May I listen?", small: "Only while you hold your key.\nYour voice never leaves this Mac."), lowAt: 0.705) {
            EmptyView()
        } low: {
            HStack(alignment: .top, spacing: 22) {
                VStack(spacing: 10) {
                    row("Microphone", f.mic == false ? "macOS said no. Turn Sayit on in the list that opens" : "So I hear you", f.mic == true, f.mic == false ? "Open Settings" : "Allow", f.mic != true) { f.allowMic() }
                    row("Accessibility", f.accessTries > 0 && !f.access ? (f.macAsks ? "Press Open System Settings, up there" : "Switch on \(AccessHelp.name) in the list that opened") : "So the English lands where your cursor is",
                        f.access, f.accessTries == 0 ? "Allow" : "Open Settings", f.mic == true) { f.allowAccess() }
                }
                // Only after the real window is open: what to switch on there. Never a drawn copy of a window of the Mac that cannot be pressed.
                if f.accessTries > 0 && !f.access {
                    VStack(spacing: 8) {
                        MacAsk { f.allowAccess() }
                        AccessHelp(f: f)
                    }
                    .transition(.opacity.combined(with: .offset(x: 24)))
                }
            }
            .animation(.spring(duration: 0.6, bounce: 0.18), value: f.mic).animation(.spring(duration: 0.6, bounce: 0.18), value: f.access).animation(.spring(duration: 0.6, bounce: 0.18), value: f.accessTries)
        }
    }
    private func row(_ t: String, _ s: String, _ ok: Bool, _ b: String, _ first: Bool, _ go: @escaping () -> Void) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(ok ? Color(red: 0.55, green: 0.95, blue: 0.62) : cream.opacity(0.10)).frame(width: 24, height: 24).shadow(color: ok ? .green.opacity(0.8) : .clear, radius: 10)
                if ok { Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(deep).transition(.scale.combined(with: .opacity)) }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(t).font(.our(.sansBold, 14.5)).foregroundStyle(cream)
                Text(s).font(.our(.sans, 12)).foregroundStyle(cream.opacity(0.62)).lineLimit(1).minimumScaleFactor(0.9)
            }
            Spacer()
            if !ok { Button(b, action: go).buttonStyle(Act(kind: first ? .smallMain : .small)) }
        }
        .padding(.horizontal, 20).frame(width: 440, height: 62).glass(15, lit: ok).animation(.spring(duration: 0.5, bounce: 0.35), value: ok)
    }
}
/// System Settings is open and Sayit is still off: the two things that can be in the way, each with its way out.
private struct AccessHelp: View {
    @ObservedObject var f: FirstRun
    static var name: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Sayit" }
    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)).resizable().frame(width: 18, height: 18)
                Text("Not listed? Drag me in").font(.our(.sans, 11)).foregroundStyle(cream.opacity(0.78)).fixedSize()
            }
            .padding(.horizontal, 8).frame(height: 28).background(cream.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .onDrag { NSItemProvider(object: Bundle.main.bundleURL as NSURL) }
            .help("Drag this into the list in System Settings")
            Button("On, but nothing happens?") { f.accessOver() }.buttonStyle(Quiet()).help("Takes \(Self.name) out of the list and asks again from the beginning")
        }
        .frame(width: 340, alignment: .trailing)
    }
}
import AVFoundation
private enum AVName { static var mic: String { AVCaptureDevice.default(for: .audio).map { "It comes from \($0.localizedName)." } ?? "" } }

// MARK: 5. Your key

private struct Cap: View {
    let s: String, down: Bool
    var body: some View {
        Text(s).font(.our(.sansMedium, s.count > 2 ? 19 : 26)).foregroundStyle(cream).padding(.horizontal, 30).frame(minWidth: 92).frame(height: 88)
            .background { RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(red: 0.188, green: 0.169, blue: 0.220)).overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color(red: 0.506, green: 0.467, blue: 0.514).opacity(0.8), lineWidth: 1)) }
            .offset(y: down ? 5 : 0)
            .background { RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(red: 0.110, green: 0.098, blue: 0.137)).offset(y: 6).shadow(color: .black.opacity(0.5), radius: down ? 6 : 14, y: down ? 3 : 10) }
    }
}
private struct PickKey: View {
    @ObservedObject var f: FirstRun
    @ObservedObject var store: Store
    @State private var down = false
    var body: some View {
        Stand(top: Poster(arabic: Heads.key(f.dialect), english: "Pick\nyour key.", small: "Press the one you want to talk with. Hold it while you talk, or press once to start and once to finish."), midAt: 0.575, lowAt: 0.735) {
            HStack(spacing: 14) { ForEach(Array((store.showing.isEmpty ? store.keys.caps : store.showing).enumerated()), id: \.offset) { Cap(s: $1, down: down || !store.showing.isEmpty) } }
                .animation(.spring(duration: 0.3, bounce: 0.4), value: store.showing).animation(.spring(duration: 0.3, bounce: 0.4), value: down).offset(y: 8)
        } low: {
            VStack(spacing: 16) {
                if f.other {
                    HStack(spacing: 16) {
                        Text("Another Sayit is open on this Mac. Both would listen to the same key.").font(.our(.sansMedium, 13)).foregroundStyle(cream.opacity(0.88))
                        Button("Close the other one") { f.closeOther() }.buttonStyle(Act(kind: .smallMain))
                    }
                    .padding(.horizontal, 20).padding(.vertical, 12).glass(18, lit: true)
                } else if !store.keysNote.isEmpty { Text(store.keysNote).font(.our(.sansMedium, 13)).foregroundStyle(warm).multilineTextAlignment(.center).frame(maxWidth: 560) }
                else { Text(store.choosing ? "Right Option is a good one. Any key works" : f.pressed > 0 ? "Yes, that one works." : "\(store.keys.name). Try it now.").font(.our(.sansMedium, 13.5)).foregroundStyle(cream.opacity(0.7)) }
            }
        }
        .onChange(of: f.pressed) { _, _ in
            down = true
            f.level = 0.7
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { down = false; f.level = 0 }
        }
    }
}

// MARK: 6. The first sentence

private struct Say: View {
    @ObservedObject var f: FirstRun
    @ObservedObject var store: Store
    @Environment(\.unit) private var u
    var body: some View {
        let done = !f.wrote.isEmpty
        GeometryReader { g in
            let edge = Poster.edge(u)
            ZStack(alignment: .topLeading) {
                if done {
                    // Now the English is the big one, and the Arabic it came from is the small one.
                    Rising(f.wrote, .our(.medium, (f.wrote.count > 150 ? 25 : f.wrote.count > 70 ? 36 : 46) * u), after: 0.5, side: .leading).lineSpacing(4 * u).shadow(color: Color(red: 0.25, green: 0.08, blue: 0.16).opacity(0.55), radius: 16)
                        .frame(maxWidth: 700 * u, alignment: .leading).padding(.leading, edge).padding(.top, 92 * u).transition(.opacity)
                    Text(f.heard).font(.our(.text, 18.5 * u)).lineLimit(3).lineSpacing(4).foregroundStyle(deep.opacity(0.88)).environment(\.layoutDirection, .rightToLeft).multilineTextAlignment(.leading)
                        .frame(width: 330 * u, alignment: .trailing).position(x: g.size.width - edge - 165 * u, y: g.size.height * 0.70).transition(.opacity)
                    Gift(wrote: f.wrote, heard: f.heard).position(x: edge + 100, y: g.size.height * 0.765)
                } else {
                    Poster(arabic: Heads.say(f.dialect), english: "Tell me what\nyou did today.", small: "In your own words, as long as you like. Put some English in it if that is how you talk.").transition(.opacity)
                }
                VStack(spacing: 20) {
                if done {
                    Text("Good morning\(store.name.isEmpty ? "" : ", " + store.name). It works like this in every app.").font(.our(.sansBold, 14)).foregroundStyle(deep)
                } else if case .ready = f.ear {
                    HStack(spacing: 12) {
                        Text(f.talking ? "I am listening. Let go when you are done" : f.sorry.isEmpty ? "Hold" : f.sorry).font(.our(.sansMedium, 15)).foregroundStyle(f.sorry.isEmpty ? cream.opacity(0.86) : warm)
                        if !f.talking && f.sorry.isEmpty { Caps(store.keys.caps); Text("and talk").font(.our(.sansMedium, 15)).foregroundStyle(cream.opacity(0.86)) }
                    }
                    .padding(.horizontal, 24).frame(height: 52).glass(26, lit: f.talking).environment(\.look, Look.named("nightspire"))
                } else {
                    VStack(spacing: 8) {
                        Text(f.early > 0 ? "Not yet. Your key works the moment the part that hears you is here." : "One moment. The part that hears you is still on its way.").font(.our(.sansBold, 15)).foregroundStyle(f.early > 0 ? warm : cream.opacity(0.92))
                        Text(EarFetch.line(f.ear, left: f.fetch.left) + ".").font(.our(.sansMedium, 13.5)).monospacedDigit().foregroundStyle(cream.opacity(0.86))
                        Text("You can close this window. It goes on, and Sayit tells you when it can hear you.").font(.our(.sans, 12)).foregroundStyle(cream.opacity(0.6))
                    }
                    .padding(.horizontal, 26).padding(.vertical, 16).glass(22, lit: f.early > 0)
                    .scaleEffect(1 + 0.03 * Double(f.early % 2)).animation(.spring(duration: 0.25, bounce: 0.5), value: f.early)
                }
                }
                .scaleEffect(max(1, u)).frame(width: g.size.width).position(x: g.size.width / 2, y: g.size.height * (done ? 0.785 : 0.80))
            }
        }
        .animation(.easeInOut(duration: 0.9), value: done).animation(.spring(duration: 0.4), value: f.talking)
    }
}
