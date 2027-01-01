// Everything Sayit remembers, in plain files on this Mac: what they said, their words, and their corrections.
import AppKit
import ServiceManagement
import SwiftUI

struct Record: Identifiable, Equatable {
    let id: String  // the recording's file name
    let at: Date
    let app: String
    let mode: String
    let heard: String
    let wrote: String
    var length: Double = 0
    var reader: Reader? = nil  // who it was written for: in a browser the site matters, not the app
    var over: String? = nil  // the selected text it replaced, when they asked for a change
    var said: String? = nil
    var english: String? = nil
    var note = ""
    var nowSaid: String { said ?? heard }
    var nowEnglish: String { english ?? wrote }
    var fixed: Bool { english != nil }
    /// The ear gave up on this one. The recording is still here.
    var failed: Bool { heard.isEmpty && said == nil }
    var words: Int { nowEnglish.split(whereSeparator: \.isWhitespace).count }
}

struct Word: Codable, Identifiable, Equatable {
    struct Heard: Codable, Equatable, Identifiable {
        var id = UUID().uuidString
        var text: String
        var always = false
    }
    var id = UUID().uuidString
    var word: String
    var heard: [Heard]
    var note: String
}

// MARK: - Files

private let filesLock = NSLock()

func append(_ line: String, to url: URL) {
    filesLock.lock()
    defer { filesLock.unlock() }
    if let h = try? FileHandle(forWritingTo: url) {
        h.seekToEndOfFile()
        h.write(Data(line.utf8))
        try? h.close()
    } else {
        FileManager.default.createFile(atPath: url.path, contents: Data(line.utf8), attributes: [.posixPermissions: 0o600])
    }
}

func rows(_ file: String) -> [[String: Any]] {
    text(file).split(separator: "\n").map { object(String($0)) }.filter { !$0.isEmpty }
}

/// Rewrites a log without the lines that match.
func drop(from file: String, where gone: ([String: Any]) -> Bool) {
    filesLock.lock()
    defer { filesLock.unlock() }
    let keep = text(file).split(separator: "\n").filter { !gone(object(String($0))) }.map { $0 + "\n" }.joined()
    try? Data(keep.utf8).write(to: place(file), options: .atomic)
    try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: place(file).path)
}

// MARK: - Their words

enum Words {
    /// words.json, or on the first run the older words.txt.
    static func load() -> [Word] {
        if let d = try? Data(contentsOf: place("words.json")), let w = try? JSONDecoder().decode([Word].self, from: d) { return w }
        return text("rules/words.txt").split(separator: "\n").filter { !$0.hasPrefix("#") }.compactMap { l in
            let p = l.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard let w = p.first, !w.isEmpty else { return nil }
            let heard = p.count > 1 ? p[1].split(whereSeparator: { $0 == "," || $0 == "،" }).map { $0.trimmingCharacters(in: .whitespaces) } : []
            return Word(word: w, heard: heard.filter { !$0.isEmpty }.map { .init(text: $0) }, note: p.count > 2 ? p[2] : "")
        }
    }

    static func save(_ w: [Word]) {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        guard let d = try? e.encode(w) else { return }
        try? d.write(to: place("words.json"), options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: place("words.json").path)
    }

    static func forWriter() -> String {
        load().map { "\($0.word) | \($0.heard.map(\.text).joined(separator: ", ")) | \($0.note)" }.joined(separator: "\n")
    }

    /// The ones they set to "Always" change before the writer sees them. Whole words only.
    /// "اه" and "امم" are the sound of thinking, so they never see them. "اه" stays only when it clearly means yes:
    /// it opens the talk and they agree ("اه موافق"), or they tell what somebody answered ("قالي اه").
    static func still(_ s: String, first: Bool = true) -> String {
        let marks = CharacterSet(charactersIn: ".,،؟?!…؛;")
        func bare(_ w: Substring) -> String { w.trimmingCharacters(in: marks) }
        func sound(_ w: String) -> Bool { w.range(of: "^([اآأ]+ه+|[اآأ]{2,}ه*|[اأإ]?م{2,}|[Uu]+[hm]+m*|[Hh]mm+)$", options: .regularExpression) != nil }
        let agree: Set = ["طبعا", "طبعاً", "تمام", "موافق", "موافقة", "ماشي", "صح", "صحيح", "فعلا", "فعلاً", "عارف", "عارفة", "اكيد", "أكيد", "حاضر", "بالظبط", "شفته", "شفتها", "وصل", "وصلت", "وصلني", "خلصته", "خلصتها"]
        let told: Set = ["قال", "قالي", "قالت", "قالتلي", "قالولي", "قلت", "قلتله", "قلتلها", "قولت", "رد", "ردت"]
        let w = s.split(whereSeparator: \.isWhitespace)
        var out: [String] = []
        for (i, x) in w.enumerated() {
            let b = bare(x)
            if sound(b) {
                let next = i + 1 < w.count ? bare(w[i + 1]) : "", before = i > 0 ? bare(w[i - 1]) : ""
                let yes = !b.contains("م") && (w.count == 1 || (first && out.isEmpty && agree.contains(next)) || told.contains(before))
                if !yes {
                    // The full stop after it belongs to the sentence before it.
                    if let e = x.last, ".؟?!".contains(e), let l = out.last, let c = l.last, c.isLetter || c.isNumber { out[out.count - 1] = l + String(e) }
                    continue
                }
            }
            out.append(String(x))
        }
        return out.joined(separator: " ")
    }

