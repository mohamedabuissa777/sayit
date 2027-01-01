// Home: the picture, what talking gave them, and the last few things they said.
import AppKit
import SwiftUI

// MARK: - The numbers

/// One dictation as numbers only. Home counts these, so "All time" is really all of it.
struct Tally: Equatable {
    let id: String, at: Date, app: String
    let written: Int, arabic: Int, english: Int
    let length: Double, wait: Double
    var spoken: Int { arabic + english }

    init(id: String, at: Date, app: String, heard: String, wrote: String, length: Double, wait: Double) {
        self.id = id; self.at = at; self.app = app; self.length = length; self.wait = wait
        written = wrote.split(whereSeparator: \.isWhitespace).count
        var a = 0, e = 0
        for w in heard.split(whereSeparator: \.isWhitespace) {
            // "الـtask" is an English word with an Arabic "the" on it.
            if w.unicodeScalars.contains(where: { ("a"..."z").contains($0) || ("A"..."Z").contains($0) }) { e += 1 }
            else if w.unicodeScalars.contains(where: { (0x620...0x64A).contains($0.value) }) && w != "الـ" && w != "ال" { a += 1 }
        }
        arabic = a
        english = e
    }
}

enum Span: String, CaseIterable {
    case today = "Today", week = "7 days", month = "30 days", all = "All time"
    var words: String { switch self { case .today: "today"; case .week: "in 7 days"; case .month: "in 30 days"; case .all: "since you started" } }
}

struct Bar: Equatable { let label: String, tip: String, value: Int, now: Bool }

struct Numbers {
    var words = 0, talks = 0, speed = 0, streak = 0, saved = 0.0, arabic = 0, top = "", bars: [Bar] = []

    init(_ all: [Tally], _ span: Span, typing: Double, now: Date = Date(), _ cal: Calendar = .current) {
        let day = cal.startOfDay(for: now)
        let from: Date = switch span {
        case .today: day
        case .week: cal.date(byAdding: .day, value: -6, to: day)!
        case .month: cal.date(byAdding: .day, value: -29, to: day)!
        case .all: .distantPast
        }
        let t = all.filter { $0.at >= from }
        words = t.reduce(0) { $0 + $1.written }
        talks = t.count
        let timed = t.filter { $0.length > 0 }  // the very first ones have no length saved, so they cannot count for time
        let minutes = timed.reduce(0) { $0 + $1.length } / 60
        speed = minutes > 0 ? Int((Double(timed.reduce(0) { $0 + $1.spoken }) / minutes).rounded()) : 0
        saved = max(0, timed.reduce(0) { $0 + Double($1.written) / typing * 60 - $1.length - $1.wait })
        let a = t.reduce(0) { $0 + $1.arabic }, e = t.reduce(0) { $0 + $1.english }
        arabic = a + e > 0 ? Int((100 * Double(a) / Double(a + e)).rounded()) : 0
        top = Dictionary(grouping: t, by: \.app).max { ($0.value.count, $1.key) < ($1.value.count, $0.key) }?.key ?? ""

        let days = Set(all.map { cal.startOfDay(for: $0.at) })
        var d = days.contains(day) ? day : cal.date(byAdding: .day, value: -1, to: day)!
        while days.contains(d) { streak += 1; d = cal.date(byAdding: .day, value: -1, to: d)! }

        func sum(_ a: Date, _ b: Date) -> Int { t.reduce(0) { $0 + ($1.at >= a && $1.at < b ? $1.written : 0) } }
        switch span {
        case .today:
            let h = cal.component(.hour, from: now)
            bars = (max(0, h - 11)...max(h, 5)).map { i in
                let s = cal.date(bySettingHour: i, minute: 0, second: 0, of: day) ?? day
                return Bar(label: s.formatted(.dateTime.hour()), tip: s.formatted(.dateTime.hour()), value: sum(s, s.addingTimeInterval(3600)), now: i == h)
            }
        case .week, .month:
            let n = span == .week ? 7 : 30
            bars = (0..<n).map { i in
                let s = cal.date(byAdding: .day, value: i - n + 1, to: day)!, end = cal.date(byAdding: .day, value: 1, to: s)!
                return Bar(label: span == .week ? s.formatted(.dateTime.weekday(.abbreviated)) : s.formatted(.dateTime.day()),
                           tip: s.formatted(.dateTime.weekday(.wide).day().month(.wide)), value: sum(s, end), now: i == n - 1)
            }
        case .all:
            let first = all.map(\.at).min() ?? now
            let this = cal.dateInterval(of: .weekOfYear, for: now)!.start
            let back = min(11, max(5, cal.dateComponents([.weekOfYear], from: cal.dateInterval(of: .weekOfYear, for: first)!.start, to: this).weekOfYear ?? 0))
            bars = (0...back).map { i in
                let s = cal.date(byAdding: .weekOfYear, value: i - back, to: this)!, end = cal.date(byAdding: .weekOfYear, value: 1, to: s)!
                return Bar(label: s.formatted(.dateTime.day().month(.abbreviated)), tip: "Week of " + s.formatted(.dateTime.day().month(.wide)), value: sum(s, end), now: i == back)
            }
        }
    }

