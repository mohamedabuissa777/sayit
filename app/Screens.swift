// The window: Home, History, Words, Settings, and the "Fix a word" box.
import AVFoundation
import AppKit
import SwiftUI

struct Main: View {
    @ObservedObject var store: Store
    var body: some View {
        if let f = store.first { FirstRunView(f: f, store: store).transition(.opacity) } else { rooms }
    }
    private var rooms: some View {
        ZStack {
            Backdrop(cover: store.where_ == .home ? 0.14 : 0.66)
            HStack(spacing: 0) {
                Side(store: store).frame(width: 216)
                Group {
                    switch store.where_ {
                    case .home: Home(store: store)
                    case .history: History(store: store)
                    case .words: WordsPage(store: store)
                    case .settings: SettingsPage(store: store)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if store.box != .none {
                Color.black.opacity(0.55).onTapGesture { store.box = .none }.transition(.opacity)
                Group {
                    switch store.box {
                    case .fix(let id): if let r = store.record(id) { FixBox(store: store, record: r, editing: nil).id(id) }
                    case .word(let w): FixBox(store: store, record: nil, editing: w).id(w?.id ?? "new")
                    case .none: EmptyView()
                    }
                }
                .transition(.scale(scale: 0.97).combined(with: .opacity))
            }
            if !store.toast.isEmpty {
                VStack {
                    Spacer()
                    HStack(spacing: 8) {
                        Circle().fill(store.look.signal).frame(width: 7, height: 7)
                        Text(store.toast).font(.inter(12.5, .medium)).foregroundStyle(store.look.paper)
                    }
                    .padding(.horizontal, 14).frame(height: 34).background(store.look.raised, in: Capsule())
                    .lifted(store.look, 17, deep: true).padding(.bottom, 22)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity)).allowsHitTesting(false)
            }
        }
        .background { Button("") { store.hiding.toggle(); store.say(store.hiding ? "Hidden again" : "Everything shows. ⇧⌘H hides it") }.keyboardShortcut("h", modifiers: [.command, .shift]).opacity(0).accessibilityHidden(true) }
        .ignoresSafeArea()
        .animation(.easeOut(duration: 0.14), value: store.shown)
        .animation(.spring(duration: 0.24, bounce: 0.12), value: store.box)
        .animation(.spring(duration: 0.24, bounce: 0.12), value: store.toast)
        .animation(.easeOut(duration: 0.16), value: store.where_)
        .environment(\.look, store.look)
        .environment(\.colorScheme, store.look.light ? .light : .dark)
        .tint(store.look.signal)
        .frame(minWidth: 940, minHeight: 620)
    }
}

// MARK: - Sidebar

struct Side: View {
    @ObservedObject var store: Store
    @Environment(\.look) private var look
    private let items: [(Store.Place, String, String)] = [
        (.home, "Home", "house"), (.history, "History", "clock"), (.words, "Words", "character.book.closed"), (.settings, "Settings", "slider.horizontal.3"),
    ]
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Mark().frame(width: 20, height: 16)
                Text("Sayit").font(.inter(17, .semibold)).tracking(-0.3).foregroundStyle(look.paper)
            }
            .padding(.leading, 10).padding(.top, 50).padding(.bottom, 18)
            ForEach(items, id: \.0) { i in SideRow(title: i.1, symbol: i.2, on: store.where_ == i.0) { store.go(i.0) } }
            Spacer()
            VStack(alignment: .leading, spacing: 10) {
                Micro("Write it in")
                Pick(value: $store.mode, options: [(.english, "English"), (.spoken, "As spoken")])
                    .help(store.keys.mods.contains(.shift) ? "" : "Hold Shift with \(store.keys.name) to use the other one once")
                HStack(spacing: 5) {
                    Circle().fill(store.hearing.isEmpty ? look.signal : look.amber).frame(width: 7, height: 7)
                    if !store.hearing.isEmpty { Text(store.hearing).font(.inter(11.5, .medium)).foregroundStyle(look.paper).lineLimit(1).minimumScaleFactor(0.8).help(EarFetch.shared.line) }
                    else if store.keys.short.count < 4 { Text("Ready").font(.inter(11.5, .medium)).foregroundStyle(look.paper) }
                    Spacer(minLength: 0)
                    Button { store.go(.settings) } label: { Caps(store.keys.short) }.buttonStyle(.plain).help("Change the keys")
                }
            }
            .padding(12).background(look.paper.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(look.paper.opacity(0.07)))
        }
        .padding(.horizontal, 10).padding(.bottom, 12)
        .frame(maxHeight: .infinity).background(look.ink.opacity(0.80))
        .overlay(alignment: .trailing) { Rectangle().fill(look.paper.opacity(0.07)).frame(width: 1) }
    }
}

