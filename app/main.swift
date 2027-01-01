// MARK: - Start

/// Test without a microphone:  Sayit --wav a.wav [b.wav …] | --heard "text"  [--app Slack] [--spoken] [--before "…"]
import SwiftUI
import AppKit
import AVFoundation

func test(_ args: [String]) {
    func value(_ k: String) -> String? { args.firstIndex(of: k).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } }
    let mode: Mode = args.contains("--spoken") ? .spoken : .english
    let ear = Ear()
    let heard = value("--heard")
    if args.contains("--mic-path"), let f = value("--mic-path"), let o = value("--to"),
        let file = try? AVAudioFile(forReading: URL(fileURLWithPath: f)) {
        // Sends a sound file through the same squeeze the microphone uses.
        let q = Squeeze()
        var pcm = Data()
        while file.framePosition < file.length, let b = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 2048) {
            guard (try? file.read(into: b)) != nil, b.frameLength > 0 else { break }
            q.feed(b).withUnsafeBytes { pcm.append(contentsOf: $0) }
        }
        try? wav(pcm).write(to: URL(fileURLWithPath: o))
        print("in \(Double(file.length) / file.fileFormat.sampleRate)s, out \(Double(pcm.count) / 32000)s")
        return
    }
    if let f = value("--live") { return liveTest(f, ear) }
    if args.contains("--listen") {
        // Recordings through the listening, as fast as the ear can read, and beside it the same sound read in one go.
        for f in args where f.hasSuffix(".wav") {
            guard let d = try? Data(contentsOf: URL(fileURLWithPath: f)) else { continue }
            let pcm = d.dropFirst(44).withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) }
            var reads = 0, last = 0.0
            let l = Live(hear: { c, a, r, e in
                reads += 1
                let t = Date()
                defer { last = seconds(since: t) }
                return try ear.hear(c, from: a, of: r, last: e)
            })
            ear.warm(args.contains("--everyone") ? nil : l.raw)
            for i in stride(from: 0, to: pcm.count, by: 1600) { l.feed(Array(pcm[i..<min(i + 1600, pcm.count)])); l.settle() }
            let t = (try? l.finish()) ?? ""
            print(json(["file": URL(fileURLWithPath: f).lastPathComponent, "heard": t, "whole": Words.still((try? ear.hear(pcm))?.text ?? ""), "reads": reads, "end": l.ahead ? 0 : last]))
            fflush(stdout)
        }
        return ear.stop()
    }
    if let f = value("--cuts"), let d = try? Data(contentsOf: URL(fileURLWithPath: f)) {
        // Where a recording is cut while they talk, without listening to it. --chunk: how much the microphone sends at once.
        let pcm = d.dropFirst(44).withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) }, chunk = Int(value("--chunk") ?? "") ?? 1600
        var cuts: [[Int]] = []
        let l = Live(hear: { c, a, _, _ in cuts.append([a, a + c.count]); return Said(text: "x") })
        for i in stride(from: 0, to: pcm.count, by: chunk) { l.feed(Array(pcm[i..<min(i + chunk, pcm.count)])); l.settle() }
        _ = try? l.finish()
        return print(json(["cuts": cuts, "length": pcm.count, "ahead": l.ahead]))
    }
    if let old = value("--edit"), let heard {
        do {
            let w = try Writer(.edit)
            defer { w.stop() }
            let t = Date()
            let new = try w.edit(old, said: heard, to: Reader.of(app: value("--app") ?? "Slack"))
            print(json(["wrote": new ?? "(not clear, nothing changes)", "writer": seconds(since: t)]))
        } catch { print(json(["error": error.localizedDescription])) }
        return
    }
    if args.contains("--parts"), let heard {
        // A long talk in parts, the way the app does it. The wait is only the last part.
        let words = heard.split(separator: " "), size = Int(value("--parts") ?? "") ?? 75
        guard let w = try? Writer(.english) else { return }
        defer { w.stop() }
        let to = Reader.of(app: value("--app") ?? "Slack")
        var i = 0, wait = 0.0, each: [Double] = []
        while i < words.count {
            let j = words.count - i < size * 3 / 2 ? words.count : i + size, t = Date()
            do { try w.part(words[i..<j].joined(separator: " "), to: to, before: value("--before") ?? "", last: j == words.count && !args.contains("--then-silence")) } catch { return print(json(["error": error.localizedDescription])) }
            wait = seconds(since: t); each.append(wait); i = j
        }
        if args.contains("--then-silence") {  // they paused, and only then pressed the keys: all of it was already sent
            let t = Date()
            try? w.part("", to: to, before: "", last: true)
            wait = seconds(since: t); each.append(wait)
        }
        return print(json(["wrote": w.joined ?? "(odd)", "wait": wait, "each": each, "parts": w.done]))
    }
    let files = heard != nil ? [""] : args.filter { $0.hasSuffix(".wav") }
    for f in files {
        do {
            let w = try Writer(mode)
            defer { w.stop() }
            Thread.sleep(forTimeInterval: tune("warm", 0))  // in the app it starts while they talk
            let r = try turn({ try heard ?? ear.hear(URL(fileURLWithPath: f), length: 60) }, mode: mode, writer: { w }, to: Reader.of(app: value("--app") ?? "Slack"),
                             before: value("--before") ?? "")
            print(json(["file": URL(fileURLWithPath: f).lastPathComponent, "heard": r.heard, "wrote": r.wrote,
                        "ear": r.earTook, "writer": r.writerTook]))
        } catch let e as NoEnglish { print(json(["error": e.why, "heard": e.heard])) } catch {
            print(json(["error": error.localizedDescription]))
        }
        fflush(stdout)
    }
    ear.stop()
}