    /// "45" "seconds", "12" "minutes", "3.5" "hours"
    static func time(_ s: Double) -> (String, String) {
        if s < 60 { return ("\(Int(s))", Int(s) == 1 ? "second" : "seconds") }
        if s < 3600 { let m = Int(s / 60); return ("\(m)", m == 1 ? "minute" : "minutes") }
        return ((s / 3600).formatted(.number.precision(.fractionLength(s < 36000 ? 1 : 0))), "hours")
    }
}

// MARK: - The page

struct Home: View {
    @ObservedObject var store: Store
    @Environment(\.look) private var look
    @AppStorage("span") private var span = Span.week
    @AppStorage("typing") private var typing = 40.0

    private var hello: String {
        let h = Calendar.current.component(.hour, from: Date())
        return (h < 5 ? "Still up" : h < 12 ? "Good morning" : h < 18 ? "Good afternoon" : "Good evening") + (store.name.isEmpty ? "" : ", " + store.name)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                VStack(spacing: 12) {
                    Micro(Date().formatted(.dateTime.weekday(.wide).day().month(.wide)), look.paper.opacity(0.9))
                    Text(hello).font(.inter(34, .semibold)).tracking(-0.8).foregroundStyle(look.paper)
                    Text("Say it in Arabic. It lands in English, right where you type.")
                        .font(.inter(13.5, .medium)).foregroundStyle(look.paper.opacity(0.92))
                }
                .shadow(color: look.ink.opacity(0.6), radius: 6).padding(.top, 62)
                .background {
                    // A soft shade behind the words only, so bright clouds never swallow them.
                    EllipticalGradient(stops: [.init(color: look.ink.opacity(look.light ? 0.86 : 0.70), location: 0), .init(color: look.ink.opacity(look.light ? 0.70 : 0.52), location: 0.45),
                                               .init(color: look.ink.opacity(0), location: 1)], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
                        .frame(width: 900, height: 330).offset(y: 30).allowsHitTesting(false)
                }
                HStack(spacing: 8) {
                    Text("Press").foregroundStyle(look.muted)
                    Caps(store.keys.caps)
                    Text("to start, and again to finish").foregroundStyle(look.muted)
                }
                .font(.inter(12.5, .medium)).padding(.horizontal, 16).frame(height: 42)
                .background(look.light ? look.raised.opacity(0.95) : look.ink.opacity(0.88), in: Capsule()).lifted(look, 21)
                .padding(.top, 20).padding(.bottom, 40)

                if store.records.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Nothing yet").font(.inter(15, .semibold)).foregroundStyle(look.paper)
                        Text("Click in any app, press \(store.keys.name) and say something. It shows here.").font(.inter(12.5)).foregroundStyle(look.muted)
                    }
                    .card(look)
                } else {
                    let n = Numbers(store.tallies, span, typing: typing)
                    VStack(spacing: 12) {
                        Saved(n: n, span: $span, typing: $typing)
                        HStack(alignment: .top, spacing: 12) {
                            Chart(bars: n.bars, title: span == .today ? "Words per hour" : span == .all ? "Words per week" : "Words per day")
                            Spoke(n: n, known: store.words.count).frame(width: 250)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        Recent(store: store).padding(.top, 20)
                    }
                }
            }
            .frame(maxWidth: 780).padding(.horizontal, 32).padding(.bottom, 40).frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
    }
}