struct SideRow: View {
    @Environment(\.look) private var look
    let title: String, symbol: String, on: Bool
    let go: () -> Void
    @State private var over = false
    var body: some View {
        Button(action: go) {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 13, weight: .medium)).frame(width: 18).foregroundStyle(on ? look.signal : look.muted)
                Text(title).font(.inter(13, on ? .semibold : .regular)).foregroundStyle(look.paper.opacity(on ? 1 : 0.86))
                Spacer()
            }
            .padding(.horizontal, 10).frame(height: 34)
            .background(look.paper.opacity(on ? 0.10 : over ? 0.05 : 0), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { over = $0 }.accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The mark: a voice turning into a line of text.
struct Mark: View {
    @Environment(\.look) private var look
    var color: Color?
    var body: some View {
        GeometryReader { g in
            let w = g.size.width / 9
            HStack(alignment: .center, spacing: w) {
                ForEach(Array([0.45, 1.0, 0.7, 0.3].enumerated()), id: \.offset) { _, h in
                    Capsule().fill(color ?? look.signal).frame(width: w * 1.4, height: g.size.height * h)
                }
            }
            .frame(width: g.size.width, height: g.size.height)
        }
    }
}

struct Head<Tools: View>: View {
    @Environment(\.look) private var look
    let title: String, sub: String
    @ViewBuilder let tools: () -> Tools
    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.inter(24, .semibold)).tracking(-0.5).foregroundStyle(look.paper)
                Text(sub).font(.inter(12.5)).foregroundStyle(look.paper.opacity(0.82))
            }
            Spacer()
            tools()
        }
        .padding(.horizontal, 24).padding(.top, 26).padding(.bottom, 18)
    }
}

struct Learned: View {
    @Environment(\.look) private var look
    var body: some View {
        Micro("Learned", look.signal).padding(.horizontal, 8).frame(height: 19)
            .overlay(Capsule().strokeBorder(look.signal.opacity(0.35)))
    }
}

// MARK: - History

