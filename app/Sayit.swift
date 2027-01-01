// Sayit: press Control + Fn (or the keys they chose), talk in Arabic, press again, clear English lands at the cursor. Holding works too.
// Ear = a speech model on this Mac (ear.py). Writer = Claude through the Mac's own login.
import AVFoundation
import AppKit
import ServiceManagement
import SwiftUI

// MARK: - Places

/// SAYIT_HOME is for tests, so they never touch their words or history.
/// The copy for trying the first run ("Sayit New") has its own folder, so it never sees theirs either.
let base = ProcessInfo.processInfo.environment["SAYIT_HOME"].map { URL(fileURLWithPath: $0) }
    ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/\(FirstRun.isTestCopy ? "Sayit New" : "Sayit")")
func place(_ p: String) -> URL { base.appendingPathComponent(p) }
func text(_ p: String) -> String { (try? String(contentsOf: place(p), encoding: .utf8)) ?? "" }

/// Times and errors only. Never what was said.
func log(_ s: String) {
    let line = "\(ISO8601DateFormatter().string(from: Date())) \(s)\n"
    append(line, to: place("log.txt"))
}

struct Trouble: LocalizedError {
    let errorDescription: String?
    init(_ s: String) { errorDescription = s }
}

// MARK: - A child process we talk to line by line

final class Talker {
    private let p = Process()
    private let input = Pipe()
    private let output = Pipe()
    private var buffer = Data()

    init(_ tool: String, _ args: [String], cwd: URL, env: [String: String]) throws {
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        p.currentDirectoryURL = cwd
        p.environment = env
        p.standardInput = input
        p.standardOutput = output
        p.standardError = FileHandle.nullDevice
        try p.run()
    }

    var alive: Bool { p.isRunning }

    func send(_ line: String) throws {
        try input.fileHandleForWriting.write(contentsOf: Data((line + "\n").utf8))
    }

