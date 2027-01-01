// The first minutes of a new person. Six steps, one night: it begins dark and ends with the sun coming out of their voice.
// This file knows what happens. How it looks is in FirstRunView.swift.
import AVFoundation
import AppKit
import SwiftUI

final class FirstRun: ObservableObject {
    enum Step: Int, CaseIterable { case hello, brain, know, hear, key, say }
    enum Here: Equatable { case looking, missing, signedOut, ready }
    enum Knowing: Equatable { case ask, reading, done, tooFew, failed(String) }

    /// Where it looks. The checks and the pictures give it a pretend Mac.
    struct Probe {
        var brain: (Brain) -> Here
        var chats: () -> [(Brain, [Know.Line])]
        var mic: () -> Bool?      // nil: not asked yet
        var access: () -> Bool
        var other: () -> Bool     // another Sayit is open, and both would listen
        var name: () -> String

        static let mac = Probe(
            brain: { b in FirstRun.pretend[b] ?? (b.signedIn.map { $0 ? .ready : .signedOut } ?? .missing) },
            chats: { Know.chats() },
            mic: { switch AVCaptureDevice.authorizationStatus(for: .audio) { case .authorized: true; case .notDetermined: nil; default: false } },
            access: { AXIsProcessTrusted() },
            other: { !FirstRun.others.isEmpty },
            name: { NSFullUserName() })
    }
    /// Only in the test copy: "what if Claude was not here?", without touching the real one.
    static var pretend: [Brain: Here] = [:]
    static var others: [NSRunningApplication] {
        ["com.aboessa.sayit", "com.aboessa.sayit.new"].filter { $0 != Bundle.main.bundleIdentifier }.flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0) }
    }

    static var isTestCopy: Bool { Bundle.main.bundleIdentifier == "com.aboessa.sayit.new" }
    /// Somebody who already talks with Sayit never sees this.
    static var needed: Bool { !UserDefaults.standard.bool(forKey: "firstDone") && rows("history.jsonl").isEmpty }

    @Published private(set) var step: Step { didSet { UserDefaults.standard.set(step.rawValue, forKey: "firstStep"); arrived() } }
    @Published private(set) var back = false              // which way the last move went
    @Published private(set) var brains: [Brain: Here] = [.claude: .looking, .chatgpt: .looking]
    @Published var pick: Brain? { didSet { if let pick, pick != oldValue { store.brain = pick } } }
    @Published private(set) var counts: [(brain: Brain, n: Int, since: Date?)] = []
    @Published private(set) var knowing = Knowing.ask
    @Published private(set) var stars: [Word] = []
    /// From where it learns. Until they choose: what is here already, or else the AI they picked.
    enum Source { case mac, chatgpt, claude, export }
    @Published private var way: Source?
    var source: Source { get { way ?? (messages >= 15 ? .mac : pick == .claude ? .claude : .chatgpt) } set { way = newValue } }
    @Published private(set) var person: Know.Person?
    @Published var dialect = Know.spoken { didSet { Know.spoken = dialect } }
    @Published private(set) var waitsForCopy = false       // they are asking their own AI in the browser
    @Published private(set) var mic: Bool?
    @Published private(set) var access = false
    @Published private(set) var other = false
    @Published private(set) var ear = EarFetch.State.ready
    @Published private(set) var pressed = 0                // how often their key was tried
    @Published private(set) var talking = false
    @Published private(set) var heard = ""
    @Published private(set) var wrote = ""
    @Published private(set) var sorry = ""
    /// The opening film is on: the window behind it shows only the sky.
    @Published var film = false
    /// The film is about to fold into the window: its sky has to be there already.
    var wakes = false
    /// Shows the opening again.
    var replay: () -> Void = {}
    var level: Float = 0

    let probe: Probe
    let store: Store
    let fetch = EarFetch()
    /// The microphone, on or off, to show them that it hears.
    var listen: (Bool) -> Void = { _ in }
    var finished: () -> Void = {}
    private var tick: Timer?
    private var asking = Set<Brain>()
    private var gone = Set<String>()
    private var copied = 0
    private let watches: Bool

    init(store: Store, probe: Probe = .mac, start: Bool = true) {
        self.store = store
        self.probe = probe
        watches = start
        step = Step(rawValue: UserDefaults.standard.integer(forKey: "firstStep")) ?? .hello
        guard start else { return }
        fetch.changed = { [weak self] s in self?.ear = s }
        fetch.start()
        look()
        tick = Timer.scheduledTimer(withTimeInterval: 1.4, repeats: true) { [weak self] _ in self?.look() }
        arrived()
    }

    // MARK: moving

    var canGoOn: Bool {
        switch step {
        case .hello, .know: true
        case .brain: pick.map { brains[$0] == .ready } ?? false
        case .hear: mic == true && access
        case .key: !other
        case .say: !wrote.isEmpty
        }
    }
    func next() {
        guard canGoOn else { return }
        guard let n = Step(rawValue: step.rawValue + 1) else { return finish() }
        back = false
        step = n
    }
    func previous() {
        guard let p = Step(rawValue: step.rawValue - 1) else { return }
        back = true
        step = p
    }
    /// "Later" is always allowed. What is missing can be done in Settings.
    func skip() { step == .say ? finish() : { back = false; step = Step(rawValue: step.rawValue + 1)! }() }

    func finish() {
        tick?.invalidate()
        listen(false)
        UserDefaults.standard.set(true, forKey: "firstDone")
        UserDefaults.standard.removeObject(forKey: "firstStep")
        log("first run done")
        finished()
    }

    private func arrived() {
        listen(step == .hear && mic == true)
        if watches { Tune.shared.micOpen = step == .hear && mic == true }
        level = 0
        if step == .know, counts.isEmpty, watches { count() }
        if step == .key, watches { store.chooseKeys() } else { store.stopChoosing() }
        if watches { look() }
    }

    // MARK: looking

    /// Every moment again, so what they do in another window shows here by itself.
    func look() {
        let m = probe.mic(), a = probe.access(), o = probe.other()
        if m != mic { mic = m; if step == .hear { listen(m == true); if watches { Tune.shared.micOpen = m == true } } }
        if a != access { access = a }
        if o != other { other = o }
        if step == .brain || step == .hello { for b in Brain.allCases where brains[b] != .ready { ask(b) } }
        if waitsForCopy { checkCopy() }
    }
    private func ask(_ b: Brain) {
        guard asking.insert(b).inserted else { return }
        DispatchQueue.global(qos: .userInitiated).async { [probe] in
            let h = probe.brain(b)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.asking.remove(b)
                self.found(b, h)
            }
        }
    }
    func found(_ b: Brain, _ h: Here) {
        let was = brains[b]
        if was != h { brains[b] = h }
        // The first one that is ready is picked for them. They can change it.
        if h == .ready, pick == nil || (was != .looking && was != .ready && step == .brain) { pick = b }
    }
    /// For the test copy, when it stops pretending.
    func lookAgain() { brains = [.claude: .looking, .chatgpt: .looking]; pick = nil; look() }

    // MARK: getting to know them

    private func count() {
        DispatchQueue.global(qos: .userInitiated).async { [probe] in
            let c = probe.chats().map { (brain: $0.0, n: $0.1.count, since: $0.1.map(\.at).min()) }
            DispatchQueue.main.async { [weak self] in self?.counts = c }
        }
    }
    var messages: Int { counts.reduce(0) { $0 + $1.n } }

    func learnNow() {
        switch source { case .mac: read(); case .chatgpt: askInBrowser(.chatgpt); case .claude: askInBrowser(.claude); case .export: chooseExport() }
    }
    func read() { read { [probe] in probe.chats().flatMap(\.1) } }
    /// Their export: the ZIP, the folder it unpacks to, or the conversations file itself.
    func bring(_ u: URL) { read { try Know.export(u) } }
    func chooseExport() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true
        p.message = "The export of your ChatGPT or Claude: the ZIP, or the folder it became"
        p.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        p.begin { [weak self] r in if r == .OK, let u = p.url { self?.bring(u) } }
    }
    private func read(_ lines: @escaping () throws -> [Know.Line]) {
        guard knowing != .reading, let brain = pick else { return }
        knowing = .reading
        stars = []
        gone = []
        let t = Date()
        DispatchQueue.global(qos: .userInitiated).async { [probe] in
            do {
                let r = try Know.learn(try lines(), name: probe.name(), brain: brain,
                                       star: { w in DispatchQueue.main.async { [weak self] in self?.shine(w) } }, met: { p in DispatchQueue.main.async { [weak self] in self?.meet(p) } })
                DispatchQueue.main.async { [weak self] in
                    log("knows \(r.words.count) words after \(seconds(since: t))s")
                    self?.keep()
                    self?.knowing = .done
                }
            } catch {
                log("knowing: \(error.localizedDescription)")
                DispatchQueue.main.async { [weak self] in self?.knowing = error.localizedDescription.contains("few") ? .tooFew : .failed(brain.sorry(error.localizedDescription).components(separatedBy: ". ")[0]) }
            }
        }
    }
    func shine(_ w: Word) { if !gone.contains(w.word), !stars.contains(where: { $0.word.lowercased() == w.word.lowercased() }) { stars.append(w) } }
    func meet(_ p: Know.Person) {
        person = p
        if let d = p.dialect { dialect = d }
    }
    /// They clicked a word away. It never comes back by itself.
    func forget(_ w: Word) {
        gone.insert(w.word)
        stars.removeAll { $0.id == w.id }
        if knowing == .done { keep() }
    }
    private func keep() {
        for w in stars { store.save(w) }
        store.words.removeAll { gone.contains($0.word) }
        Words.save(store.words)
        if let p = person, !p.about.isEmpty {
            store.about = ([p.about] + (p.says.isEmpty ? [] : ["What they say, and what they mean by it: " + p.says.joined(separator: "; ") + "."])).joined(separator: "\n")
            store.saveAbout()
        }
    }

    // MARK: asking their own AI in the browser

    /// The question for a chat on the web. The answer has the same shape as our own, so the same reader takes it.
    static let question = """
        I am setting up Sayit, a dictation app on my Mac. I talk Arabic with English words in it, and it has to know my names and terms. From what you remember about me and from our past chats, answer in one code block, nothing outside it, in exactly this shape:

        SAYIT
        ABOUT: 2 to 4 short sentences about me: what I do, for whom, what I work on now, the tools I use, who I write to.
        DIALECT: egyptian, gulf, levantine, iraqi, sudanese, maghrebi or unknown
        SAYS: up to 8 expressions I use, each as "expression = what I mean by it", with ; between
        then one line for each name or term from my life and work, up to 100, the most important first:
        right spelling | how an Arabic speaker's saying of it is written in Arabic letters, 1 to 3 ways with commas | what it is, at most 8 words

        People, companies, clients, tools, projects, places and special terms of my field. No passwords, no numbers, nothing about health, money or family trouble.
        """
    func askInBrowser(_ b: Brain) {
        let q = Self.question.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        copied = NSPasteboard.general.changeCount
        waitsForCopy = true
        if let u = URL(string: b == .claude ? "https://claude.ai/new?q=\(q)" : "https://chatgpt.com/?prompt=\(q)") { NSWorkspace.shared.open(u) }
    }
    func stopWaiting() { waitsForCopy = false }
    private func checkCopy() {
        let p = NSPasteboard.general
        guard p.changeCount != copied else { return }
        copied = p.changeCount
        guard let s = p.string(forType: .string), s.contains("SAYIT"), !s.contains("I am setting up Sayit") else { return }
        waitsForCopy = false
        take(s)
        NSApp.activate(ignoringOtherApps: true)
    }
    func take(_ s: String) {
        knowing = .reading
        meet(Know.person(s))
        let w = s.split(separator: "\n").compactMap { Know.word(String($0)) }.prefix(120)
        // One after the other, so they can see them come.
        for (i, x) in w.enumerated() { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3 + 0.05 * Double(i)) { [weak self] in self?.shine(x) } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6 + 0.05 * Double(w.count)) { [weak self] in
            guard let self else { return }
            self.keep()
            self.knowing = w.isEmpty ? .tooFew : .done
        }
    }

    // MARK: permissions

    func allowMic() {
        if mic == false { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!); return }
        AVCaptureDevice.requestAccess(for: .audio) { [weak self] _ in DispatchQueue.main.async { self?.look() } }
    }
    func allowAccess() {
        AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    }
    func closeOther() { for a in Self.others { a.terminate() } }

    // MARK: their key and their first sentence

    func tried() { pressed += 1; if watches { Tune.shared.key() } }
    func starts() { if watches { Tune.shared.micOpen = true }; talking = true; heard = ""; wrote = ""; sorry = "" }
    func ends() { talking = false; if watches { Tune.shared.micOpen = false } }
    /// The first sentence. nil English: something went wrong, and they are told what.
    func got(_ arabic: String, _ english: String, sorry why: String = "") {
        talking = false
        heard = arabic
        wrote = english
        sorry = why
        if watches { Tune.shared.micOpen = false; if !english.isEmpty { Tune.shared.sunrise() } }
    }

    // MARK: guides

    /// The makers' own lines, from their own pages. Sayit never runs them, it only sees when it is done.
    static func line(_ b: Brain) -> String { b == .claude ? "curl -fsSL https://claude.ai/install.sh | bash" : "curl -fsSL https://chatgpt.com/codex/install.sh | sh" }
    static func signIn(_ b: Brain) -> String { b == .claude ? "claude" : "codex login" }
    func openApp(_ b: Brain) { if let a = b.app { NSWorkspace.shared.open(a) } }
    func openTerminal() { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")) }

    /// For the pictures and the checks.
    func set(_ s: Step, brains b: [Brain: Here]? = nil, pick p: Brain? = nil, counts c: [(Brain, Int, Date?)]? = nil, knowing k: Knowing? = nil, stars w: [Word]? = nil, person q: Know.Person? = nil,
             mic m: Bool?? = nil, access a: Bool? = nil, other o: Bool? = nil, ear e: EarFetch.State? = nil, waits: Bool? = nil) {
        step = s
        if let b { brains = b }; if let p { pick = p }; if let c { counts = c.map { (brain: $0.0, n: $0.1, since: $0.2) } }; if let k { knowing = k }; if let w { stars = w }; if let q { meet(q) }
        if let m { mic = m }; if let a { access = a }; if let o { other = o }; if let e { ear = e }; if let waits { waitsForCopy = waits }
    }
}