    static func always(_ s: String, _ words: [Word]? = nil) -> String {
        var s = s
        for w in words ?? load() {
            for h in w.heard where h.always && !h.text.isEmpty {
                let p = "(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: h.text) + "(?![\\p{L}\\p{N}])"
                s = s.replacingOccurrences(of: p, with: NSRegularExpression.escapedTemplate(for: w.word),
                                           options: [.regularExpression, .caseInsensitive])
            }
        }
        return s
    }
}

extension Words {
    /// Every place one of their words may be hiding in what was heard, with the words around it, so each is decided alone.
    static func hints(_ s: String, _ words: [Word]? = nil) -> String {
        let n = s as NSString
        var out: [String] = []
        for w in words ?? load() {
            for h in w.heard where !h.always && !h.text.isEmpty {
                // The Arabic "the", "and", "to", "with" stick to the word: الكلاي، لكلاي، وكلاي
                let p = "(?<![\\p{L}\\p{N}])(?:[وفبلك]?(?:ال|لل|ل)?ـ?)?(" + NSRegularExpression.escapedPattern(for: h.text) + ")(?![\\p{L}\\p{N}])"
                guard let re = try? NSRegularExpression(pattern: p, options: .caseInsensitive) else { continue }
                let at = re.matches(in: s, range: NSRange(location: 0, length: n.length)).map { $0.range(at: 1) }
                if at.isEmpty { continue }
                let spots = at.enumerated().map { i, r -> String in
                    let before = n.substring(to: r.location).split(separator: " ").suffix(3).joined(separator: " ")
                    let after = n.substring(from: r.location + r.length).split(separator: " ").prefix(3).joined(separator: " ")
                    return "\(at.count > 1 ? "place \(i + 1): " : "")… \(before) [\(n.substring(with: r))] \(after) …"
                }
                out.append("- \"\(h.text)\" is either the plain word or \(w.word)\(w.note.isEmpty ? "" : " (\(w.note))"). \(spots.joined(separator: "  "))")
            }
        }
        return out.prefix(12).joined(separator: "\n")
    }
}

/// Their corrections as the writer reads them: the newest version of each, the last 40.
func lessons() -> String {
    var seen = Set<String>()
    var out: [String] = []
    for r in rows("lessons.jsonl").reversed() {
        guard let id = r["id"] as? String, seen.insert(id).inserted, out.count < 40 else { continue }
        func v(_ k: String) -> String { (r[k] as? String ?? "").replacingOccurrences(of: "\n", with: " ") }
        var l = "- Heard: \(v("heard"))"
        if v("said") != v("heard") { l += "\n  Really said: \(v("said"))" }
        if !v("wrote").isEmpty, v("wrote") != v("english") { l += "\n  Wrong version: \(v("wrote"))" }
        l += "\n  Right version: \(v("english"))"
        if !v("note").isEmpty { l += "\n  The speaker explains: \(v("note"))" }
        out.append(l)
    }
    return out.reversed().joined(separator: "\n")
}

// MARK: - Store

final class Store: ObservableObject {
    enum Place: String, CaseIterable { case home, history, words, settings }
    enum Box: Equatable { case none, fix(String), word(Word?) }