signal(SIGPIPE, SIG_IGN)
let args = Array(CommandLine.arguments.dropFirst())
if let i = args.firstIndex(of: "--shot"), i + 1 < args.count {
    NSApplication.shared.setActivationPolicy(.prohibited)
    shoot(args[i + 1], i + 2 < args.count ? args[i + 2] : "shorelight")
} else if let i = args.firstIndex(of: "--link"), i + 2 < args.count, let b = Brain(rawValue: args[i + 1]), let wait = Double(args[i + 2]) {
    // For the sandbox: does what the Link button does, says each stage, and stops after so many seconds.
    NSApplication.shared.setActivationPolicy(.prohibited)
    var last = "", since = Date()
    let t = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { _ in
        let s = "\(Link.shared.at(b))"
        if s != last { last = s; since = Date(); print("stage: \(s)"); fflush(stdout) }
        // The browser has it now, and no person is here to press Authorize.
        if s == "signing", Date().timeIntervalSince(since) > 6 { Link.shared.stop(b); print("the sign-in waits for the browser: stopped"); exit(0) }
    }
    Link.shared.done = { _ in print("over: \(Link.shared.at(b)), signed in: \(b.signedIn == true)"); exit(0) }
    Link.shared.start(b)
    DispatchQueue.main.asyncAfter(deadline: .now() + wait) { Link.shared.stop(b); t.invalidate(); print("stopped after \(Int(wait))s"); exit(0) }
    RunLoop.main.run()
} else if args.contains("--about") {
    // For a test: writes the note about them from the talks in this folder, the way the app does after a dozen talks.
    NSApplication.shared.setActivationPolicy(.prohibited)
    let s = Store.shared
    print("talks: \(s.records.count), the note is empty: \(Know.blank(s.about))")
    s.learnAbout(now: true) { ok in print(ok ? "written:\n\(s.about)" : "nothing written"); exit(0) }
    RunLoop.main.run()
} else if args.contains("--doctor") {
    // What Sayit sees on this Mac. `--doctor ask` also gets one real word from each AI.
    print(Report.make(ask: args.contains("ask")))
} else if let i = args.firstIndex(of: "--icon"), i + 1 < args.count {
    NSApplication.shared.setActivationPolicy(.prohibited)
    icon(args[i + 1])
} else if let i = args.firstIndex(of: "--land"), i + 1 < args.count, let pid = pid_t(args[i + 1]) {
    let app = NSApplication.shared
    let d = LandTest(pid)
    app.delegate = d
    app.setActivationPolicy(.accessory)
    app.run()
} else if args.contains("--lend") {
    // Does anything else on this Mac take a lent text by itself, like a clipboard manager? Then "taken" would mean nothing.
    NSApplication.shared.setActivationPolicy(.prohibited)
    let l = Lander(), loan = l.lend("sayit test"), mine = board.changeCount
    RunLoop.main.run(until: Date().addingTimeInterval(3))
    print(loan.taken == nil ? "nobody touched it" : "something took it")
    l.giveBack(mine)
} else if args.contains("--where") {
    // What Sayit sees of the app in front: the kind and the site, nothing else.
    // --where Dia looks at an app that is not in front.
    let i = args.firstIndex(of: "--where")! + 1
    let app = i < args.count ? NSWorkspace.shared.runningApplications.first { $0.localizedName == args[i] } : NSWorkspace.shared.frontmostApplication
    let to = Reader.now(app)
    log("where: \(to.kind), \(to.name)")
} else if let i = args.firstIndex(of: "--movie"), i + 1 < args.count {
    #if MOVIE
    movie(args[i + 1])
    #else
    print("This needs the copy made by tools/movie.sh")
    #endif
} else if let i = args.firstIndex(of: "--social"), i + 1 < args.count {
    NSApplication.shared.setActivationPolicy(.prohibited)
    social(args[i + 1])
} else if let i = args.firstIndex(of: "--first"), i + 1 < args.count {
    NSApplication.shared.setActivationPolicy(.prohibited)
    shootFirst(args[i + 1])
} else if let i = args.firstIndex(of: "--film"), i + 1 < args.count {
    // The real film with its real movement, small in a corner and silent. A picture of that corner at every important moment.
    let app = NSApplication.shared, to = args[i + 1], seen = NSScreen.main!.visibleFrame, film = Film(), store = sampleStore("shorelight")
    app.setActivationPolicy(.accessory)
    let r = NSRect(x: seen.maxX - 1080 - 8, y: seen.minY + 8, width: 1080, height: 675)
    let f = FirstRun(store: store, start: false)
    f.set(.hello)
    f.film = true
    let real = NSWindow(contentRect: NSRect(x: r.minX + 60, y: r.minY + 20, width: 940, height: 620), styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
    real.titlebarAppearsTransparent = true
    real.contentView = NSHostingView(rootView: FirstRunView(f: f, store: store))
    real.appearance = NSAppearance(named: .darkAqua)
    func shoot(_ n: Int, _ t: Double) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        let top = NSScreen.screens[0].frame.height - r.maxY
        p.arguments = ["-x", "-t", "jpg", "-R\(Int(r.minX)),\(Int(top)),\(Int(r.width)),\(Int(r.height))", String(format: "%@/%02d-%05.2f.jpg", to, n, t)]
        try? p.run()
    }
    try? FileManager.default.createDirectory(atPath: to, withIntermediateDirectories: true)
    let e = Reel.end
    DispatchQueue.main.async {
        for (n, t) in [0.45, 0.8, 1.2, 1.9, 3.0, 4.6, 7.9, Reel.strike - 0.25, Reel.strike + 0.12, Reel.answer + 0.4, e - 0.6, e + 0.12, e + 0.4, e + 0.6, e + 0.8, e + 1.0, e + 1.25, e + 1.6, e + 2.2, e + 3.2, e + 5].enumerated() {
            if ProcessInfo.processInfo.environment["SAYIT_SHOTS"] != "none" { DispatchQueue.main.asyncAfter(deadline: .now() + t) { shoot(n, t) } }
        }
        film.play(small: r, behind: { real.level = .floating; if !real.isVisible { real.orderFrontRegardless() }; return real }, wake: { f.wakes = true }, done: { f.film = false })
        // Then the big key is pressed, inside this window only: their own pointer is not touched.
        if ProcessInfo.processInfo.environment["SAYIT_SHOTS"] != "none" {
            let at = e + 4.2, p = NSPoint(x: 470, y: 620 * (1 - Keys.at))
            func mouse(_ k: NSEvent.EventType) { if let v = NSEvent.mouseEvent(with: k, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: real.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { real.sendEvent(v) } }
            DispatchQueue.main.asyncAfter(deadline: .now() + at) { mouse(.leftMouseDown) }
            DispatchQueue.main.asyncAfter(deadline: .now() + at + 0.09) { mouse(.leftMouseUp) }
            for (n, t) in [-0.3, 0.02, 0.06, 0.10, 0.14, 0.18, 0.24, 0.32, 0.42, 0.52, 0.62, 0.9, 1.6].enumerated() { DispatchQueue.main.asyncAfter(deadline: .now() + at + t) { shoot(40 + n, t + 10) } }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + e + 7) { exit(0) }
    }
    app.run()
} else if let i = args.firstIndex(of: "--sky"), i + 1 < args.count {
    for (n, m) in [("1-night", Mood(line: 0.8)), ("2-voice", Mood(dawn: 0.2, line: 1, voice: 0.55, depth: 1)), ("3-blue", Mood(dawn: 0.5, line: 1, voice: 0.1, depth: 2)), ("4-dawn", Mood(dawn: 0.8, sun: 0.35, line: 1, voice: 0.3, depth: 4)), ("5-sun", Mood(dawn: 1, sun: 1, line: 0.6, depth: 5))] {
        if let c = Sky.shared.still(m) { try? NSBitmapImageRep(cgImage: c).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(args[i + 1])/\(n).png")) }
    }
} else if let i = args.firstIndex(of: "--export"), i + 1 < args.count {
    // How long an export takes to read, and how many messages are in it. Never a word of it.
    let t = Date(), n = (try? Know.export(URL(fileURLWithPath: args[i + 1])))?.count
    print("\(n.map(String.init) ?? "nothing") messages in \(seconds(since: t))s")
} else if let i = args.firstIndex(of: "--know"), i + 1 < args.count {
    // Learns from the chats on this Mac into that folder. It prints how many and how long, never a word of it.
    let to = URL(fileURLWithPath: args[i + 1]), t = Date(), chats = Know.chats()
    try? FileManager.default.createDirectory(at: to, withIntermediateDirectories: true)
    for (b, l) in chats { print(b.name, l.count, "messages") }
    let lines = chats.flatMap(\.1), kept = lines.compactMap { l in Know.clean(l.text).map { Know.Line(at: l.at, text: $0) } }
    let (found, usual) = Know.count(kept.sorted { $0.at < $1.at })
    print("read and counted in \(seconds(since: t))s: \(kept.count) kept, \(found.count) words worth a look, \(Know.askWords(found).count + Know.askTerms(usual).count) letters to send, dialect", Know.dialect(kept).map { "\($0.best.rawValue) \(Int($0.sure * 100))%" } ?? "not clear")
    try? found.map { "\($0.word)\t\($0.times)\t\($0.days)" }.joined(separator: "\n").write(to: to.appendingPathComponent("found.tsv"), atomically: true, encoding: .utf8)
    if args.contains("--count") { exit(0) }
    var first: Double?
    do {
        let r = try Know.learn(lines, name: NSFullUserName(), brain: args.contains("--chatgpt") ? .chatgpt : .claude, star: { _ in if first == nil { first = seconds(since: t) } })
        try JSONEncoder().encode(r.words).write(to: to.appendingPathComponent("words.json"))
        try (r.person.about + "\n" + r.person.says.joined(separator: "\n")).write(to: to.appendingPathComponent("about.txt"), atomically: true, encoding: .utf8)
        print("first word after \(first ?? 0)s, all \(r.words.count) after \(seconds(since: t))s, about \(r.person.about.count) letters, \(r.person.says.count) expressions, dialect \(r.person.dialect?.rawValue ?? "unknown")")
    } catch { print("no:", error.localizedDescription) }
} else if let i = args.firstIndex(of: "--hush"), i + 1 < args.count {
    // Pauses and resumes for real, but only the app named here. It must be the one that plays, or nothing is sent.
    guard Hush.macLook() == .init(playing: true, app: args[i + 1]) else { print("\(args[i + 1]) is not what plays now"); exit(1) }
    let h = Hush(), t = Date()
    h.begin(); h.settle()
    print("paused in \(seconds(since: t))s", Hush.macLook().map { "\($0)" } ?? "-")
    Thread.sleep(forTimeInterval: 1)
    let u = Date()
    h.end(); h.settle()
    print("went on in \(seconds(since: u))s")
    h.begin(); h.settle()
    print("again at once:", Hush.macLook().map { "\($0)" } ?? "-")
    h.end(); h.settle()
} else if args.contains("--press") {
    NSApplication.shared.setActivationPolicy(.accessory)
    NSApp.finishLaunching()
    pressTest()
} else if args.contains("--try") {
    NSApplication.shared.setActivationPolicy(.prohibited)
    tryOut()
} else if args.contains("--wav") || args.contains("--heard") || args.contains("--mic-path") || args.contains("--live") || args.contains("--cuts") || args.contains("--listen") {
    test(args)
} else {
    let app = NSApplication.shared
    let delegate = App()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