    /// Next line, or nil when the process ended or took too long.
    func line(within seconds: Double) -> String? {
        let guardDog = DispatchWorkItem { [p] in if p.isRunning { p.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + seconds, execute: guardDog)
        defer { guardDog.cancel() }
        while true {
            if let n = buffer.firstIndex(of: 10) {
                let l = buffer[buffer.startIndex..<n]
                buffer = Data(buffer[buffer.index(after: n)...])
                return String(decoding: l, as: UTF8.self)
            }
            let d = output.fileHandleForReading.availableData
            if d.isEmpty { return nil }
            buffer.append(d)
        }
    }

    func stop() {
        try? input.fileHandleForWriting.close()
        if p.isRunning { p.terminate() }
    }
}

func object(_ s: String) -> [String: Any] {
    (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [String: Any] ?? [:]
}

func json(_ o: Any) -> String {
    let d = (try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data()
    return String(decoding: d, as: UTF8.self)
}

// MARK: - Ear

/// Talks to ear.py. The process stays, the model itself comes when they press the keys and leaves after a quiet minute.
final class Ear {
    private let q = DispatchQueue(label: "sayit.ear", qos: .userInitiated)
    private var t: Talker?

    /// Called at the key press, so the model is in memory before they stop talking.
    /// It also starts to follow the recording: in a loud place only their voice is kept, and that work is done while they talk.
    func warm(_ raw: URL? = nil) {
        q.async {
            guard let t = try? self.ready(), (try? t.send(json(["do": "load", "raw": raw?.path ?? ""]))) != nil, let l = t.line(within: 60) else { self.t = nil; return }
            if let s = object(l)["loaded"] as? Double, s > 0.05 { log("ear loaded in \((s * 100).rounded() / 100)s") }
        }
    }

    private func ready() throws -> Talker {
        if let t, t.alive { return t }
        let started = Date()
        let n = try Talker(
            place("ear/bin/python").path,
            ["-I", place("ear.py").path, place("models/cohere-2-4bit").path],
            cwd: base, env: ["HOME": NSHomeDirectory(), "PATH": "/usr/bin:/bin", "HF_HUB_OFFLINE": "1"])
        guard let l = n.line(within: 60), object(l)["ready"] != nil else {
            n.stop()
            throw Trouble("The speech model did not start")
        }
        log("ear ready in \(seconds(since: started))s")
        t = n
        return n
    }

    /// `from`: where this part starts in the recording it is following.
    func hear(_ wav: URL, length: Double) throws -> String { Words.still(try said(wav, length: length).text) }

    func said(_ wav: URL, length: Double, from: Int? = nil, of raw: URL? = nil, last: Bool = false) throws -> Said {
        try q.sync {
            do { return try once(wav, length, from, raw, last) } catch let e as NoWords { throw e } catch {
                // Their words are already on disk. Start the ear again and read them once more.
                log("ear failed, trying again: \(error.localizedDescription)")
                t?.stop()
                t = nil
                return try once(wav, length, nil, nil, last)
            }
        }
    }

    private func once(_ wav: URL, _ length: Double, _ from: Int?, _ raw: URL?, _ last: Bool) throws -> Said {
        let t = try ready()
        var ask: [String: Any] = ["do": "hear", "path": wav.path, "only": Store.shared.onlyMe]
        if let from, let raw { ask["from"] = from; ask["raw"] = raw.path; ask["last"] = last; ask["times"] = true }
        try t.send(json(ask))
        guard let l = t.line(within: 30 + length) else {
            self.t = nil
            throw Trouble("The speech model stopped")
        }
        let o = object(l)
        if let e = o["error"] as? String { throw Trouble("Speech model: \(e)") }
        if o["only"] as? Bool == true { log("a loud place, kept only their voice") }
        if o["slow"] as? Bool == true { log("a loud place, but no time to clean this part") }
        if o["unsure"] as? Bool == true { throw NoWords() }
        let w = (o["words"] as? [[Any]])?.compactMap { x -> Said.Word? in
            guard x.count == 3, let t = x[0] as? String, let a = x[1] as? Double, let b = x[2] as? Double else { return nil }
            return Said.Word(text: t, from: a, to: b)
        }
        return Said(text: o["text"] as? String ?? "", words: w)
    }

    func hear(_ pcm: [Int16], from: Int? = nil, of raw: URL? = nil, last: Bool = false) throws -> Said {
        let f = FileManager.default.temporaryDirectory.appendingPathComponent("sayit-\(UUID().uuidString).wav")
        try wav(pcm.withUnsafeBytes { Data($0) }).write(to: f)
        defer { try? FileManager.default.removeItem(at: f) }
        return try said(f, length: Double(pcm.count) / 16000, from: from, of: raw, last: last)
    }

    func stop() { q.sync { t?.stop(); t = nil } }
}

extension Double { func rounded(to n: Int) -> Double { let p = Foundation.pow(10, Double(n)); return (self * p).rounded() / p } }
func seconds(since d: Date) -> Double { (Date().timeIntervalSince(d) * 100).rounded() / 100 }

// MARK: - Writer

enum Mode: String { case english, spoken, edit }

/// One conversation per dictation. It starts when the key goes down, so it is ready when the talking ends.
final class Writer {
    private let chat: Chat
    let mode: Mode

    static let opus = "claude-opus-5-6", sonnet = "claude-sonnet-5-6"
    /// The ChatGPT model: Sol, or what this person's account has in its place.
    static var sol: String { UserDefaults.standard.string(forKey: "chatgptModel") ?? "gpt-6.2-sol" }
    /// Asks Codex once which models the account may use.
    static func pickChatGPT() {
        guard UserDefaults.standard.string(forKey: "chatgptModel") == nil, let m = ChatGPTChat.best(of: ChatGPTChat.models()) else { return }
        UserDefaults.standard.set(m, forKey: "chatgptModel")
        log("ChatGPT writes with \(m)")
    }
    /// Only for Opus, which took up to 9 s over one short sentence. It made Sonnet understand half as well: a misheard sentence
    /// it got right 12 times of 12 was right 6 times with this line, and it was not faster.
    private static let hurry = "Answer straight away, without thinking it over first. He is waiting."
    let model: String
    /// When Opus gives no answer, like at the limit of their plan, Sonnet writes for 15 minutes, so not every talk fails first.
    private static var opusRests = Date.distantPast
    static func restOpus() { opusRests = Date().addingTimeInterval(900) }

    init(_ mode: Mode, light: Bool = false) throws {
        let u = UserDefaults.standard
        let his = Brain(rawValue: u.string(forKey: "brain") ?? "") == .chatgpt ? Writer.sol : u.bool(forKey: "best") ? Writer.opus : Writer.sonnet
        let wanted = ProcessInfo.processInfo.environment["SAYIT_WRITER"] ?? his
        model = wanted == Writer.opus && (light || Date() < Writer.opusRests) ? Writer.sonnet : wanted
        self.mode = mode
        let quiet = place("quiet"), effort = ProcessInfo.processInfo.environment["SAYIT_EFFORT"] ?? "low"
        try? FileManager.default.createDirectory(at: quiet, withIntermediateDirectories: true)
        let system = """
            \(Know.rules(mode))
            About the speaker:
            \(Know.blank(text("rules/about.txt")) ? "(nothing is known yet)" : text("rules/about.txt"))
            My words (right word | heard as | what it is):
            \(Words.forWriter())
            Corrections:
            \(lessons())
            """
        chat = Brain.of(model: model) == .chatgpt ? try ChatGPTChat(model: model, system: system, effort: effort, cwd: quiet) : try ClaudeChat(model: model, system: system, effort: effort, cwd: quiet)
    }

    private func ask(_ s: String) throws -> String { try chat.ask(s) }

    func write(heard: String, to: Reader, before: String, note: String = "") throws -> String {
        let hints = Words.hints(heard)
        let r = try ask("""
            \(mode == .english ? "Writing for: \(to.name): \(to.style)" : "Keep the language he spoke. Do not translate.")
            Said just before: \(before.isEmpty ? "(nothing)" : before)
            \(note.isEmpty ? "" : "The speaker explains what this one means: \(note)")
            \(hints.isEmpty ? "" : "My words that may be hiding here. Decide each place alone, by the words around it. A plain word stays plain and small, none gets lost:\n\(hints)")
            <dictation>
            \(heard)
            </dictation>
            \(model == Writer.opus ? Writer.hurry : "")
            """)
        if r == "[empty]" || r == "(empty)" { return "" }
        if mode == .english, r.range(of: "\\p{Arabic}", options: .regularExpression) != nil {
            log("arabic letters in the english, asked again")
            let again = try ask("Your text still has Arabic letters. Output the whole text again with every word in English letters. Spell names the way they sound.")
            if !again.isEmpty, again.range(of: "\\p{Arabic}", options: .regularExpression) == nil { return again }
        }
        return r
    }

    // MARK: a long talk, written while they still talk

    private(set) var done: [String] = []  // the English so far, in the order it came

    /// The next part of a talk. All parts are one conversation, so it knows what it wrote and what it held back.
    /// The last sentence always waits for the next part, because they may still add to it.
    func part(_ heard: String, to: Reader, before: String, last: Bool) throws {
        let hints = Words.hints(heard), first = done.isEmpty
        var r = try ask("""
            \(first ? "Writing for: \(to.name): \(to.style)\nSaid just before: \(before.isEmpty ? "(nothing)" : before)" : "")
            \(hints.isEmpty ? "" : "My words that may be hiding here. Decide each place alone, by the words around it. A plain word stays plain and small, none gets lost:\n\(hints)")
            \(first ? "The speaker is still talking. This is the first part of one long talk, the rest comes in the next message. If he begins to count things (first, the first thing), begin the list now, every item on its own line with \"- \". \"The second thing\" after a single question or request is only the next topic, not a list." : "The speaker went on. These words come directly after the ones before.")
            \(heard.isEmpty ? "(no more words)" : "<dictation>\n\(heard)\n</dictation>")
            A value, a name or a beginning he takes back is gone without a trace: not "X, no, Y" and not "Y, not X", unless the difference itself is his point. Every other fact, name, reason and condition stays.
            \(last ? "This was the end of the talk." : "More is coming. Always leave out the last sentence or list item, even when it looks finished: the speaker may still add to it. You will write it with the next part.")
            \(first ? "" : """
            Write only what comes after your text so far, beginning with the sentence you left out. Never repeat what you already wrote. Together it must read like one text by one person, in the same shape: a list goes on as a list, sentences go on as sentences. Write ¶ where a new topic or a new step of the thought starts, at the beginning or in the middle. Nobody reads a block of more than four sentences.
            What he only says again from before is already there: leave it out. When he comes back to a point at the end to stress it, keep that, short.
            Only if the speaker now says that something you already wrote is wrong or should be different, or his words now show that you misread something important: begin with [redo] and write the whole text again from the start.
            If nothing is left to write, output exactly [empty].
            """)
            \(model == Writer.opus && last ? Writer.hurry : "")
            """)
        r = r.replacingOccurrences(of: "^[(\\[]empty[)\\]]\\s*|\\s*[(\\[]empty[)\\]]$", with: "", options: .regularExpression)
        if r.hasPrefix("[redo]") {
            log("they changed something they said before, the whole text is written again")
            done = [r.dropFirst(6).trimmingCharacters(in: .whitespacesAndNewlines)]
        } else { done.append(r) }
    }

    /// All parts as one text. nil when something is off and it has to be written in one go.
    var joined: String? { Self.join(done) }

    static func join(_ done: [String]) -> String? {
        var s = ""
        for d in done where !d.isEmpty {
            // Sometimes it first repeats an Arabic line. A line with no English in it is not part of the English.
            let d = withoutNote(d).split(separator: "\n", omittingEmptySubsequences: false).filter { $0.allSatisfy(\.isWhitespace) || $0.range(of: "\\p{Arabic}", options: .regularExpression) == nil || $0.range(of: "[A-Za-z]", options: .regularExpression) != nil }
                .joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if d.isEmpty { continue }
            let new = d.hasPrefix("¶")
            var t = (new ? String(d.dropFirst()) : d).replacingOccurrences(of: "\\s*¶\\s*", with: "\n\n", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
            // A list item goes under the last one, a paragraph after a blank line, a sentence after a space.
            // It may begin with the full stop or comma that belongs to the sentence before.
            var mark: Character?
            while let c = t.first, ".,;".contains(c) { mark = mark ?? c; t = String(t.dropFirst()).trimmingCharacters(in: .whitespaces) }
            if t.isEmpty { if let mark, s.last?.isLetter == true || s.last?.isNumber == true { s.append(mark) }; continue }
            let item = t.hasPrefix("- "), inList = s.split(separator: "\n").last?.hasPrefix("- ") == true
            // In a chat the last full stop is often left out. In the middle of the text it is needed.
            let bare = s.last?.isLetter == true || s.last?.isNumber == true
            let goesOn = ["and", "so", "but", "because", "cause", "cuz", "since", "then", "or"].contains(t.split(separator: " ").first?.lowercased() ?? "")
            s += s.isEmpty ? t : (item && inList ? "\n" : new || item || inList ? "\n\n" : bare ? (mark.map { "\($0) " } ?? (goesOn ? ", " : ". ")) : " ") + t
        }
        // One list, no gaps between its lines.
        s = s.replacingOccurrences(of: "(?m)(^- [^\\n]*)\\n\\n(?=- )", with: "$1\n", options: .regularExpression)
        let odd = s.contains("[redo]") || s.contains("[empty]") || s.range(of: "\\p{Arabic}", options: .regularExpression) != nil
        return s.isEmpty || odd ? nil : s
    }

    /// Now and then it first writes a note to itself: "يا احمد → Ahmed, they write to a friend". Only a first line like that goes:
    /// it starts in Arabic, has the sign of a note, and the text comes after an empty line. Anything else stays, so no sentence gets lost.
    static func withoutNote(_ s: String) -> String {
        guard let gap = s.range(of: "\n\n") else { return s }
        let line = s[..<gap.lowerBound], rest = String(s[gap.upperBound...])
        let note = line.range(of: "^\\p{Arabic}", options: .regularExpression) != nil && !line.contains("\n")
            && (line.contains("→") || line.contains(" = ") || line.contains(" — ") || line.hasSuffix(":"))
        return note && !rest.isEmpty ? rest : s
    }

    /// Changes a text they selected. nil when it is not clear what they want.
    func edit(_ old: String, said: String, to: Reader) throws -> String? {
        func safe(_ s: String) -> String { s.replacingOccurrences(of: "</", with: "< /") }
        let hints = Words.hints(said)
        let r = try ask("""
            Where the text is: \(to.name) (\(["ai": "an AI tool", "chat": "a chat", "mail": "an email", "doc": "a document", "post": "a public post"][to.kind] ?? "some app"))
            \(hints.isEmpty ? "" : "My words that may be hiding in what was said:\n\(hints)")
            <selected_text>
            \(safe(old))
            </selected_text>
            <said>
            \(safe(said))
            </said>
            """)
        return r.isEmpty || r.contains("[unclear]") || r == "[empty]" ? nil : r.replacingOccurrences(of: "< /", with: "</")
    }

    func stop() { chat.stop() }
}

// MARK: - One dictation, from sound to text (shared by the app and the test command)

struct Result { var heard = "", wrote = "", earTook = 0.0, writerTook = 0.0, wasAhead = false }

/// A long talk is written while they still talk, so the wait at the end does not grow with it.
final class Ahead {
    private let q = DispatchQueue(label: "sayit.ahead", qos: .userInitiated)
    private let lock = NSLock()
    private let writer: () -> Writer?, reader: () -> Reader?, before: (Reader) -> String
    private var parts: [String] = [], sent = 0, over = false, broken = false
    private var by: Writer?
    private(set) var to: Reader?
    /// It has talked to the writer, so that conversation is not clean for writing in one go.
    var used: Bool { q.sync { by != nil } }
    static let enough = 30  // words, about 15 seconds. Few enough that little is left at the end

    init(writer: @escaping () -> Writer?, reader: @escaping () -> Reader?, before: @escaping (Reader) -> String) {
        self.writer = writer; self.reader = reader; self.before = before
    }

    static func count(_ s: [String]) -> Int { s.reduce(0) { $0 + $1.split(separator: " ").count } }

    /// A part of the talk whose Arabic is final.
    func add(_ t: String) {
        lock.lock()
        parts.append(Words.always(t))
        lock.unlock()
        q.async { self.go() }
    }

    private func go() {
        lock.lock()
        let new = Array(parts[sent...]), stop = over || broken
        lock.unlock()
        guard !stop, Self.count(new) >= Self.enough, let w = by ?? writer(), w.mode == .english, let r = to ?? reader() else { return }
        by = w
        to = r
        do {
            let t = Date()
            try w.part(new.joined(separator: " "), to: r, before: before(r), last: false)
            log("written while they talk: \(Self.count(new)) words in \(seconds(since: t))s")
            lock.lock(); sent += new.count; lock.unlock()
        } catch {
            log("ahead: \(error.localizedDescription)")
            broken = true
        }
    }

    /// The end of the talk. `all` is every part of it. nil: nothing was written ahead, or it is off, so write it in one go.
    func finish(_ all: [String], to now: Reader) -> String? {
        lock.lock(); over = true; lock.unlock()
        let t = Date()
        return q.sync {
            let held = seconds(since: t)
            defer { if sent > 0 { log("written ahead: \(sent) of \(all.count) parts, waited \(held)s for the one before, the last took \((seconds(since: t) - held).rounded(to: 2))s") } }
            guard sent > 0, !broken, let w = by, let to, to.kind == now.kind, to.name == now.name, all.count >= sent else { return nil }
            do { try w.part(all[sent...].map { Words.always($0) }.joined(separator: " "), to: to, before: "", last: true) } catch { return nil }
            return w.joined
        }
    }
}

/// What they dictated in the last hour, so a word that was misheard can be understood from what they are busy with.
/// The topic often starts in one app and goes on in another. Chats, emails and places we do not know stay where they were said.
enum Before {
    static func of(_ all: [Record], for to: Reader, at now: Date = Date()) -> String {
        func place(_ r: Record) -> String { r.reader?.name ?? r.app }
        let near = all.filter { r in
            let age = now.timeIntervalSince(r.at), kind = r.reader?.kind ?? Reader.of(app: r.app).kind
            return !r.failed && r.over == nil && !r.nowEnglish.isEmpty && age >= 0 && age < 3600 && (place(r) == to.name || ["ai", "doc", "post"].contains(kind))
        }.sorted { $0.at > $1.at }.prefix(6)
        return near.enumerated().map { i, r in
            let min = Int(now.timeIntervalSince(r.at) / 60), text = r.nowEnglish.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            // The newest matters most. Of an older one the beginning is enough to know the topic.
            let most = i == 0 ? 1200 : 500
            return "[\(place(r) == to.name ? "same place" : place(r)), \(min == 0 ? "just now" : "\(min) min ago")] \(text.count > most ? text.prefix(most) + " …" : text)"
        }.reversed().joined(separator: "\n")
    }
}

/// `parts` gives the talk in the pieces it was heard in, for the text that was written ahead.
func turn(_ hear: () throws -> String, mode: Mode = .english, writer: () throws -> Writer, to: Reader, before: String, ahead: Ahead? = nil, parts: () -> [String] = { [] }) throws -> Result {
    var r = Result()
    var t = Date()
    r.heard = Words.always(try hear())
    r.earTook = seconds(since: t)
    if r.heard.isEmpty { return r }
    t = Date()
    if let s = ahead?.finish(parts(), to: to) {
        r.wrote = s
        r.writerTook = seconds(since: t)
        r.wasAhead = true
        return r
    }
    var used = ""
    do {
        let w = try writer()
        used = w.model
        r.wrote = try w.write(heard: r.heard, to: to, before: before)
    } catch {
        guard used == Writer.opus else { throw NoEnglish(heard: r.heard, why: error.localizedDescription) }
        log("writer: \(error.localizedDescription), Sonnet writes it")
        do {
            let w = try Writer(mode, light: true)
            defer { w.stop() }
            r.wrote = try w.write(heard: r.heard, to: to, before: before)
            Writer.restOpus()
        } catch { throw NoEnglish(heard: r.heard, why: error.localizedDescription) }
    }
    r.writerTook = seconds(since: t)
    return r
}

/// Stamped on our own Cmd+V, so it never cancels a dictation they already started.
let ourPaste: Int64 = 0x5A717

/// Somebody talked and not one word came out: too loud. The recording is kept, so they can try again.
struct NoWords: LocalizedError { var errorDescription: String? { "too loud to make out words" } }

struct NoEnglish: Error { let heard: String, why: String }

// MARK: - App

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    let ear = Ear()
    let pill = Pill()
    let card = Card()
    let store = Store.shared
    var window: NSWindow?
    var film: Film?  // only while it plays
    private var learning = false
    let jobs = DispatchQueue(label: "sayit.jobs")
    var item: NSStatusItem!

    let mic = Microphone()
    var live: Live?         // the talk going on now
    var reader: Reader?     // who will read it, found out while they talk
    var picked: Picked?     // the text they had selected: then they are saying what to do with it
    var ahead: Ahead?
    var writer: Writer?
    var mode = Mode.english
    var began: TimeInterval = 0
    var lastVoice = Date()
    lazy var grip = Grip(store.keys)  // their keys, down or not
    var handsFree = false {  // started with a click: runs until the next click
        didSet { if handsFree != oldValue { handsFree ? esc.on() : esc.off() } }
    }
    lazy var esc = EscKey { [weak self] in if self?.handsFree == true { log("cancelled with Esc"); self?.cancel("Cancelled") } }
    let lander = Lander()
    lazy var holder = Hand(lander)
    let hush = Hush()
    var swallowUp = false   // the click that ends it: ignore its release
    var limit: DispatchWorkItem?
    var ending: Ending?
    var lastEnd = Date.distantPast  // when the last talk ended
    var waiting = 0

    func applicationDidFinishLaunching(_ n: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: "Sayit")
        let m = NSMenu()
        m.delegate = self
        item.menu = m
        editMenu()
        unpack()
        Fresh.shared.start()  // also for somebody who is stuck in the setup: the fix has to reach them
        // The part that hears is 1.7 GB and comes by itself. Somebody who left the setup before it was here, or closed Sayit meanwhile, still gets it, and is told when it is there.
        EarFetch.shared.heard = { [weak self] s in
            guard let self else { return }
            switch s { case .ready: self.store.hearing = ""; case .getting(let p), .waiting(let p): self.store.hearing = "Hearing part \(Int(p * 100))%"; case .failed: self.store.hearing = "Hearing part stopped" }
            guard self.store.first == nil else { return }
            if s == .ready { self.ear.warm(); self.pill.show("Sayit can hear you now. Press \(self.store.keys.name) and talk", .good, for: 6) }
            else if case .failed(let why) = s { self.pill.show(why, .bad, for: 8) }
        }
        EarFetch.shared.start()
        // Only the copy for trying: gets a newer one at once, without asking for any permission.
        if FirstRun.isTestCopy, UserDefaults.standard.bool(forKey: "tryUpdate") {
            return Fresh.shared.look { if case .new = Fresh.shared.state { Fresh.shared.get() } else { log("update: \(Fresh.shared.line)") } }
        }
        if FirstRun.needed {
            if UserDefaults.standard.bool(forKey: "firstDone") || !store.records.isEmpty { log("the setup once more: it was set up before \(FirstRun.renewed)") }
            meet()
            return waitForKeys()
        }
        AVCaptureDevice.requestAccess(for: .audio) { ok in log("microphone allowed: \(ok)") }
        AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        waitForKeys()
    }

    /// Key watching only works after "Accessibility" is allowed, so wait for it instead of asking for a restart.
    private var ears: [Any] = []
    private func listenForKeys() {
        ears.forEach(NSEvent.removeMonitor)
        ears = [NSEvent.addGlobalMonitorForEvents(matching: [.flagsChanged, .keyDown]) { self.key($0) },
                NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown]) { self.key($0); return $0 }].compactMap { $0 }
    }
    /// macOS can take the permission away again: after an update of macOS, or when somebody switches it off. Then no key reaches Sayit and nothing says so.
    /// So it looks every few seconds, says it once, and listens again by itself when the permission is back.
    private var hadAccess = true
    private func watchAccess() {
        let t = Timer(timeInterval: 4, repeats: true) { [weak self] _ in
            guard let self else { return }
            let on = Access.on
            guard on != self.hadAccess else { return }
            self.hadAccess = on
            log(on ? "accessibility is back" : "accessibility was taken away")
            self.item.button?.image = NSImage(systemSymbolName: on ? "waveform" : "exclamationmark.triangle", accessibilityDescription: "Sayit")
            if on { self.listenForKeys(); _ = self.takeKeys(); self.pill.show("Sayit hears your key again", .good, for: 3) }
            else if self.live == nil { self.pill.show("Sayit lost its Accessibility permission. Open its menu to give it back", .bad, for: 8) }
        }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
    }