    static let shared = Store()
    /// The first minutes of a new person, or nil.
    @Published var first: FirstRun?
    @Published var records: [Record] = []  // newest first
    @Published var words: [Word] = []
    @Published private(set) var tallies: [Tally] = []  // every dictation ever, as numbers
    /// What they said stays hidden until they click it. Then that one shows, alone.
    @Published var hiding: Bool {
        didSet {
            UserDefaults.standard.set(!hiding, forKey: "showAll")
            shown = nil
            if hiding {
                Sound.shared.stop()
                if case .fix = box { box = .none }
            }
        }
    }
    @Published private(set) var shown: String?
    @Published var picked: String?
    @Published var where_ = Place.home
    @Published var box = Box.none
    @Published var toast = ""
    @Published var look: Look { didSet { UserDefaults.standard.set(look.id, forKey: "look"); onLook() } }
    @Published var mode: Mode { didSet { UserDefaults.standard.set(mode.rawValue, forKey: "mode") } }
    @Published var showCard: Bool { didSet { UserDefaults.standard.set(showCard, forKey: "card") } }
    @Published var canEdit: Bool { didSet { UserDefaults.standard.set(!canEdit, forKey: "noEdit") } }
    /// Who writes. It is the person's own account, through the maker's own program.
    @Published var brain: Brain { didSet { UserDefaults.standard.set(brain.rawValue, forKey: "brain"); look(at: brain) } }
    /// While the part that hears is still coming: a short word for the side of the window. Empty when it is here.
    @Published var hearing = ""
    /// Why the one they picked cannot write yet.
    @Published private(set) var brainNote = ""
    /// Opus writes instead of Sonnet. Their choice, because it uses about twice as much of their Claude plan.
    @Published var best: Bool { didSet { UserDefaults.standard.set(best, forKey: "best") } }
    /// A song or a video stops while they talk.
    @Published var pauses: Bool { didSet { UserDefaults.standard.set(!pauses, forKey: "noPause") } }
    @Published var onlyMe: Bool { didSet { UserDefaults.standard.set(!onlyMe, forKey: "everyone") } }
    /// The keys that start and finish a talk.
    @Published private(set) var keys = Shortcut.usual
    /// They are showing new ones right now: what is down, and why something did not work.
    @Published private(set) var choosing = false { didSet { if choosing != oldValue { _ = onKeys() } } }
    @Published private(set) var showing: [String] = []
    @Published private(set) var keysNote = ""
    /// False back: another app has them.
    var onKeys: () -> Bool = { true }
    var mayChoose: () -> Bool = { true }
    private var ears: Any?
    private var seen = Catch()
    private var firstDown: TimeInterval = 0
    /// The day of the recording it knows their voice from.
    @Published private(set) var voiceFrom: Date?
    @Published var about: String = ""
    @Published var name: String = "" { didSet { UserDefaults.standard.set(name, forKey: "name") } }
    var onLook: () -> Void = {}

    init(sample: [Record], words: [Word], look: Look) {
        records = sample
        self.words = words
        picked = sample.first?.id
        self.look = look
        mode = .english
        showCard = true
        canEdit = true
        onlyMe = true
        best = false
        brain = .claude
        pauses = true
        hiding = true
        voiceFrom = sample.first?.at
        about = "What I do, the tools I use, and who I write to."
        tallies = sample.map { Tally(id: $0.id, at: $0.at, app: $0.app, heard: $0.heard, wrote: $0.wrote, length: $0.length, wait: 1.5) }
    }