struct Entry: View {
    @Environment(\.look) private var look
    let r: Record
    let on: Bool
    var covered = false
    let go: () -> Void
    @State private var over = false
    var body: some View {
        Button(action: go) {
            VStack(alignment: .leading, spacing: 5) {
                if covered { Covered(id: r.id, bars: 4).padding(.vertical, 5).clipped() } else {
                    Text(r.failed ? "Could not read this one. Open it to try again" : r.nowEnglish.isEmpty ? r.nowSaid : r.nowEnglish).font(.inter(13, .medium)).lineSpacing(2).foregroundStyle(look.paper)
                        .lineLimit(2).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack(spacing: 6) {
                    Text(r.at, format: .dateTime.hour().minute())
                    Text(r.app).lineLimit(1)
                    Spacer()
                    if r.fixed { Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(look.signal).help("You corrected this one") }
                }
                .font(.inter(11)).foregroundStyle(look.muted)
            }
            .padding(12)
            .background(look.paper.opacity(on ? 0.11 : over ? 0.05 : 0), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { over = $0 }
    }
}

struct History: View {
    @ObservedObject var store: Store
    @Environment(\.look) private var look
    @State private var search = ""

    private var found: [Record] {
        let q = search.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? store.records : store.records.filter {
            $0.nowEnglish.localizedCaseInsensitiveContains(q) || $0.nowSaid.localizedCaseInsensitiveContains(q) || $0.app.localizedCaseInsensitiveContains(q)
        }
    }
    private var days: [(String, [Record])] {
        var out: [(String, [Record])] = []
        for r in found {
            let c = Calendar.current
            let d = c.isDateInToday(r.at) ? "Today" : c.isDateInYesterday(r.at) ? "Yesterday" : r.at.formatted(.dateTime.weekday(.wide).day().month(.wide))
            if out.last?.0 == d { out[out.count - 1].1.append(r) } else { out.append((d, [r])) }
        }
        return out
    }

    var body: some View {
        VStack(spacing: 0) {
            Head(title: "History", sub: "What you said, and what was written") {
                Field("Search what you said", $search, icon: "magnifyingglass").frame(width: 260)
            }
            HStack(alignment: .top, spacing: 12) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(days, id: \.0) { d in
                            Micro(d.0).padding(.leading, 12).padding(.top, 14).padding(.bottom, 6)
                            ForEach(d.1) { r in Entry(r: r, on: r.id == store.picked, covered: store.covers(r)) { store.go(.history, showing: r.id) } }
                        }
                        if found.isEmpty {
                            Text(search.isEmpty ? "Nothing yet. Press \(store.keys.name) and talk." : "Nothing matches “\(search)”.")
                                .font(.inter(12.5)).foregroundStyle(look.muted).padding(16)
                        }
                    }
                    .padding(6)
                }
                .frame(width: 290).frame(maxHeight: .infinity).panel(look)
                Group {
                    if let r = store.record(store.picked), store.covers(r) {
                        VStack(spacing: 14) {
                            Image(systemName: "eye.slash").font(.system(size: 20, weight: .medium)).foregroundStyle(look.muted)
                            Text("Click one to see it, only that one shows").font(.inter(13.5, .medium)).foregroundStyle(look.paper)
                            HStack(spacing: 8) {
                                Button("Show this one") { store.show(r) }.buttonStyle(Pressable())
                                Button { store.copy(r.nowEnglish) } label: { Label("Copy", systemImage: "doc.on.doc") }.buttonStyle(Pressable())
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if let r = store.record(store.picked) {
                        Detail(store: store, r: r).id("\(r.id)\(r.nowEnglish.hashValue)\(r.nowSaid.hashValue)")
                    } else {
                        Text("Pick one on the left.").font(.inter(13)).foregroundStyle(look.muted).frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity).panel(look)
            }
            .padding(.horizontal, 24).padding(.bottom, 24)
        }
    }
}

extension View {
    /// The reading surface inside a page.
    func panel(_ look: Look) -> some View {
        background((look.light ? look.raised : look.surface).opacity(0.93), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous)).lifted(look, 12)
    }
}

struct Detail: View {
    @ObservedObject var store: Store
    let r: Record
    @Environment(\.look) private var look
    @State private var said: String
    @State private var english: String
    @State private var note: String
    @State private var busy = false
    @State private var sure = false

    init(store: Store, r: Record) {
        self.store = store
        self.r = r
        _said = State(initialValue: r.nowSaid)
        _english = State(initialValue: r.nowEnglish)
        _note = State(initialValue: r.note)
    }
    private var changed: Bool { said != r.nowSaid || english != r.nowEnglish || note != r.note || r.nowEnglish.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(r.at, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()).font(.inter(13, .semibold)).foregroundStyle(look.paper)
                if r.fixed { Learned() }
                Spacer()
                if r.fixed { IconButton("arrow.uturn.backward", "Forget this correction") { store.forget(r) } }
                IconButton("trash", "Delete") { sure = true }
                    .confirmationDialog("Delete this one and its recording?", isPresented: $sure) { Button("Delete", role: .destructive) { store.delete(r) } }
            }
            .padding(.leading, 20).padding(.trailing, 12).frame(height: 50)
            Line()
            if r.failed {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Could not read this one").font(.inter(16, .semibold)).foregroundStyle(look.paper)
                    Text("Your recording is safe. Hear it, or let Sayit read it again.").font(.inter(13)).foregroundStyle(look.muted)
                    HStack(spacing: 10) {
                        Button("Try again") {
                            busy = true
                            store.readAgain(r) { _, m in
                                busy = false
                                store.say(m)
                            }
                        }
                        .buttonStyle(Pressable(kind: .main)).disabled(busy)
                        if busy { ProgressView().controlSize(.small) }
                        Spacer()
                        Player(id: r.id)
                    }
                }
                .padding(20)
                Spacer()
            } else if let old = r.over {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        Micro("You asked")
                        Read(text: r.heard)
                        Micro("It was").padding(.top, 10)
                        Read(text: old, quiet: true)
                        Micro("Now").padding(.top, 10)
                        Read(text: r.wrote)
                        HStack(spacing: 8) {
                            Button { store.copy(r.wrote) } label: { Label("Copy the new one", systemImage: "doc.on.doc") }.buttonStyle(Pressable())
                            Button { store.copy(old, "The old text is copied") } label: { Label("Copy the old one", systemImage: "arrow.uturn.backward") }.buttonStyle(Pressable())
                            Spacer()
                            Player(id: r.id)
                        }
                        .padding(.top, 8)
                    }
                    .padding(20)
                }
            } else {
            VStack(alignment: .leading, spacing: 8) {
                Micro("You said")
                Page(text: $said, arabic: true).frame(minHeight: 84)
                HStack {
                    Micro(r.mode == "spoken" ? "Sayit wrote" : "In English")
                    Spacer()
                }
                .padding(.top, 8)
                Page(text: $english, arabic: r.mode == "spoken").frame(minHeight: 84)
                HStack(spacing: 8) {
                    Button { store.box = .fix(r.id) } label: { Label("Fix a word", systemImage: "text.badge.checkmark") }.buttonStyle(Pressable())
                    Button { store.copy(english) } label: { Label("Copy", systemImage: "doc.on.doc") }.buttonStyle(Pressable())
                    Spacer()
                    Player(id: r.id)
                }
                .padding(.top, 4)
                Micro("What you mean when you say that").padding(.top, 12)
                Field("Arabic or English. “الشيت” means the Clay table", $note, lines: 3)
                HStack(spacing: 10) {
                    Text([r.app, r.length > 0 ? "\(Int(r.length.rounded())) seconds" : "", "\(r.words) words"].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.inter(11.5)).foregroundStyle(look.muted)
                    Spacer()
                    if busy { ProgressView().controlSize(.small) }
                    Button("Save and learn") {
                        busy = true
                        store.teach(r, said: said, english: english, note: note) { _, m in
                            busy = false
                            store.say(m)
                        }
                    }
                    .buttonStyle(Pressable(kind: .main)).disabled(!changed || busy).keyboardShortcut("s")
                }
                .padding(.top, 10)
            }
            .padding(20)
            }
        }
    }
}