// MARK: - The speech model

/// Gets the ear while the person reads and chooses. It goes on where it stopped, and says so when the internet is gone.
final class EarFetch {
    enum State: Equatable { case ready, getting(Double), waiting(Double), failed(String) }
    private(set) var state = State.getting(0) { didSet { if state != oldValue { let s = state; DispatchQueue.main.async { self.changed(s) } } } }
    var changed: (State) -> Void = { _ in }
    private let q = DispatchQueue(label: "sayit.fetch", qos: .utility)
    private var p: Process?

    static var here: Bool {
        FileManager.default.isExecutableFile(atPath: place("ear/bin/python").path) && FileManager.default.fileExists(atPath: place("models/cohere-2-4bit/model.safetensors").path)
            && FileManager.default.fileExists(atPath: place("models/voxlock/enroll.onnx").path)
    }

    func start() {
        if Self.here { state = .ready; return }
        q.async { [self] in
            // The other Sayit on this Mac has it: a copy that takes no space and no time.
            let sister = base.deletingLastPathComponent().appendingPathComponent("Sayit")
            if sister != base, FileManager.default.fileExists(atPath: sister.appendingPathComponent("models/cohere-2-4bit/model.safetensors").path) {
                try? FileManager.default.createDirectory(at: place("models"), withIntermediateDirectories: true)
                for f in ["ear", "models/cohere-2-4bit", "models/voxlock"] where !FileManager.default.fileExists(atPath: place(f).path) {
                    try? FileManager.default.copyItem(at: sister.appendingPathComponent(f), to: place(f))
                }
                if Self.here { log("the ear came from the other Sayit"); state = .ready; return }
            }
            run()
        }
    }
    private func run() {
        guard let script = asset("ear/get.sh") else { state = .failed("A part of Sayit is missing. Install it again"); return }
        var tries = 0, last = 0.0
        while !Self.here {
            let p = Process(), out = Pipe()
            p.executableURL = URL(fileURLWithPath: "/bin/bash")
            p.arguments = [script.path]
            p.environment = ["HOME": NSHomeDirectory(), "PATH": "\(NSHomeDirectory())/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin", "SAYIT_HOME": base.path]
            p.standardOutput = out
            p.standardError = FileHandle.nullDevice
            guard (try? p.run()) != nil else { state = .failed("The setup did not start"); return }
            self.p = p
            var rest = Data(), stop = ""
            while case let d = out.fileHandleForReading.availableData, !d.isEmpty {
                rest.append(d)
                while let n = rest.firstIndex(of: 10) {
                    let l = String(decoding: rest[rest.startIndex..<n], as: UTF8.self)
                    rest = Data(rest[rest.index(after: n)...])
                    if l.hasPrefix("P "), let v = Double(l.dropFirst(2)) { last = max(last, v / 100); state = .getting(last) }
                    if l.hasPrefix("W") { state = .waiting(last) }
                    if l.hasPrefix("E ") { stop = String(l.dropFirst(2)) }
                }
            }
            p.waitUntilExit()
            if Self.here { break }
            if !stop.isEmpty { log("ear: \(stop)"); state = .failed(stop); return }
            tries += 1
            state = .waiting(last)
            Thread.sleep(forTimeInterval: min(20, Double(tries) * 3))
        }
        state = .ready
    }
    func again() { state = .getting(0); start() }
    func stop() { p?.terminate() }
}