/// The big number and the four small ones.
struct Saved: View {
    let n: Numbers
    @Binding var span: Span
    @Binding var typing: Double
    @Environment(\.look) private var look
    var body: some View {
        let t = Numbers.time(n.saved)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(t.0).font(.inter(58, .semibold)).tracking(-2.4).foregroundStyle(look.paper).contentTransition(.numericText())
                        Text(t.1).font(.inter(19, .medium)).foregroundStyle(look.muted)
                    }
                    HStack(spacing: 5) {
                        Text("saved \(span.words), against typing at").foregroundStyle(look.muted)
                        Menu {
                            ForEach([30.0, 40, 50, 60, 80], id: \.self) { w in Button("\(Int(w)) words a minute") { typing = w } }
                        } label: {
                            Text("\(Int(typing)) words a minute").underline(pattern: .dot).foregroundStyle(look.paper)
                        }
                        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().help("How fast you type")
                    }
                    .font(.inter(13, .medium))
                }
                Spacer(minLength: 12)
                Pick(value: $span, options: Span.allCases.map { ($0, $0.rawValue) }).fixedSize()
            }
            .padding(.horizontal, 22).padding(.top, 18).padding(.bottom, 20)
            Line()
            HStack(spacing: 0) {
                cell("Words", n.words.formatted(), "")
                divider
                cell("Dictations", n.talks.formatted(), "")
                divider
                cell("Speaking speed", n.speed > 0 ? "\(n.speed)" : "–", "words a minute")
                divider
                cell("In a row", "\(n.streak)", n.streak == 1 ? "day" : "days")
            }
        }
        .card(look, 14, pad: 0)
        .animation(.spring(duration: 0.25), value: span)
    }
    private var divider: some View { Rectangle().fill(look.paper.opacity(0.08)).frame(width: 1, height: 62) }
    private func cell(_ t: String, _ v: String, _ unit: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(t).font(.inter(12, .medium)).foregroundStyle(look.muted)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(v).font(.inter(20, .semibold)).tracking(-0.4).foregroundStyle(look.paper)
                Text(unit).font(.inter(11.5)).foregroundStyle(look.muted).lineLimit(1)
            }
        }
        .padding(.leading, 22).frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
}

struct Chart: View {
    let bars: [Bar], title: String
    @Environment(\.look) private var look
    @State private var over: Int?
    var body: some View {
        let top = max(bars.map(\.value).max() ?? 0, 1), many = bars.count > 14
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(title).font(.inter(12.5, .medium)).foregroundStyle(look.muted)
                Spacer()
                if let o = over, bars.indices.contains(o) {
                    Text("\(bars[o].tip) · \(bars[o].value.formatted()) words").font(.inter(11.5, .medium)).foregroundStyle(look.paper)
                }
            }
            HStack(alignment: .bottom, spacing: many ? 3 : 8) {
                ForEach(Array(bars.enumerated()), id: \.offset) { i, b in
                    VStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: many ? 2 : 4, style: .continuous)
                            .fill(b.now ? look.signal : look.paper.opacity(b.value == 0 ? 0.12 : over == i ? 0.62 : 0.40))
                            .frame(height: b.value == 0 ? 3 : max(6, 92 * CGFloat(b.value) / CGFloat(top)))
                            .frame(maxHeight: 92, alignment: .bottom)
                        Text(many ? (i % 7 == 1 ? b.label : " ") : b.label).font(.inter(10.5)).foregroundStyle(b.now ? look.paper : look.muted).lineLimit(1).fixedSize()
                            .frame(maxWidth: 10)
                    }
                    .frame(maxWidth: .infinity).contentShape(Rectangle())
                    .onHover { over = $0 ? i : over == i ? nil : over }
                    .accessibilityElement().accessibilityLabel("\(b.tip), \(b.value) words")
                }
            }
        }
        .card(look, 14)
    }
}

struct Spoke: View {
    let n: Numbers, known: Int
    @Environment(\.look) private var look
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("How you spoke").font(.inter(12.5, .medium)).foregroundStyle(look.muted)
            GeometryReader { g in
                HStack(spacing: 3) {
                    Capsule().fill(look.signal).frame(width: max(4, (g.size.width - 3) * CGFloat(n.arabic) / 100))
                    Capsule().fill(look.paper.opacity(0.28))
                }
            }
            .frame(height: 9)
            HStack {
                Text("Arabic").foregroundStyle(look.paper) + Text("  \(n.arabic)%").foregroundStyle(look.muted)
                Spacer()
                Text("English").foregroundStyle(look.paper) + Text("  \(100 - n.arabic)%").foregroundStyle(look.muted)
            }
            .font(.inter(12.5, .medium))
            Line()
            VStack(alignment: .leading, spacing: 5) {
                if !n.top.isEmpty { Text("Most in ").foregroundStyle(look.muted) + Text(n.top).foregroundStyle(look.paper) }
                Text("Knows ").foregroundStyle(look.muted) + Text("\(known)").foregroundStyle(look.paper) + Text(" of your words").foregroundStyle(look.muted)
            }
            .font(.inter(12.5, .medium))
            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity, alignment: .top).card(look, 14)
    }
}