/// A text to read and copy from, right to left when it is Arabic.
struct Read: View {
    @Environment(\.look) private var look
    let text: String
    var quiet = false
    var body: some View {
        let arabic = text.unicodeScalars.first { $0.properties.isAlphabetic }.map { (0x600...0x6FF).contains($0.value) } ?? false
        Text(text).font(arabic ? .arabic(15) : .inter(14)).lineSpacing(4).foregroundStyle(quiet ? look.muted : look.paper).textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, arabic ? .rightToLeft : .leftToRight)
            .padding(12).well(look, 10)
    }
}

/// One recording plays at a time, wherever they pressed play.
final class Sound: NSObject, ObservableObject, AVAudioPlayerDelegate {
    static let shared = Sound()
    @Published private(set) var id: String?
    @Published private(set) var playing = false
    @Published private(set) var at = 0.0
    private(set) var length = 0.0
    private var player: AVAudioPlayer?
    private var tick: Timer?

    func press(_ new: String) {
        if id == new, let p = player { p.isPlaying ? p.pause() : { p.play() }() } else {
            player?.stop()
            player = try? AVAudioPlayer(contentsOf: place("audio/\(new)"))
            player?.delegate = self
            id = new
            length = player?.duration ?? 0
            player?.play()
        }
        now()
    }
    /// The microphone must never hear their own old voice.
    func stop() {
        player?.stop()
        player = nil
        id = nil
        now()
    }
    private func now() {
        playing = player?.isPlaying ?? false
        at = player?.currentTime ?? 0
        tick?.invalidate()
        tick = playing ? Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in self?.at = self?.player?.currentTime ?? 0 } : nil
    }
    func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully ok: Bool) { now() }

    static func has(_ id: String) -> Bool { FileManager.default.fileExists(atPath: place("audio/\(id)").path) }
}

struct PlayButton: View {
    @Environment(\.look) private var look
    @ObservedObject private var sound = Sound.shared
    let id: String
    var body: some View {
        let on = sound.id == id && sound.playing
        if Sound.has(id) { IconButton(on ? "pause.fill" : "play.fill", on ? "Pause" : "Hear what you said", tint: on ? look.signal : nil) { sound.press(id) } }
    }
}

struct Player: View {
    @Environment(\.look) private var look
    @ObservedObject private var sound = Sound.shared
    let id: String
    var body: some View {
        if Sound.has(id) {
            let mine = sound.id == id
            HStack(spacing: 8) {
                PlayButton(id: id)
                Capsule().fill(look.paper.opacity(0.12)).frame(width: 90, height: 3).overlay(alignment: .leading) {
                    Capsule().fill(look.signal).frame(width: mine ? 90 * sound.at / max(sound.length, 0.1) : 0, height: 3)
                }
                if mine { Text("\(Int((sound.playing ? sound.at : sound.length).rounded()))s").font(.inter(11).monospacedDigit()).foregroundStyle(look.muted) }
            }
        }
    }
}

// MARK: - Words

struct WordsPage: View {
    @ObservedObject var store: Store
    @Environment(\.look) private var look
    @State private var search = ""
    private var found: [Word] {
        let q = search.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? store.words : store.words.filter { w in
            ([w.word, w.note] + w.heard.map(\.text)).contains { $0.localizedCaseInsensitiveContains(q) }
        }
    }
    private var taught: [Record] { store.records.filter(\.fixed) }