    init() {
        let u = UserDefaults.standard
        look = Look.named(u.string(forKey: "look") ?? "sunrise")  // the morning the setup ends with is the look they start in
        mode = Mode(rawValue: u.string(forKey: "mode") ?? "") ?? .english
        canEdit = !u.bool(forKey: "noEdit")
        onlyMe = !u.bool(forKey: "everyone")
        best = u.bool(forKey: "best")
        brain = Brain(rawValue: u.string(forKey: "brain") ?? "") ?? .claude
        pauses = !u.bool(forKey: "noPause")
        hiding = !u.bool(forKey: "showAll")
        keys = u.string(forKey: "keys").flatMap(Shortcut.init(saved:)) ?? .usual
        showCard = u.bool(forKey: "card")  // off unless they ask: the text belongs in their text box
        words = Words.load()
        about = text("rules/about.txt")
        name = u.string(forKey: "name") ?? NSFullUserName().split(separator: " ").first.map(String.init) ?? ""
        var fixes: [String: [String: Any]] = [:]
        for l in rows("lessons.jsonl") { if let id = l["id"] as? String { fixes[id] = l } }
        let iso = ISO8601DateFormatter()
        let all = rows("history.jsonl")
        tallies = all.compactMap { r in
            guard let id = r["audio"] as? String, let at = iso.date(from: r["at"] as? String ?? ""), let heard = r["heard"] as? String, !heard.isEmpty else { return nil }
            return Tally(id: id, at: at, app: r["app"] as? String ?? "", heard: heard, wrote: r["wrote"] as? String ?? "",
                         length: r["length"] as? Double ?? 0, wait: r["took"] as? Double ?? 0)
        }
        records = all.suffix(500).reversed().compactMap { r in
            guard let id = r["audio"] as? String, let heard = r["heard"] as? String, !heard.isEmpty || r["failed"] as? Bool == true else { return nil }
            let f = fixes[id]
            return Record(
                id: id, at: iso.date(from: r["at"] as? String ?? "") ?? Date(), app: r["app"] as? String ?? "",
                mode: r["mode"] as? String ?? "english", heard: heard, wrote: r["wrote"] as? String ?? "",
                length: r["length"] as? Double ?? 0,
                reader: (r["kind"] as? String).map { Reader(kind: $0, name: r["where"] as? String ?? "") },
                over: r["over"] as? String,
                said: f?["said"] as? String, english: f?["english"] as? String, note: f?["note"] as? String ?? "")
        }
        records.sort { $0.at > $1.at }
        picked = records.first?.id
        voiceFrom = Self.date(of: place("voice.wav"))
    }

    private static func date(of u: URL) -> Date? { (try? FileManager.default.attributesOfItem(atPath: u.path))?[.modificationDate] as? Date }