    func waitForKeys() {
        guard AXIsProcessTrusted() else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.waitForKeys() }
            return
        }
        log("keys ready")
        listenForKeys()
        watchAccess()
        if AVCaptureDevice.authorizationStatus(for: .audio) == .authorized { mic.ready() }
        store.hear = { [ear] in try ear.hear($0, length: $1) }
        if store.first == nil { ear.warm() }
        store.onKeys = { [weak self] in self?.takeKeys() ?? true }
        store.mayChoose = { [weak self] in self?.live == nil }
        let was = Fresh.cameFrom()
        if takeKeys(), store.first == nil { pill.show(was == nil ? "Sayit is ready. Press \(store.keys.name) and talk" : "Sayit is now \(Version.mine)", .good, for: 4) }
        if let was { log("updated from \(was) to \(Version.mine)") }
        Fresh.shared.found = { [weak self] v in
            guard let self, self.live == nil, self.store.first == nil else { return }
            self.pill.show("Sayit \(v) is there. Update from the menu", .good, for: 5)
        }
    }

    // MARK: the first run

    /// The rules and the ear's program travel inside the app. A new Mac gets them from there, their own words are never overwritten.
    func unpack() {
        let fm = FileManager.default
        try? fm.createDirectory(at: base, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard let r = asset("rules/english.txt")?.deletingLastPathComponent(), let e = asset("ear/ear.py")?.deletingLastPathComponent() else { return }
        for (from, to) in [(r, "rules/english.txt"), (r, "rules/spoken.txt"), (r, "rules/styles.txt"), (r, "rules/edit.txt"), (r, "rules/talk"), (e, "ear.py"), (e, "voice.py")] {
            let one = from.appendingPathComponent((to as NSString).lastPathComponent)
            try? fm.createDirectory(at: place(to).deletingLastPathComponent(), withIntermediateDirectories: true)
            if fm.fileExists(atPath: one.path) { try? fm.removeItem(at: place(to)); try? fm.copyItem(at: one, to: place(to)) }
        }
        for f in ["words", "about"] where !fm.fileExists(atPath: place("rules/\(f).txt").path) { try? fm.copyItem(at: r.appendingPathComponent("\(f).txt"), to: place("rules/\(f).txt")) }
        if store.words.isEmpty { store.words = Words.load() }
        if store.about.isEmpty { store.about = text("rules/about.txt") }
    }

    func meet() {
        let f = FirstRun(store: store)
        f.listen = { [weak self, weak f] on in
            guard let self, self.live == nil else { return }
            guard on else { return self.mic.stop {} }
            self.mic.start({ s in
                let l = min(1, loudness(s[...]) * 9)
                DispatchQueue.main.async { f?.level = l }
            }, failed: { log("mic: \($0)") })
        }
        // Leaving the last step, or the setup: a talk that is still open ends there, and nothing of it is written.
        f.stopTalk = { [weak self] in if self?.live != nil { log("a talk was open when the setup moved on: stopped"); self?.cancel(nil) } }
        f.finished = { [weak self] in
            guard let self else { return }
            if self.live != nil { log("a talk was open when the setup ended: stopped"); self.cancel(nil) }
            withAnimation(.easeInOut(duration: 1.1)) { self.store.first = nil }
            self.store.go(.home)
            Tune.shared.end()
        }
        store.first = f
        // The film plays once, only at the very beginning, and never for somebody who asked their Mac for less motion.
        let show = f.step == .hello && !UserDefaults.standard.bool(forKey: "filmSeen") && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        f.film = show
        f.replay = { [weak self, weak f] in
            guard let self, self.film == nil else { return }
            let film = Film()
            self.film = film
            f?.film = true
            f?.wakes = false
            film.play(behind: { [weak self] in
                if self?.window?.isVisible != true { self?.openWindow(nil, nil) }
                return self?.window
            }, wake: { f?.wakes = true }, done: { [weak self] in f?.film = false; UserDefaults.standard.set(true, forKey: "filmSeen"); self?.film = nil })
        }
        Tune.shared.ready(stars: Reel.stars, strike: Reel.strike, long: Reel.end + 2.4) { [weak self, weak f] in
            guard let self else { return }
            guard show else { return self.openWindow(nil, nil) }
            f?.replay()
        }
    }

    /// Only in the copy for trying: a new person again, from the very beginning.
    @objc func startOver() {
        guard FirstRun.isTestCopy, base.lastPathComponent == "Sayit New", let id = Bundle.main.bundleIdentifier else { return }
        ear.stop()
        for f in ["words.json", "history.jsonl", "lessons.jsonl", "voice.wav", "audio", "rules"] { try? FileManager.default.removeItem(at: place(f)) }
        UserDefaults.standard.removePersistentDomain(forName: id)
        UserDefaults.standard.synchronize()
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "tccutil reset All \(id) >/dev/null 2>&1; sleep 1; open \"$0\"", Bundle.main.bundlePath]
        try? p.run()
        NSApp.terminate(nil)
    }
    /// An export can take days to arrive, so it can also be brought after the first run. Only new words are added, none of theirs is touched.
    @objc func learnFromExport() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true
        p.message = "The ZIP that ChatGPT or Claude sent you, or the folder it became"
        p.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        NSApp.activate(ignoringOtherApps: true)
        guard p.runModal() == .OK, let u = p.url else { return }
        learning = true
        pill.show("Reading your export. You can go on working", .good, for: 4)
        let brain = store.brain
        DispatchQueue.global(qos: .utility).async { [weak self] in
            var words: [Word]?, why = ""
            do { words = try Know.learn(try Know.export(u), name: NSFullUserName(), brain: brain).words } catch { why = error.localizedDescription }
            DispatchQueue.main.async {
                guard let self else { return }
                self.learning = false
                guard let words else {
                    log("export: \(why)")
                    return self.pill.show(why.contains("few") ? "There is too little in this file" : brain.sorry(why).components(separatedBy: ". ")[0], .warn, for: 6)
                }
                let have = Set(self.store.words.map { $0.word.lowercased() }), new = words.filter { !have.contains($0.word.lowercased()) }
                for w in new { self.store.save(w) }
                log("learned \(new.count) new words from an export, \(words.count - new.count) were there")
                self.pill.show(new.isEmpty ? "I knew all of these words already" : "I know \(new.count) more of your words now", .good, for: 6)
            }
        }
    }
    @objc func pretendNoClaude() {
        FirstRun.pretend = FirstRun.pretend.isEmpty ? [.claude: .missing, .chatgpt: .missing] : [:]
        store.first?.lookAgain()
    }

    // MARK: keys

    /// Starts listening for the keys they chose. While they choose others, the old ones do nothing.
    @discardableResult
    func takeKeys() -> Bool {
        for id: UInt32 in [2, 3] { HotKeys.shared.off(id) }
        let k = store.keys
        grip = Grip(k, now: Down(NSEvent.modifierFlags))
        guard !store.choosing, let code = k.key else { return true }
        func act(_ shift: Bool) -> (Bool) -> Void {
            { [weak self] pressed in
                let t = ProcessInfo.processInfo.systemUptime
                if pressed { self?.down(shift: shift, at: t) } else { self?.up(at: t) }
            }
        }
        guard HotKeys.shared.on(2, UInt32(code), k.carbon, alone: true, act(false)) else {
            pill.show("Another app uses \(k.name). Choose other keys in Settings", .warn, for: 6)
            return false
        }
        if !k.mods.contains(.shift) { HotKeys.shared.on(3, UInt32(code), Shortcut(mods: k.mods.union([.shift]), key: code).carbon, act(true)) }
        return true
    }

    func key(_ e: NSEvent) {
        if store.choosing { return }
        if e.cgEvent?.getIntegerValueField(.eventSourceUserData) == ourPaste { return }
        if e.type == .keyDown {
            if e.keyCode == 179 { return }          // what Fn sends by itself
            if e.keyCode == grip.s.key { return }   // their own keys, not another shortcut
            grip.other()
            if holder.busy, e.keyCode == 53 {
                holder.drop()
                if let r = store.records.first { copy(r.wrote) }
                pill.show("It is copied. Command + V puts it anywhere", .wait, for: 3)
            }
            if handsFree { if e.keyCode == 53 { cancel("Cancelled") } }
            else if live != nil { cancel(nil) }  // the keys were part of another shortcut
            return
        }
        let alone = grip.s.alone
        for s in grip.change(Down(e.modifierFlags), at: e.timestamp, free: handsFree, touched: { touchedKeys(since: $0, mouse: alone) }) { heed(s, at: e.timestamp) }
    }

    func heed(_ s: Grip.Say, at t: TimeInterval) {
        switch s {
        case .down(let shift): down(shift: shift, at: t)
        case .up: up(at: t)
        case .shift: if live != nil, writer == nil, !handsFree { mode = other }  // Shift came a moment later
        case .broken:
            if swallowUp { swallowUp = false } else if live != nil, !handsFree { cancel(nil) }
        case .wait:
            DispatchQueue.main.asyncAfter(deadline: .now() + Grip.pause) { [weak self] in
                guard let self, let from = self.grip.waiting, from == t else { return }
                for s in self.grip.still(touchedKeys(since: from, mouse: true)) { self.heed(s, at: from) }
            }
        }
    }

    var other: Mode { store.mode == .english ? .spoken : .english }

    func down(shift: Bool, at: TimeInterval) {
        // In the first run the key only talks at the last step. Before that it shows that it works.
        if let f = store.first {
            guard f.step == .say, case .ready = f.ear else {
                if f.step == .key { f.tried() } else if f.step == .say { f.tooEarly() }  // never silent: the screen answers the press
                return
            }
            if live == nil {
                // One sentence is what the setup asks for. A press after it must not start a talk that nobody sees: it once went on for five minutes behind the finished setup.
                guard f.wrote.isEmpty, !f.writing else { return }
                f.starts()
            }
        }
        if handsFree {
            swallowUp = true
            finish()
            return
        }
        guard live == nil else { return }
        // The part that hears is still coming: say so, with how far it is. A talk now would be heard by nobody.
        if EarFetch.shared.state != .ready {
            EarFetch.shared.start()
            return pill.show(EarFetch.shared.line.isEmpty ? "One moment" : EarFetch.shared.line, .warn, for: 6)
        }
        if holder.busy { holder.drop(); if let r = store.records.first { copy(r.wrote) } }  // the text they did not place yet stays copied
        Sound.shared.stop()  // the microphone must not hear an old recording
        let allowed = AVCaptureDevice.authorizationStatus(for: .audio)
        guard allowed == .authorized else {
            if allowed == .notDetermined { AVCaptureDevice.requestAccess(for: .audio) { _ in } }
            else { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!) }
            pill.show("Allow the microphone for Sayit first", .warn, for: 5)
            return
        }
        if store.pauses { hush.begin() }
        mode = shift ? other : store.mode
        began = at
        lastVoice = Date()
        ending = nil
        let m = Live(hear: { [ear] in try ear.hear($0, from: $1, of: $2, last: $3) })
        live = m
        ahead = Ahead(writer: { [weak self, weak m] in DispatchQueue.main.sync { self?.live === m ? self?.writer : nil } },
                      reader: { [weak self, weak m] in DispatchQueue.main.sync { self?.live === m ? self?.reader : nil } },
                      before: { [weak self] r in DispatchQueue.main.sync { self?.saidBefore(r) ?? "" } })
        m.settled = { [weak ahead] in ahead?.add($0) }
        var heardYet = false
        mic.start({ [weak self] s in
            let l = m.feed(s)
            DispatchQueue.main.async {
                guard let self, self.live === m else { return }
                if !heardYet { heardYet = true; self.showListening() }
                self.pill.level(l)
                self.store.first?.level = min(1, l * 9)
                if l > 0.006 { self.lastVoice = Date() }
                self.countDown()
            }
        }, failed: { [weak self] why in
            log("mic: \(why)")
            DispatchQueue.main.async {
                guard let self, self.live === m else { return }
                self.cancel(nil)
                self.pill.show("The microphone did not open", .bad, for: 4)
            }
        })
        ear.warm(store.onlyMe ? m.raw : nil)
        card.gone()
        pill.show("Starting", .wait)
        watchMic(m, since: Date())
        let l = DispatchWorkItem { [weak self] in self?.finish() }
        limit = l
        DispatchQueue.main.asyncAfter(deadline: .now() + Ending.most, execute: l)
        // Something selected in a text box: this talk is about that text. With Shift it is always plain dictation.
        if !shift, store.canEdit {
            let front = NSWorkspace.shared.frontmostApplication
            look.async {
                guard let p = Picked.now(front) else { return }
                DispatchQueue.main.async {
                    guard self.live === m else { return }
                    if p.tooLong {
                        self.cancel(nil)
                        self.pill.show("That selection is too long. Select a smaller part", .warn, for: 5)
                        return
                    }
                    self.picked = p
                    if heardYet { self.showListening() }
                }
            }
        }
        // Claude starts once this is clearly not part of another shortcut.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self, self.live === m, self.writer == nil else { return }
            self.writer = try? Writer(self.picked == nil ? self.mode : .edit)
            let front = Spot.target().spot.app
            self.look.async {
                let to = Reader.now(front)
                DispatchQueue.main.async { if self.live === m { self.reader = to } }
            }
        }
    }

    func up(at: TimeInterval) {
        if swallowUp { swallowUp = false; return }
        guard live != nil, !handsFree else { return }
        if at - began < 0.5 {  // a click, not a hold
            handsFree = true
            showListening()
            return
        }
        finish()
    }

    /// It ends by itself when they walked away, and after 10 minutes. They see it coming, and nothing they said is lost.
    func countDown() {
        let left = Ending.of(quiet: handsFree ? Date().timeIntervalSince(lastVoice) : 0, talked: ProcessInfo.processInfo.systemUptime - began)
        guard left != ending else { return }
        ending = left
        switch left {
        case nil: showListening()
        case .quiet(0): finish()
        case .quiet(let s): pill.show("Still there? Writing this in \(s)", .live, keys: true)
        case .long(let s): pill.show("10 minutes is the most. Writing in \(s)", .live, keys: handsFree)
        }
    }

    func showListening() {
        let what = picked != nil ? "Say what to change" : mode == .english ? "Listening" : "Listening, as spoken"
        pill.show(what, .live, keys: handsFree)
    }

    /// A microphone can die in the middle (a headset goes off). Then nothing arrives, not even silence.
    func watchMic(_ m: Live, since: Date) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self, self.live === m else { return }
            switch MicHealth.of(opened: since, last: m.lastSound, now: Date()) {
            case .fine: self.watchMic(m, since: since)
            case .stopped:
                log("mic stopped sending sound")
                self.finish()
                self.pill.show("The microphone stopped. Writing what you said", .warn)
            case .silent:
                log("mic sent no sound")
                self.cancel(nil)
                self.pill.show("No sound comes from the microphone", .bad, for: 5)
            }
        }
    }

    func cancel(_ why: String?) {
        limit?.cancel()
        if live != nil { mic.stop { [hush] in hush.end() } }
        live = nil
        ahead = nil
        reader = nil
        picked = nil
        writer?.stop()
        writer = nil
        handsFree = false
        store.first?.ends()
        if let why { pill.show(why, .wait, for: 1.2) } else { rest() }
    }

    func rest() { if waiting > 0 { pill.show("Writing", .busy) } else { pill.gone() } }

    // MARK: from sound to the cursor

    let look = DispatchQueue(label: "sayit.look", qos: .userInitiated)

    /// Who will read it, when the first look worked. On a slow moment a browser does not tell its site: then look again.
    func sure(_ r: Reader?, _ app: String) -> Reader? {
        guard let r, r.name.hasSuffix(app), !(r.kind == "other" && r.name == app) else { return nil }
        return r
    }

    /// What they are busy with, for the writer.
    func saidBefore(_ to: Reader) -> String { Before.of(store.records, for: to) }

    func finish() {
        guard let m = live else { return }
        limit?.cancel()
        let closed = DispatchSemaphore(value: 0)
        mic.stop { [hush] in closed.signal(); hush.end() }
        let w = writer
        let mode = self.mode
        let early = ahead
        ahead = nil
        live = nil
        writer = nil
        handsFree = false
        store.first?.ends()
        store.first?.level = 0
        // Changing a text belongs to the box it was selected in. Everything else may go to the window behind, if there is no box here.
        let (spot, elsewhere) = picked == nil ? Spot.target() : (Spot.now(), false)
        let setup = store.first != nil
        let app = spot.app?.localizedName ?? "unknown"
        let known = reader
        reader = nil
        waiting += 1
        if let p = picked {
            picked = nil
            pill.show("Changing the text", .busy)
            change(p, m, w, spot, known, closed)
            return
        }
        pill.show("Writing", .busy)
        sayWhenSlow()
        jobs.async {
            let released = Date()
            closed.wait()
            let pcm = m.sound
            let length = Double(pcm.count) / 32000
            let file = self.keep(pcm)
            var fresh: Writer?
            defer { w?.stop(); fresh?.stop() }
            let to = self.sure(known, app) ?? Reader.now(spot.app)
            do {
                let before = DispatchQueue.main.sync { self.saidBefore(to) }
                let r = try turn({ try m.finish() }, mode: mode, writer: {
                    if let w, early?.used != true { return w }
                    fresh = try Writer(mode)
                    return fresh!
                }, to: to, before: before, ahead: early, parts: { m.all })
                log("\(mode.rawValue) \((length * 10).rounded() / 10)s of talk, ear \(r.earTook)s\(m.ahead ? " (read ahead)" : ""), for \(to.kind), writer \(r.writerTook)s\(r.wasAhead ? " (written ahead)" : ""), all \(seconds(since: released))s")
                let rec = self.remember(file, app, mode, r.heard, r.wrote, to, length: length, took: seconds(since: released))
                let took = seconds(since: released)
                DispatchQueue.main.async { self.deliver(rec, to: spot, elsewhere: elsewhere, took: took, setup: setup) }
            } catch let e as NoEnglish {
                log("writer: \(e.why)")
                let rec = self.remember(file, app, mode, e.heard, "", to, length: length, took: seconds(since: released))
                DispatchQueue.main.async {
                    self.waiting -= 1
                    self.store.add(rec, pick: true, wait: seconds(since: released))
                    if let f = self.store.first { self.pill.gone(); return f.got(e.heard, "", sorry: self.store.brain.sorry(e.why).components(separatedBy: ". ")[0] + ". Try again") }
                    self.copy(e.heard)
                    self.pill.show(self.store.brain.sorry(e.why), .bad, for: 6)
                }
            } catch {
                log("ear: \(error.localizedDescription)")
                let rec = self.remember(file, app, mode, "", "", to, length: length, took: seconds(since: released), failed: true)
                DispatchQueue.main.async {
                    self.waiting -= 1
                    self.store.add(rec, pick: true)
                    if let f = self.store.first { self.pill.gone(); return f.got("", "", sorry: error is NoWords ? "Too loud here. Come closer and try again" : "I could not hear that. Try again") }
                    self.pill.show(error is NoWords ? "Too loud, I could not make out the words. It is saved" : "Could not read that. It is saved, open Sayit to try again", .bad, for: 6)
                }
            }
        }
    }

    /// Once they waited 81 seconds because the internet was slow, and the app looked stuck. After 8 seconds it says what it waits for.
    func sayWhenSlow() {
        let mine = Date()
        lastEnd = mine
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            guard let self, self.lastEnd == mine, self.waiting > 0, self.live == nil else { return }
            log("still waiting after 8 s")
            self.pill.show("\(self.store.brain.name) or your internet is slow. Your words are safe", .busy)
        }
    }

    /// They selected a text and said what to do with it. The new text takes its place, or nothing changes and they are told why.
    func change(_ p: Picked, _ m: Live, _ writer: Writer?, _ spot: Spot, _ known: Reader?, _ closed: DispatchSemaphore) {
        let app = spot.app?.localizedName ?? "unknown"
        jobs.async {
            let released = Date()
            closed.wait()
            let file = self.keep(m.sound)
            var w = writer
            defer { w?.stop() }
            func tell(_ s: String, _ tone: PillState.Tone) {
                DispatchQueue.main.async {
                    self.waiting -= 1
                    if self.live == nil { self.pill.show(s, tone, for: 6) }
                }
            }
            do {
                let said = Words.always(try m.finish())
                if said.isEmpty { return tell("I heard nothing. The text is as it was", .wait) }
                if w?.mode != .edit { w?.stop(); w = try Writer(.edit) }
                let to = self.sure(known, app) ?? Reader.now(spot.app)
                let t = Date()
                guard let new = try w!.edit(p.text, said: said, to: to) else { return tell("Not clear what to change. The text is as it was", .warn) }
                log("edit of \(p.text.count) letters, writer \(seconds(since: t))s, all \(seconds(since: released))s")
                var rec = Record(id: file.lastPathComponent, at: Date(), app: app, mode: Mode.edit.rawValue, heard: said, wrote: new, reader: to)
                rec.over = p.text
                append(json(["at": ISO8601DateFormatter().string(from: rec.at), "app": app, "mode": rec.mode, "heard": said, "wrote": new, "over": p.text,
                             "audio": rec.id, "kind": to.kind, "where": to.name]) + "\n", to: place("history.jsonl"))
                DispatchQueue.main.async {
                    self.waiting -= 1
                    self.store.add(rec, pick: true)
                    self.lander.land(p.fit(new), spot, over: p.text, sent: { [weak self] in if self?.live == nil { self?.rest() } }, done: { [weak self] how in
                        guard let self else { return }
                        log("edit: \(how)")
                        if how == .landed || how == .unchecked { return }
                        self.copy(new)
                        if self.live == nil { self.pill.show(how == .moved ? "The selection changed, so I left the text. The new one is copied" : "Could not put it there. The new text is copied", .warn, for: 6) }
                    })
                }
            } catch {
                log("edit: \(error.localizedDescription)")
                tell("That did not work. The text is as it was", .bad)
            }
        }
    }

    func remember(_ file: URL, _ app: String, _ mode: Mode, _ heard: String, _ wrote: String, _ to: Reader, length: Double, took: Double, failed: Bool = false) -> Record {
        let r = Record(id: file.lastPathComponent, at: Date(), app: app, mode: mode.rawValue, heard: heard, wrote: wrote, length: length, reader: to)
        if !heard.isEmpty || failed {
            append(json(["at": ISO8601DateFormatter().string(from: r.at), "app": app, "mode": r.mode, "heard": heard,
                         "wrote": wrote, "audio": r.id, "kind": to.kind, "where": to.name, "failed": failed, "length": (length * 10).rounded() / 10, "took": took]) + "\n", to: place("history.jsonl"))
        }
        return r
    }

    /// The text goes into the text box they were in when they finished, even if they are looking at something else by now.
    func deliver(_ r: Record, to spot: Spot, elsewhere: Bool, took: Double, setup: Bool = false) {
        waiting -= 1
        if let f = store.first {  // their first sentence lands in the sky
            pill.gone()
            store.add(r, pick: true, wait: took)
            return f.got(r.heard, r.wrote, sorry: r.wrote.isEmpty ? "I heard nothing. Hold the key and try again" : "")
        }
        // It was said in the setup, and the setup is over: it is kept in History, and never typed into the app that lies behind the window.
        if setup {
            rest()
            store.add(r, pick: false, wait: took)
            return log("a sentence of the setup came after it: kept, not pasted")
        }
        guard !r.wrote.isEmpty else {
            pill.show("I heard nothing", .wait, for: 2)
            return
        }
        // Talking into Sayit's own window must not switch the page they are writing on.
        let mine = spot.app?.processIdentifier == ProcessInfo.processInfo.processIdentifier
        store.add(r, pick: !mine, wait: took)
        guard let app = spot.app, !app.isTerminated, spot.takes != .no else { return hand(r.wrote) }
        lander.land(r.wrote + " ", spot, stay: elsewhere, sent: { [weak self] in
            guard let self, self.live == nil else { return }
            self.rest()
            guard self.waiting == 0, self.store.showCard, !mine else { return }
            self.card.show(r, self.store, fix: { [weak self] in
                self?.openWindow(.history, r.id)
                self?.store.box = .fix(r.id)
            }, edit: { [weak self] in self?.openWindow(.history, r.id) })
        }, done: { [weak self] how in
            guard let self else { return }
            log(how == .landed ? "landed, checked" : how == .unchecked ? "the app took it, the box cannot be read" : "did not land: \(how)")
            switch how {
            case .landed, .unchecked:
                if elsewhere, self.live == nil { self.pill.show("It is in \(app.localizedName ?? "the window behind")", .good, for: 2.5) }
            case .notSure:
                self.copy(r.wrote)
                if self.live == nil { self.pill.show("Not sure it landed. If not, Command + V puts it there", .warn, for: 6) }
            case .notTaken, .noBox, .unreachable, .moved: self.hand(r.wrote)
            }
        })
    }

    // MARK: window

    @objc func see() { openWindow(nil, nil) }

    func openWindow(_ to: Store.Place?, _ id: String?) {
        store.go(to ?? store.where_, showing: id)
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1080, height: 720),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "Sayit"
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            w.isReleasedWhenClosed = false
            w.contentMinSize = NSSize(width: 940, height: 620)
            w.contentView = NSHostingView(rootView: Main(store: store))
            w.delegate = self
            w.center()
            w.setFrameAutosaveName("Sayit")
            window = w
            store.onLook = { [weak self] in self?.dress() }
            dress()
        }
        NSApp.setActivationPolicy(.regular)  // in the Dock and Cmd+Tab while the window is open
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func dress() { window?.appearance = NSAppearance(named: store.look.light ? .aqua : .darkAqua) }

    func windowWillClose(_ n: Notification) {
        store.go(store.where_)  // next time everything is hidden again
        NSApp.setActivationPolicy(.accessory)
    }

    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openWindow(nil, nil)
        return true
    }

    /// A menu bar app has no Edit menu, and without one Cmd+C and Cmd+V do nothing in its own window.
    func editMenu() {
        let bar = NSMenu()
        func sub(_ title: String, _ items: [(String, String, String)]) {
            let i = NSMenuItem()
            let m = NSMenu(title: title)
            for (t, a, k) in items { m.addItem(withTitle: t, action: Selector((a)), keyEquivalent: k) }
            i.submenu = m
            bar.addItem(i)
        }
        sub("Sayit", [("Close Window", "performClose:", "w"), ("Close, Sayit stays on in the menu bar", "performClose:", "q")])
        sub("Edit", [("Undo", "undo:", "z"), ("Redo", "redo:", "Z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"),
                     ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a")])
        NSApp.mainMenu = bar
    }

    /// No place for it: they show it one.
    func hand(_ s: String) {
        guard live == nil else { return copy(s) }
        log("no text box, waiting for a click")
        pill.show("Click in a text box and it lands there", .wait)
        holder.hold(s + " ") { [weak self] ok, name in
            guard let self else { return }
            log(ok ? "landed where they clicked" : "no click, the text is copied")
            if !ok { self.copy(s) }
            guard self.live == nil else { return }
            self.pill.show(ok ? "It is in \(name ?? "place")" : "It is copied. Command + V puts it anywhere", ok ? .good : .wait, for: ok ? 2 : 5)
        }
    }

    @objc func again() {
        guard let r = store.records.first(where: { !$0.failed && !$0.nowEnglish.isEmpty }) else { return }
        // The menu needs a moment to close, then their app has the focus again.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            let (spot, elsewhere) = Spot.target()
            guard spot.takes != .no else { return self.hand(r.nowEnglish) }
            self.lander.land(r.nowEnglish + " ", spot, stay: elsewhere, sent: {}, done: { how in
                log("pasted again: \(how)")
                if how != .landed, how != .unchecked { self.hand(r.nowEnglish) }
            })
        }
    }

    func copy(_ s: String) {
        board.clearContents()
        board.setString(s, forType: .string)
    }

    /// Keeps the last 100 recordings on this Mac so a wrong word can be checked by ear.
    func keep(_ pcm: Data) -> URL {
        let dir = place("audio")
        let fm = FileManager.default
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let f = dir.appendingPathComponent("\(Int(Date().timeIntervalSince1970 * 1000)).wav")
        try? wav(pcm).write(to: f)
        let all = ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasSuffix(".wav") }.sorted()
        for x in all.dropLast(100) { try? fm.removeItem(at: dir.appendingPathComponent(x)) }
        return f
    }

    // MARK: menu

    func menuNeedsUpdate(_ m: NSMenu) {
        m.removeAllItems()
        func add(_ t: String, _ a: Selector?) {
            let i = NSMenuItem(title: t, action: a, keyEquivalent: "")
            i.target = self
            m.addItem(i)
        }
        if !AXIsProcessTrusted() {
            add("Allow Sayit in Accessibility…", #selector(openAccess))
            if askedAccess { add("It is on and Sayit still does not react…", #selector(accessOver)) }
            m.addItem(.separator())
        }
        if EarFetch.shared.state != .ready { add(EarFetch.shared.line, nil); m.addItem(.separator()) }
        let fresh = Fresh.shared
        if case .new(let v) = fresh.state { add("Update to Sayit \(v)", #selector(update)); m.addItem(.separator()) }
        if case .getting(let v) = fresh.state { add("Getting Sayit \(v)…", nil); m.addItem(.separator()) }
        add("Open Sayit", #selector(see))
        if store.records.contains(where: { $0.over == nil }) { add("Fix the last one…", #selector(fixLast)) }
        if store.records.contains(where: { !$0.failed }) { add("Paste the last one again", #selector(again)) }
        if store.first == nil { add(learning ? "Reading your export…" : "Learn from a ChatGPT or Claude export…", learning ? nil : #selector(learnFromExport)) }
        if !store.records.isEmpty { add(store.hiding ? "Show everything I said" : "Hide what I said", #selector(hideAll)) }
        m.addItem(.separator())
        add("\(store.keys.name): start, and again to finish", nil)
        m.addItem(.separator())
        if FirstRun.isTestCopy {
            add("Start over as a new person", #selector(startOver))
            if store.first != nil { add(FirstRun.pretend.isEmpty ? "Try it without Claude and ChatGPT" : "Claude and ChatGPT are here again", #selector(pretendNoClaude)) }
            m.addItem(.separator())
        }
        switch fresh.state {
        case _ where Fresh.page == nil: break
        case .quiet, .newest, .failed: add("Look for a new version", #selector(lookForNew))
        default: break
        }
        add("Copy a report for help", #selector(copyReport))
        add("Quit Sayit", #selector(quit))
    }
    @objc func update() {
        guard live == nil else { return pill.show("Finish your talk first", .bad, for: 3) }
        Fresh.shared.get()
    }
    @objc func lookForNew() {
        Fresh.shared.look { [weak self] in
            guard let self, self.live == nil else { return }
            switch Fresh.shared.state {
            case .new(let v): self.pill.show("Sayit \(v) is there. Update from the menu", .good, for: 5)
            case .newest: self.pill.show("You have the newest one, \(Version.mine)", .good, for: 3)
            case .failed(let s): self.pill.show(s, .bad, for: 4)
            default: break
            }
        }
    }

    private var askedAccess = false
    @objc func openAccess() { Access.ask { [weak self] _ in self?.askedAccess = true } }
    @objc func accessOver() { Access.startOver() }
    @objc func copyReport() {
        pill.show("Looking at this Mac…", .wait, for: 20)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let r = Report.make(ask: true)
            DispatchQueue.main.async {
                NSPasteboard.general.clearContents(); NSPasteboard.general.setString(r, forType: .string)
                self?.pill.show("Copied. Paste it in a message to us", .good, for: 5)
            }
        }
    }
    @objc func fixLast() {
        guard let r = store.records.first(where: { $0.over == nil }) else { return openWindow(.home, nil) }
        openWindow(.history, r.id)
        store.box = .fix(r.id)
    }
    @objc func hideAll() { store.hiding.toggle() }
    func applicationWillTerminate(_ n: Notification) { hush.end(); hush.settle(); Link.shared.stopAll(); log("closed") }

    @objc func quit() {
        log("quit from the menu")
        ear.stop()
        NSApp.terminate(nil)
    }
}