    var body: some View {
        VStack(spacing: 0) {
            Head(title: "Words", sub: "Names and terms it should get right") {
                Field("Search", $search, icon: "magnifyingglass").frame(width: 180)
                Button { store.box = .word(nil) } label: { Label("Add a word", systemImage: "plus") }.buttonStyle(Pressable(kind: .main))
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(found.enumerated()), id: \.element.id) { i, w in
                        if i > 0 { Line().padding(.horizontal, 14) }
                        WordRow(store: store, w: w)
                    }
                    if found.isEmpty { Text("No word matches.").font(.inter(12.5)).foregroundStyle(look.muted).padding(18) }
                    if !taught.isEmpty, search.isEmpty {
                        Micro("What you taught it · \(taught.count)").padding(.leading, 14).padding(.top, 26).padding(.bottom, 8)
                        ForEach(Array(taught.enumerated()), id: \.element.id) { i, r in
                            if i > 0 { Line().padding(.horizontal, 14) }
                            HStack(alignment: .top, spacing: 12) {
                                if store.covers(r) {
                                    Button { store.show(r) } label: { Covered(id: r.id).padding(.vertical, 6).contentShape(Rectangle()) }.buttonStyle(.plain).help("Show this one")
                                } else {
                                  VStack(alignment: .leading, spacing: 4) {
                                    Text(r.nowEnglish).font(.inter(13, .medium)).foregroundStyle(look.paper).lineLimit(2)
                                    Text(r.note.isEmpty ? "Before: \(r.wrote)" : r.note).font(.inter(12)).foregroundStyle(look.muted).lineLimit(2)
                                  }
                                }
                                Spacer()
                                IconButton("pencil", "Open it") { store.go(.history, showing: r.id) }
                                IconButton("trash", "Forget it") { store.forget(r) }
                            }
                            .padding(.horizontal, 14).padding(.vertical, 12)
                        }
                    }
                }
                .padding(8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).panel(look).padding(.horizontal, 24).padding(.bottom, 24)
        }
    }
}