    /// Takes their voice from the last talk. It must be long enough, and quiet, or it would learn the cafe.
    func learnVoice() {
        guard let r = records.first(where: { !$0.failed && Sound.has($0.id) }), let d = try? Data(contentsOf: place("audio/\(r.id)")) else { return say("Talk for 10 seconds first, then press this") }
        let pcm = d.dropFirst(44).withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) }
        guard pcm.count > 6 * 16000 else { return say("That talk was too short. Talk for 10 seconds, then press this") }
        guard !loudRoom(pcm) else { return say("That one was noisy. Talk for 10 seconds in a quiet place, then press this") }
        do {
            try d.write(to: place("voice.wav"), options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: place("voice.wav").path)
            voiceFrom = Date()
            say("Got your voice")
        } catch { say("Could not save it") }
    }

    /// Reads a failed recording again and writes it.
    var hear: (URL, Double) throws -> String = { _, _ in throw Trouble("Sayit is still starting") }
    func readAgain(_ r: Record, done: @escaping (Bool, String) -> Void) {
        let hear = self.hear, to = r.reader ?? Reader.of(app: r.app)
        let before = Before.of(records.filter { $0.id != r.id }, for: to, at: r.at)
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let heard = Words.always(try hear(place("audio/\(r.id)"), r.length))
                guard !heard.isEmpty else { return DispatchQueue.main.async { done(false, "There is no speech in this one") } }
                let w = try Writer(Mode(rawValue: r.mode) ?? .english)
                defer { w.stop() }
                let wrote = try w.write(heard: heard, to: to, before: before)
                let new = Record(id: r.id, at: r.at, app: r.app, mode: r.mode, heard: heard, wrote: wrote, length: r.length, reader: to)
                drop(from: "history.jsonl") { $0["audio"] as? String == r.id }
                append(json(["at": ISO8601DateFormatter().string(from: r.at), "app": r.app, "mode": r.mode, "heard": heard, "wrote": wrote,
                             "audio": r.id, "kind": to.kind, "where": to.name, "length": r.length]) + "\n", to: place("history.jsonl"))
                DispatchQueue.main.async {
                    if let i = self.records.firstIndex(where: { $0.id == r.id }) { self.records[i] = new }
                    self.tallies.append(Tally(id: r.id, at: r.at, app: r.app, heard: heard, wrote: wrote, length: r.length, wait: 0))
                    board.clearContents()
                    board.setString(wrote, forType: .string)
                    done(true, "Got it. The text is copied")
                }
            } catch {
                log("read again: \(error.localizedDescription)")
                DispatchQueue.main.async { done(false, "It did not work. Try again in a minute") }
            }
        }
    }

    func record(_ id: String?) -> Record? { records.first { $0.id == id } }

    /// Looks if it is there and signed in, beside the screen.
    private func look(at b: Brain) {
        brainNote = ""
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let ok = b.signedIn
            DispatchQueue.main.async {
                guard let self, self.brain == b else { return }
                self.brainNote = ok == nil ? "\(b.name) is not linked to this Mac yet" : ok == false ? "\(b.name) is not signed in" : ""
            }
        }
    }

    // MARK: their keys

    func chooseKeys() {
        guard !choosing else { return }
        guard mayChoose() else { return say("Finish your talk first") }
        seen = Catch()
        showing = []
        keysNote = ""
        choosing = true
        ears = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown]) { [weak self] e in
            guard let self, self.choosing else { return e }
            if e.type == .flagsChanged || !e.isARepeat { self.saw(e.type == .keyDown ? self.seen.press(e.keyCode, Down(e.modifierFlags)) : self.seen.change(Down(e.modifierFlags), key: e.keyCode)) }
            return nil  // Command + W must not close the window now
        }
    }

    func stopChoosing() {
        if let ears { NSEvent.removeMonitor(ears) }
        ears = nil
        showing = []
        if choosing { choosing = false }
    }

    func saw(_ s: Catch.Say) {
        switch s {
        case .nothing: break
        case .showing(let c):
            if showing.isEmpty { firstDown = ProcessInfo.processInfo.systemUptime }
            showing = c
            keysNote = ""
        case .stop: stopChoosing(); keysNote = ""
        case .no(let why): showing = []; keysNote = why
        case .picked(let k) where k.key == nil && !k.mods.contains(.fn) && touchedKeys(since: firstDown, mouse: false):
            // They pressed Control + Space, and macOS kept it: only the Control reached us.
            showing = []
            keysNote = "macOS keeps that one for itself. Try others"
        case .picked(let k): use(k, system: Shortcut.system(), fnFree: Shortcut.fnFree)
        }
    }

    /// For the pictures.
    func sampleKeys(_ k: Shortcut, _ note: String, _ down: [String]?) {
        keys = k
        keysNote = note
        if let down { choosing = true; showing = down }
    }

    func use(_ k: Shortcut, system: [Shortcut] = [], fnFree: Bool = false) {
        switch k.verdict(system: system, fnFree: fnFree) {
        case .no(let why): showing = []; keysNote = why; return
        case .but(let what): keysNote = what
        case .yes: keysNote = ""
        }
        stopChoosing()
        let old = keys
        keys = k
        guard onKeys() else {
            keys = old
            _ = onKeys()
            keysNote = "Another app uses \(k.name). \(old.name) still works"
            return
        }
        UserDefaults.standard.set(k.saved, forKey: "keys")
        say("Saved. \(k.name) starts and finishes a talk")
    }

    func say(_ s: String) {
        toast = s
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in if self?.toast == s { self?.toast = "" } }
    }

    func copy(_ s: String, _ message: String = "Copied") {
        board.clearContents()
        board.setString(s, forType: .string)
        say(message)
    }

    func covers(_ r: Record) -> Bool { hiding && !r.failed && r.id != shown }

    /// Shows this one, and hides the one before it. Clicked again it hides.
    func show(_ r: Record) {
        Sound.shared.stop()
        shown = shown == r.id ? nil : r.id
    }

    /// Opens a page. Everything is hidden there, but the one they asked for.
    func go(_ to: Place, showing id: String? = nil) {
        if id != shown { Sound.shared.stop() }
        shown = id
        if let id { picked = id }
        where_ = to
    }

    func add(_ r: Record, pick: Bool, wait: Double = 0) {
        records.insert(r, at: 0)
        if !r.failed { tallies.append(Tally(id: r.id, at: r.at, app: r.app, heard: r.heard, wrote: r.wrote, length: r.length, wait: wait)) }
        if records.count > 500 { records.removeLast() }
        if pick { picked = r.id }
        learnAbout()
    }

    /// Nobody told Sayit who they are: after a dozen talks it writes the note itself, from what they said. Once a day at most, and never over their own words.
    private var learning = false
    func learnAbout(now: Bool = false, done: @escaping (Bool) -> Void = { _ in }) {
        let u = UserDefaults.standard, talks = records.filter { !$0.failed && $0.over == nil }
        guard !learning, first == nil, Know.blank(about), talks.count >= 12 else { return done(false) }
        if !now, let last = u.object(forKey: "aboutTried") as? Date, Date().timeIntervalSince(last) < 86400 { return done(false) }
        u.set(Date(), forKey: "aboutTried")
        learning = true
        let lines = talks.map { Know.Line(at: $0.at, text: $0.nowSaid) }, b = brain, n = name
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let p = Know.aboutFromTalks(lines, name: n, brain: b)
            DispatchQueue.main.async {
                guard let self else { return }
                self.learning = false
                guard let p, Know.blank(self.about) else { log("about you: nothing written"); return done(false) }
                self.about = ([p.about] + (p.says.isEmpty ? [] : ["What they say, and what they mean by it: " + p.says.joined(separator: "; ") + "."])).joined(separator: "\n")
                self.saveAbout()
                log("about you: written from \(lines.count) talks")
                done(true)
            }
        }
    }

    func delete(_ r: Record) {
        let i = records.firstIndex { $0.id == r.id } ?? 0
        records.removeAll { $0.id == r.id }
        tallies.removeAll { $0.id == r.id }
        if picked == r.id { picked = records.indices.contains(i) ? records[i].id : records.last?.id }
        drop(from: "history.jsonl") { $0["audio"] as? String == r.id }
        drop(from: "lessons.jsonl") { $0["id"] as? String == r.id }
        try? FileManager.default.removeItem(at: place("audio/\(r.id)"))
        say("Deleted")
    }

    /// Takes back one correction. The dictation goes back to how it was first written.
    func forget(_ r: Record) {
        drop(from: "lessons.jsonl") { $0["id"] as? String == r.id }
        if let i = records.firstIndex(where: { $0.id == r.id }) {
            records[i].said = nil
            records[i].english = nil
            records[i].note = ""
        }
        say("Forgotten")
    }

    func save(_ w: Word) {
        if let i = words.firstIndex(where: { $0.id == w.id }) { words[i] = w }
        else if let i = words.firstIndex(where: { $0.word.lowercased() == w.word.lowercased() }) {
            // They already have this word: add the new ways it is misheard.
            for h in w.heard {
                if let j = words[i].heard.firstIndex(where: { $0.text.lowercased() == h.text.lowercased() }) { words[i].heard[j].always = h.always }
                else { words[i].heard.append(h) }
            }
            if !w.note.isEmpty { words[i].note = w.note }
        } else { words.insert(w, at: 0) }
        Words.save(words)
    }

    func delete(_ w: Word) {
        words.removeAll { $0.id == w.id }
        Words.save(words)
        say("Deleted \(w.word)")
    }

    func saveAbout() { try? Data(about.utf8).write(to: place("rules/about.txt"), options: .atomic) }

    /// If they wrote the English themself, that is the answer. If they fixed the Arabic or explained, convert again.
    func teach(_ r: Record, said: String, english: String, note: String, done: @escaping (Bool, String) -> Void) {
        let said = said.trimmingCharacters(in: .whitespacesAndNewlines)
        let english = english.trimmingCharacters(in: .whitespacesAndNewlines)
        let note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if !english.isEmpty, english != r.nowEnglish {
            keep(r, said, english, note)
            done(true, "Learned. The new text is copied")
            return
        }
        guard said != r.nowSaid || note != r.note || english.isEmpty else {
            done(false, "Change something first")
            return
        }
        let to = r.reader ?? Reader.of(app: r.app), before = Before.of(records.filter { $0.id != r.id }, for: to, at: r.at)
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let w = try Writer(Mode(rawValue: r.mode) ?? .english)
                defer { w.stop() }
                let new = try w.write(heard: said, to: to, before: before, note: note)
                DispatchQueue.main.async {
                    guard !new.isEmpty else { return done(false, "Nothing came back. Try again") }
                    self.keep(r, said, new, note)
                    done(true, "Learned. The new text is copied")
                }
            } catch {
                log("teach: \(error.localizedDescription)")
                DispatchQueue.main.async { done(false, "Claude did not answer. Try again") }
            }
        }
    }

    private func keep(_ r: Record, _ said: String, _ english: String, _ note: String) {
        append(json(["id": r.id, "at": ISO8601DateFormatter().string(from: Date()), "heard": r.heard, "wrote": r.wrote,
                     "said": said, "english": english, "note": note]) + "\n", to: place("lessons.jsonl"))
        if let i = records.firstIndex(where: { $0.id == r.id }) {
            records[i].said = said
            records[i].english = english
            records[i].note = note
        }
        board.clearContents()
        board.setString(english, forType: .string)
    }

    var opensAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do { if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
            catch { log("login item: \(error.localizedDescription)"); say("macOS did not allow it") }
        }
    }
}