// MARK: - The last ones

struct Recent: View {
    @ObservedObject var store: Store
    @Environment(\.look) private var look
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                Text("Recent").font(.inter(16, .semibold)).foregroundStyle(look.paper)
                Spacer()
                Button("See all") { store.go(.history) }.buttonStyle(.plain).font(.inter(12.5, .medium)).foregroundStyle(look.paper)
            }
            .shadow(color: look.ink.opacity(0.8), radius: 6)
            VStack(spacing: 0) {
                ForEach(Array(store.records.prefix(6).enumerated()), id: \.element.id) { i, r in
                    if i > 0 { Line().padding(.horizontal, 12) }
                    RecentRow(store: store, r: r, first: i == 0)
                }
            }
            .card(look, 14, pad: 6)
        }
    }
}

/// Bars in place of words, never the words blurred: a blur can be read back from a video.
struct Covered: View {
    let id: String
    var lines = 1, bars = 5
    @Environment(\.look) private var look
    var body: some View {
        let seed = Int(id.unicodeScalars.reduce(UInt64(14_695_981_039_346_656_037)) { ($0 ^ UInt64($1.value)) &* 1_099_511_628_211 } >> 20)
        VStack(alignment: .leading, spacing: 9) {
            ForEach(0..<lines, id: \.self) { l in
                HStack(spacing: 6) {
                    ForEach(0..<bars, id: \.self) { i in
                        Capsule().fill(look.paper.opacity(0.16)).frame(width: CGFloat(26 + (seed >> (i * 7 + l * 3)) % 52), height: 8)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement().accessibilityLabel("Hidden")
    }
}

struct RecentRow: View {
    @ObservedObject var store: Store
    let r: Record
    let first: Bool
    @Environment(\.look) private var look
    @State private var over = false
    var body: some View {
        let hidden = store.covers(r), big = !hidden && (first || store.shown == r.id)
        HStack(alignment: big ? .top : .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(r.at, format: .dateTime.hour().minute()).font(.inter(12, .medium).monospacedDigit()).foregroundStyle(look.paper)
                Text(r.app).font(.inter(11.5)).foregroundStyle(look.muted).lineLimit(1)
            }
            .frame(width: 74, alignment: .leading)
            if hidden {
                Button { store.show(r) } label: { Covered(id: r.id).padding(.vertical, 5).contentShape(Rectangle()) }
                    .buttonStyle(.plain).help("Show this one").accessibilityLabel("Hidden. Show this one")
            } else {
                Button { store.go(.history, showing: r.id) } label: {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(r.failed ? "Could not read this one. Open it to try again" : r.nowEnglish.isEmpty ? r.nowSaid : r.nowEnglish)
                            .font(.inter(big ? 14 : 13, .medium)).lineSpacing(3).foregroundStyle(look.paper).lineLimit(big ? 3 : 1)
                            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                        if big, !r.failed {
                            Text(r.nowSaid).font(.arabic(13)).lineSpacing(3).foregroundStyle(look.muted).lineLimit(2)
                                .frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, .rightToLeft)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).help("Open it")
            }
            HStack(spacing: 2) {
                if !hidden {
                    if r.over == nil, !r.failed, over || big {
                        Button("Fix a word") { store.box = .fix(r.id) }.buttonStyle(Pressable()).fixedSize()
                    }
                    PlayButton(id: r.id)
                    if store.shown == r.id { IconButton("eye.slash", "Hide it") { store.show(r) } }
                } else if over {
                    IconButton("eye", "Show this one") { store.show(r) }
                }
                if !r.failed { IconButton("doc.on.doc", "Copy") { store.copy(r.nowEnglish) } }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, big ? 13 : 8)
        .background(look.paper.opacity(over ? 0.05 : 0), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .contentShape(Rectangle()).onHover { over = $0 }
    }
}