struct WordRow: View {
    @ObservedObject var store: Store
    let w: Word
    @Environment(\.look) private var look
    @State private var over = false
    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(w.word).font(.inter(13.5, .semibold)).foregroundStyle(look.paper)
                if !w.note.isEmpty { Text(w.note).font(.inter(12)).foregroundStyle(look.muted).lineLimit(1) }
            }
            .frame(width: 210, alignment: .leading)
            Flow(gap: 5) {
                ForEach(w.heard) { h in
                    HStack(spacing: 4) {
                        Text(h.text).font(.arabic(12)).foregroundStyle(look.paper.opacity(0.9))
                        if h.always { Text("always").font(.inter(10, .medium)).foregroundStyle(look.signal) }
                    }
                    .padding(.horizontal, 8).frame(height: 23).background(look.paper.opacity(0.07), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
            }
            HStack(spacing: 0) {
                IconButton("pencil", "Change") { store.box = .word(w) }
                IconButton("trash", "Delete") { store.delete(w) }
            }
            .opacity(over ? 1 : 0.35)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(look.paper.opacity(over ? 0.04 : 0), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .contentShape(Rectangle()).onHover { over = $0 }
    }
}

// MARK: - Fix a word

struct FixBox: View {
    @ObservedObject var store: Store
    let record: Record?
    let editing: Word?
    @Environment(\.look) private var look
    @State private var marked: Set<Int> = []
    @State private var right: String
    @State private var heard: [Word.Heard]
    @State private var note: String
    @State private var busy = false
    private let parts: [String]

    init(store: Store, record: Record?, editing: Word?, marked: Set<Int> = [], right: String = "") {
        self.store = store
        self.record = record
        self.editing = editing
        parts = record?.nowSaid.split(whereSeparator: \.isWhitespace).map(String.init) ?? []
        _right = State(initialValue: editing?.word ?? right)
        _heard = State(initialValue: editing?.heard.isEmpty == false ? editing!.heard : [.init(text: "")])
        _note = State(initialValue: editing?.note ?? "")
        _marked = State(initialValue: marked)
        if !marked.isEmpty { _heard = State(initialValue: [.init(text: marked.sorted().map { Self.bare(parts[$0]) }.joined(separator: " "))]) }
    }

    /// The word without the comma or full stop stuck to it.
    static func bare(_ s: String) -> String { s.trimmingCharacters(in: CharacterSet.punctuationCharacters.union(.symbols)) }

    /// About how many lines the words need in the box.
    private var chipRows: CGFloat {
        var rows: CGFloat = 1, x: CGFloat = 0
        for p in parts {
            let w = (p as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 14)]).width + 20
            if x > 0, x + w > 466 { rows += 1; x = 0 }
            x += w + 6
        }
        return rows
    }

    private var ready: Bool {
        !right.trimmingCharacters(in: .whitespaces).isEmpty && (record == nil || !marked.isEmpty)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(record != nil ? "Fix a word" : editing == nil ? "Add a word" : "Change a word").font(.inter(18, .semibold)).tracking(-0.3).foregroundStyle(look.paper)
            Text(record != nil ? "Click what it heard wrong, then type what you said." : "Say how it should be written, and how it comes out wrong.")
                .font(.inter(13)).foregroundStyle(look.muted).padding(.top, 5)
            if record != nil {
                ScrollView {
                    Flow {
                        ForEach(Array(parts.enumerated()), id: \.offset) { i, p in
                            let on = marked.contains(i)
                            Button { mark(i) } label: {
                                Text(p).font(.arabic(14)).foregroundStyle(on ? (look.light ? look.raised : look.ink) : look.paper)
                                    .padding(.horizontal, 10).frame(height: 29)
                                    .background(on ? look.signal : look.paper.opacity(0.07), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(look.paper.opacity(on ? 0 : 0.10)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .environment(\.layoutDirection, .rightToLeft).padding(12)
                }
                .frame(height: min(chipRows * 35 + 19, 168)).well(look, 12).padding(.top, 16)
                .animation(.easeOut(duration: 0.08), value: marked)
            }
            name("Should be")
            Field("The right word", $right)
            name("Heard as")
            VStack(spacing: 8) {
                ForEach($heard) { $h in
                    HStack(spacing: 8) {
                        Field("What it wrote instead", $h.text)
                        Pick(value: $h.always, options: [(false, "When it fits"), (true, "Always")]).frame(width: 178)
                        IconButton("xmark", "Remove") { heard.removeAll { $0.id == h.id } }.opacity(heard.count > 1 ? 1 : 0.3).disabled(heard.count < 2)
                    }
                }
            }
            Button { heard.append(.init(text: "")) } label: { Label("Add another", systemImage: "plus") }.buttonStyle(Pressable(kind: .ghost)).padding(.leading, -12).padding(.top, 4)
            name("What it is, if you like").padding(.top, -8)
            Field("Example: our project manager", $note)
            Text("It uses this to tell when you mean this word.").font(.inter(12)).foregroundStyle(look.muted).padding(.top, 7)
            HStack(spacing: 8) {
                Spacer()
                if busy { ProgressView().controlSize(.small) }
                Button("Cancel") { store.box = .none }.buttonStyle(Pressable()).keyboardShortcut(.cancelAction)
                Button(record != nil ? "Save and fix" : "Save", action: save).buttonStyle(Pressable(kind: .main)).keyboardShortcut(.defaultAction).disabled(!ready || busy)
            }
            .padding(.top, 20)
        }
        .padding(24).frame(width: 540)
        .background(look.light ? look.raised : look.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .lifted(look, 18, deep: true)
    }

    private func name(_ s: String) -> some View {
        Text(s).font(.inter(12, .medium)).foregroundStyle(look.paper.opacity(0.85)).padding(.top, 16).padding(.bottom, 7)
    }

    private func mark(_ i: Int) {
        if marked.contains(i) { marked.remove(i) } else {
            // Neighbours make one phrase. A far word starts a new choice.
            if !marked.isEmpty, !marked.contains(i - 1), !marked.contains(i + 1) { marked = [] }
            marked.insert(i)
        }
        if heard.isEmpty { heard = [.init(text: "")] }
        heard[0].text = marked.sorted().map { Self.bare(parts[$0]) }.joined(separator: " ")
    }

    private func save() {
        let right = right.trimmingCharacters(in: .whitespacesAndNewlines)
        let ways = heard.map { Word.Heard(id: $0.id, text: $0.text.trimmingCharacters(in: .whitespacesAndNewlines), always: $0.always) }
            .filter { !$0.text.isEmpty && $0.text != right }
        store.save(Word(id: editing?.id ?? UUID().uuidString, word: right, heard: ways, note: note.trimmingCharacters(in: .whitespacesAndNewlines)))
        guard let r = record else {
            store.box = .none
            store.say("Saved \(right)")
            return
        }
        busy = true
        store.teach(r, said: Self.swap(parts, marked, right), english: r.nowEnglish, note: r.note) { ok, m in
            busy = false
            store.box = .none
            store.say(ok ? "Saved \(right). The fixed text is copied" : "Saved \(right). \(m)")
        }
    }

    /// The sentence with the marked words replaced, keeping the punctuation around them.
    static func swap(_ parts: [String], _ marked: Set<Int>, _ right: String) -> String {
        guard let a = marked.min(), let b = marked.max() else { return parts.joined(separator: " ") }
        let head = parts[a].prefix { !$0.isLetter && !$0.isNumber }
        let tail = String(parts[b].reversed().prefix { !$0.isLetter && !$0.isNumber }.reversed())
        return (parts[..<a] + [head + right + tail] + parts[(b + 1)...]).joined(separator: " ")
    }
}

// MARK: - Settings

struct SettingsPage: View {
    @ObservedObject var store: Store
    @Environment(\.look) private var look
    var body: some View {
        VStack(spacing: 0) {
            Head(title: "Settings", sub: "Make it yours") { EmptyView() }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 14) {
                        Micro("Look")
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 12) {
                            ForEach(Look.all) { l in LookTile(l: l, on: l.id == store.look.id) { store.look = l } }
                        }
                    }
                    .padding(18).panel(look)
                    KeysCard(store: store)
                    VStack(spacing: 0) {
                        row("Who writes", store.brainNote.isEmpty ? "Your own account. Only the words go there, your voice stays on this Mac" : store.brainNote) {
                            HStack(spacing: 12) {
                                if !store.brainNote.isEmpty { Linking(store: store) }
                                Pick(value: $store.brain, options: Brain.allCases.map { ($0, $0.name) }).frame(width: 190)
                            }
                        }
                        Line()
                        if store.brain == .claude {
                            row("Best writer", "Claude Opus understands you better than Sonnet. Every talk uses about twice as much of your Claude plan") { Toggle("", isOn: $store.best) }
                            Line()
                        }
                        row("Only my voice in loud places", store.voiceFrom.map { "In a cafe it turns other people down. It knows your voice from \($0.formatted(.dateTime.day().month(.wide)))" }
                            ?? "Talk for 10 seconds in a quiet place, then press Learn my voice") {
                            HStack(spacing: 12) {
                                Button(store.voiceFrom == nil ? "Learn my voice" : "Learn it again") { store.learnVoice() }.buttonStyle(Pressable())
                                    .help("Uses your last talk. It stays on this Mac")
                                if store.voiceFrom != nil { Toggle("", isOn: $store.onlyMe) }
                            }
                        }
                        Line()
                        row("Pause music and videos while I talk", "They go on when you are done. Only what was playing") { Toggle("", isOn: $store.pauses) }
                        Line()
                        row("Keep what I said hidden", "Click one to see it, only that one shows. ⇧⌘H turns this on and off") { Toggle("", isOn: $store.hiding) }
                        Line()
                        row("Change a text by voice", "Select it in any app, talk, and it is rewritten in place. That text goes to \(store.brain.name)") { Toggle("", isOn: $store.canEdit) }
                        Line()
                        row("Show a card after I talk", "Top right, for 8 seconds. Everything is in History anyway") { Toggle("", isOn: $store.showCard) }
                        Line()
                        row("Open Sayit when the Mac starts", "It waits in the menu bar") {
                            Toggle("", isOn: Binding(get: { store.opensAtLogin }, set: { store.opensAtLogin = $0 }))
                        }
                        if Fresh.page != nil { Line(); NewVersions(fresh: .shared) { row("New versions", $0, $1) } }
                    }
                    .padding(.horizontal, 18).padding(.vertical, 4).panel(look)
                    VStack(alignment: .leading, spacing: 10) {
                        Micro("About you")
                        Field("Your name", $store.name).frame(width: 260)
                        Text("It reads this before it writes, so it knows your work. Leave it empty and Sayit writes it after a dozen talks, from what you said.").font(.inter(12)).foregroundStyle(look.muted)
                        Page(text: $store.about, arabic: false).frame(height: 104)
                            .onChange(of: store.about) { _, _ in store.saveAbout() }
                    }
                    .padding(18).panel(look)
                    Text("Your voice stays on this Mac. Only the words go to \(store.brain.name), through your own login.")
                        .font(.inter(12)).foregroundStyle(look.paper.opacity(0.9)).shadow(color: look.ink, radius: 6).padding(.leading, 4)
                }
                .padding(.horizontal, 24).padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
        }
    }

    /// One press links the AI: the maker's program comes when it is missing, and the browser opens for the sign-in.
    private struct Linking: View {
        @ObservedObject var store: Store
        @ObservedObject private var link = Link.shared
        var body: some View {
            switch link.at(store.brain) {
            case .getting, .signing: HStack(spacing: 8) { ProgressView().controlSize(.small); Text(link.at(store.brain) == .getting ? "Getting it…" : "Your browser is open").font(.inter(12)) }
            default:
                Button(store.brainNote.contains("signed") ? "Sign in" : "Link \(store.brain.name)") {
                    let b = store.brain
                    link.done = { _ in FirstRun.askAgain(b); store.brain = b }
                    link.start(b)
                }
                .buttonStyle(Pressable(kind: .main))
            }
        }
    }

    /// Only in the released app: what is new, a button to get it, and the switch for the daily look.
    private struct NewVersions<R: View>: View {
        @ObservedObject var fresh: Fresh
        let row: (String, () -> AnyView) -> R
        var body: some View {
            row(fresh.line) {
                AnyView(HStack(spacing: 12) {
                    switch fresh.state {
                    case .new(let v): Button("Update to \(v)") { (NSApp.delegate as? App)?.update() }.buttonStyle(Pressable(kind: .main))
                    case .looking, .getting: ProgressView().controlSize(.small)
                    default: Button("Look now") { fresh.look() }.buttonStyle(Pressable())
                    }
                    Toggle("", isOn: $fresh.daily).help("Once a day it asks GitHub for the number of the newest version. Nothing about you goes along")
                })
            }
        }
    }

    private func row<C: View>(_ t: String, _ s: String, @ViewBuilder _ c: () -> C) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(t).font(.inter(13, .medium)).foregroundStyle(look.paper)
                Text(s).font(.inter(12)).foregroundStyle(look.muted)
            }
            Spacer()
            c().toggleStyle(Switch())
        }
        .padding(.vertical, 13)
    }
}

/// The keys they talk with, and choosing others.
struct KeysCard: View {
    @ObservedObject var store: Store
    @Environment(\.look) private var look
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Keys to talk").font(.inter(13, .medium)).foregroundStyle(look.paper)
                    Text(store.choosing ? "One key, a few together, or keys with a letter. Esc keeps the old ones" : "Press once to start and once to finish, or hold while you talk")
                        .font(.inter(12)).foregroundStyle(look.muted)
                }
                Spacer()
                if store.choosing {
                    if store.showing.isEmpty { Text("Press the keys you want").font(.inter(12.5, .medium)).foregroundStyle(look.signal) } else { Caps(store.showing) }
                    Button("Cancel") { store.stopChoosing() }.buttonStyle(Pressable())
                } else {
                    Caps(store.keys.caps)
                    if store.keys != .usual { Button("Reset") { store.use(.usual) }.buttonStyle(Pressable(kind: .ghost)).help("Back to Control + Fn") }
                    Button("Change") { store.chooseKeys() }.buttonStyle(Pressable())
                }
            }
            if !store.keysNote.isEmpty {
                HStack(spacing: 10) {
                    Text(store.keysNote).font(.inter(12)).foregroundStyle(look.amber).fixedSize(horizontal: false, vertical: true)
                    if store.keys.mods == [.fn], !store.choosing {
                        Button("Keyboard settings") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!) }.buttonStyle(Pressable())
                    }
                }
                .padding(.top, 10)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 17).panel(look)
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(look.signal.opacity(store.choosing ? 0.7 : 0)))
        .onDisappear { store.stopChoosing() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in store.stopChoosing() }
    }
}

struct LookTile: View {
    @Environment(\.look) private var look
    let l: Look, on: Bool
    let go: () -> Void
    var body: some View {
        Button(action: go) {
            VStack(alignment: .leading, spacing: 7) {
                ZStack(alignment: .bottomLeading) {
                    Color.clear.overlay { if let p = Look.thumb(l.id) { Image(nsImage: p).resizable().aspectRatio(contentMode: .fill) } }
                        .frame(height: 78).clipped()
                    HStack(spacing: 4) {
                        Circle().fill(l.signal).frame(width: 9, height: 9)
                        Capsule().fill(l.paper).frame(width: 26, height: 4)
                    }
                    .padding(8).background(l.ink.opacity(0.9), in: RoundedRectangle(cornerRadius: 6, style: .continuous)).padding(7)
                }
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(on ? look.signal : look.paper.opacity(0.12), lineWidth: on ? 2 : 1))
                Text(l.name).font(.inter(12, on ? .semibold : .regular)).foregroundStyle(on ? look.paper : look.muted).padding(.leading, 2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}
