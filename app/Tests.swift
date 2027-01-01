// Pictures and checks that run without a microphone and without touching their window.
import AppKit
import Carbon
import SwiftUI

func sampleStore(_ look: String) -> Store {
    let now = Date()
    let r = [
        Record(id: "1", at: now.addingTimeInterval(-120), app: "Slack", mode: "english",
               heard: "محتاجين نظبط الـ drivability قبل ما نبعت الكامبين الجديدة يوم الاحد، وبعدين نشوف الـ reply rate ونقرر هنكمل ولا لأ.",
               wrote: "We need to fix the drivability before we send the new campaign on Sunday, then check the reply rate and decide whether to continue.", length: 9.4),
        Record(id: "2", at: now.addingTimeInterval(-900), app: "Warp", mode: "english", heard: "كبر اللوجو لا سيبه زي ما هو وصغر الهيدلاين",
               wrote: "Keep the logo as it is and make the headline smaller.", length: 4, said: "كبر اللوجو لا سيبه زي ما هو وصغر الهيدلاين",
               english: "Leave the logo as it is and make the headline smaller.", note: "سيبه means leave it alone"),
        Record(id: "3", at: now.addingTimeInterval(-3000), app: "Claude", mode: "english", heard: "اكتبلي ايميل للعميل بقوله ان المشروع هيتأخر يومين",
               wrote: "Write me an email to the client telling them the project will be two days late.", length: 5),
        Record(id: "4", at: now.addingTimeInterval(-90000), app: "Notion", mode: "english", heard: "خلينا نأجل الميتنج لبكرة",
               wrote: "Let's move the meeting to tomorrow.", length: 3),
    ]
    let w = [
        Word(word: "Clay", heard: [.init(text: "كلاي"), .init(text: "clear"), .init(text: "كلي")], note: "the GTM data tool"),
        Word(word: "deliverability", heard: [.init(text: "drivability", always: true), .init(text: "دليفرابيليتي")], note: "cold emails landing in the inbox, not spam"),
        Word(word: "Northwind", heard: [.init(text: "نورث ويند")], note: "my brand"),
        Word(word: "HeyReach", heard: [.init(text: "هاي ريتش"), .init(text: "high reach")], note: "the LinkedIn outreach tool"),
        Word(word: "ICP", heard: [.init(text: "اي سي بي")], note: "ideal customer profile"),
    ]
    return Store(sample: r, words: w, look: Look.named(look))
}

func png<V: View>(_ v: V, _ size: NSSize?, _ to: String, light: Bool = false) {
    let h = NSHostingView(rootView: v)
    let size = size ?? h.fittingSize
    let w = NSWindow(contentRect: NSRect(origin: NSPoint(x: -9000, y: -9000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
    w.isReleasedWhenClosed = false
    w.appearance = NSAppearance(named: light ? .aqua : .darkAqua)
    w.contentView = h
    h.frame = NSRect(origin: .zero, size: size)
    h.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.5))
    guard let rep = h.bitmapImageRepForCachingDisplay(in: h.bounds) else { return }
    h.cacheDisplay(in: h.bounds, to: rep)
    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: to))
}

func shoot(_ to: String, _ look: String) {
    let size = NSSize(width: 1080, height: 720)
    let l = Look.named(look)
    for p in Store.Place.allCases {
        let s = sampleStore(look)
        s.where_ = p
        png(Main(store: s), size, "\(to)/\(look)-\(p.rawValue).png", light: l.light)
    }
    for p in [Store.Place.home, .history, .words] {
        let s = sampleStore(look)
        s.go(p, showing: s.records[1].id)
        png(Main(store: s), NSSize(width: 1080, height: 1080), "\(to)/\(look)-\(p.rawValue)-one.png", light: l.light)
    }
    png(Main(store: sampleStore(look)), NSSize(width: 1080, height: 1080), "\(to)/\(look)-home-tall.png", light: l.light)
    for b in Brain.allCases {
        let v = sampleStore(look)
        v.brain = b
        v.go(.settings)
        png(Main(store: v), NSSize(width: 1080, height: 1180), "\(to)/\(look)-settings-\(b.rawValue).png", light: l.light)
    }
    UserDefaults.standard.removeObject(forKey: "brain")
    let changed = sampleStore(look)
    var c = Record(id: "6", at: Date(), app: "Slack", mode: "edit", heard: "خليها أقصر وشيل الاعتذار", wrote: "The report is ready, I'll send it tomorrow morning")
    c.over = "Hey, I'm really sorry for the delay on this. I just wanted to let you know that the report is now ready and I will be sending it over to you tomorrow morning."
    changed.add(c, pick: true)
    changed.go(.history, showing: c.id)
    png(Main(store: changed), size, "\(to)/\(look)-changed.png", light: l.light)
    let bad = sampleStore(look)
    bad.add(Record(id: "5", at: Date(), app: "Dia", mode: "english", heard: "", wrote: "", length: 21), pick: true)
    bad.where_ = .history
    png(Main(store: bad), size, "\(to)/\(look)-failed.png", light: l.light)
    let s = sampleStore(look)
    s.go(.history, showing: "1")
    let box = ZStack {
        Main(store: s)
        Color.black.opacity(0.55)
        FixBox(store: s, record: s.records[0], editing: nil, marked: [3], right: "deliverability").environment(\.look, l)
    }
    png(box, size, "\(to)/\(look)-fix.png", light: l.light)
    png(CardView(r: s.records[0], look: l, fix: {}, edit: {}, copy: {}, close: {}, hover: { _ in }), nil, "\(to)/\(look)-card.png", light: l.light)
    let st = PillState()
    for (n, k, note, on) in [("alone", Shortcut(mods: [.command], side: .left), true, false), ("longest", Shortcut(mods: [.control, .option, .command], key: 49), false, false), ("choosing", .usual, false, true)] {
        let v = sampleStore(look)
        v.sampleKeys(k, note ? { if case .but(let w) = k.verdict(system: []) { return w }; return "" }() : "", on ? ["control", "option"] : nil)
        v.where_ = .settings
        png(Main(store: v), size, "\(to)/\(look)-keys-\(n).png", light: l.light)
        let p = PillState()
        p.words = "10 minutes is the most. Writing in 25"; p.tone = .live; p.keys = true
        png(PillView(s: p, store: v), nil, "\(to)/\(look)-pill-\(n).png")
    }
    st.words = "Listening"; st.tone = .live; st.keys = true; st.bars = [0.2, 0.5, 0.9, 0.6, 1, 0.4, 0.25]
    png(PillView(s: st, store: s), nil, "\(to)/\(look)-pill.png")
}

/// The app icon, drawn from the same colors.
func icon(_ to: String) {
    let l = Look.named("shorelight")
    let v = ZStack {
        RoundedRectangle(cornerRadius: 185, style: .continuous)
            .fill(LinearGradient(colors: [l.raised, l.ink], startPoint: .top, endPoint: .bottom))
            .overlay(RoundedRectangle(cornerRadius: 185, style: .continuous).strokeBorder(l.paper.opacity(0.16), lineWidth: 6))
        Mark(color: l.signal).frame(width: 470, height: 400)
    }
    .frame(width: 824, height: 824).padding(100)
    png(v, NSSize(width: 1024, height: 1024), to)
}

/// Runs what the buttons run, in a test home, and prints pass or fail.
func tryOut() {
    var bad = 0
    let offline = ProcessInfo.processInfo.environment["SAYIT_OFFLINE"] != nil  // on GitHub there is no Claude login
    func check(_ name: String, _ ok: Bool, _ more: String = "") { print("\(ok ? "ok  " : "FAIL") \(name) \(more)"); if !ok { bad += 1 } }
    board = NSPasteboard.withUniqueName()  // never their clipboard
    defer { board.releaseGlobally() }
    let s = Store.shared
    let listed = text("rules/words.txt").split(separator: "\n").filter { !$0.hasPrefix("#") }.count
    check("old words.txt moved over", listed > 5 && s.words.count == listed, "\(s.words.count) of \(listed)")
    check("history read", s.records.count == 2, "\(s.records.count)")

    let w = [Word(word: "BAUZ", heard: [.init(text: "boss", always: true), .init(text: "البوس", always: false)], note: "")]
    check("Always changes whole words only", Words.always("the Boss and bossy boss.", w) == "the BAUZ and bossy BAUZ.", Words.always("the Boss and bossy boss.", w))
    check("When it fits is left to the writer", Words.always("كلم البوس", w) == "كلم البوس")

    let list = [Word(word: "Clay", heard: [.init(text: "clear"), .init(text: "كلاي")], note: "a data tool")]
    let h = Words.hints("الـ table في clear مش clear، وكلاي بطيء", list)
    check("finds every place a word may hide", h.contains("place 1") && h.contains("place 2") && h.contains("[كلاي]"), "\n" + h)
    check("leaves other words alone", Words.hints("unclear clearly الكلايمر", list).isEmpty, Words.hints("unclear clearly الكلايمر", list))

    let p = "عايزين نعمل revert على الـ boss، عشان production".split(separator: " ").map(String.init)
    check("swap keeps the comma", FixBox.swap(p, [5], "BAUZ") == "عايزين نعمل revert على الـ BAUZ، عشان production", FixBox.swap(p, [5], "BAUZ"))
    check("swap a phrase", FixBox.swap(["a", "b", "c,", "d"], [1, 2], "X") == "a X, d")

    beforeChecks(check)
    keysChecks(check)
    firstRunChecks(check)
    check("a note to itself is not in the text", Writer.join(["يا سارة → \"Sara\", he writes to a friend.\n\nthe file is ready", "¶I'll send it tonight"]) == "the file is ready\n\nI'll send it tonight")
    check("a sentence with an Arabic word is never thrown away", Writer.join(["نبيل sent the file.\n\nIt is ready."]) == nil)

    s.save(Word(word: "BAUZ", heard: [.init(text: "boss")], note: "our repo"))
    s.save(Word(word: "bauz", heard: [.init(text: "paws")], note: ""))
    let b = Words.load().first { $0.word == "BAUZ" }
    check("a second mishearing joins the same word", b?.heard.map(\.text) == ["boss", "paws"] && b?.note == "our repo")
    check("the writer gets it", Words.forWriter().contains("BAUZ | boss, paws | our repo"))

    check("a browser site is remembered", s.records[1].reader?.kind == "chat" && s.records[1].reader?.name == "app.slack.com in Dia", "\(String(describing: s.records[1].reader?.name))")
    check("an old line without a site still reads", s.records[0].reader == nil)
    var over = false
    let r = s.records[0]
    let parts = r.nowSaid.split(separator: " ").map(String.init)
    s.teach(r, said: FixBox.swap(parts, [parts.firstIndex(of: "boss")!], "BAUZ"), english: offline ? "We need to revert the last PR on BAUZ." : r.nowEnglish, note: "") { ok, m in
        check("fix a word writes the sentence again", ok && s.records[0].nowEnglish.contains("BAUZ"), s.records[0].nowEnglish)
        over = true
    }
    while !over { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
    check("the correction is kept", lessons().contains("BAUZ"))
    s.forget(s.records[0])
    check("forget takes it back", !lessons().contains("BAUZ") && s.records[0].nowEnglish == r.wrote)
    let gone = s.records[1]
    s.delete(gone)
    check("delete removes one line only", rows("history.jsonl").count == 1 && s.records.count == 1)

    // Home's numbers
    let noon = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date())!
    func tally(_ back: Double, _ heard: String, _ words: Int, _ length: Double, _ app: String = "Slack") -> Tally {
        Tally(id: "\(back)", at: noon.addingTimeInterval(-back * 86400), app: app, heard: heard, wrote: Array(repeating: "w", count: words).joined(separator: " "), length: length, wait: 2)
    }
    let t1 = tally(0, "عايزين نعمل revert لآخر PR على الـ boss", 40, 10)
    check("Arabic and English words are told apart", t1.arabic == 4 && t1.english == 3, "\(t1.arabic) \(t1.english)")
    let tl = [t1, tally(1, "تمام", 20, 0), tally(2, "ماشي كده", 40, 10, "Dia"), tally(9, "ماشي", 400, 60)]
    let today = Numbers(tl, .today, typing: 40, now: noon), wk = Numbers(tl, .week, typing: 40, now: noon), ever = Numbers(tl, .all, typing: 40, now: noon)
    check("today counts today", today.words == 40 && today.talks == 1 && today.saved == 48 && today.speed == 42, "\(today.words) \(today.talks) \(today.saved) \(today.speed)")
    check("one without a length adds words but no time", wk.words == 100 && wk.saved == 96 && wk.top == "Slack", "\(wk.words) \(wk.saved) \(wk.top)")
    check("days in a row stop at a gap", wk.streak == 3 && ever.streak == 3)
    check("every word is in a bar", wk.bars.count == 7 && wk.bars.reduce(0) { $0 + $1.value } == 100 && ever.bars.reduce(0) { $0 + $1.value } == 500 && today.bars.reduce(0) { $0 + $1.value } == 40)
    check("no talks yet is not a crash", Numbers([], .today, typing: 40).words == 0 && Numbers([], .all, typing: 40).bars.count >= 6)

    // Hidden until they click one
    let vid = sampleStore("shorelight")
    check("everything is hidden at first, the newest too", vid.records.allSatisfy(vid.covers) && vid.records.count == 4)
    vid.show(vid.records[1])
    check("a click shows that one alone", !vid.covers(vid.records[1]) && vid.records.filter(vid.covers).count == 3)
    vid.show(vid.records[2])
    check("a click on another hides the first", !vid.covers(vid.records[2]) && vid.covers(vid.records[1]) && vid.records.filter(vid.covers).count == 3)
    vid.show(vid.records[2])
    check("a second click hides it", vid.records.allSatisfy(vid.covers))
    vid.show(vid.records[0])
    vid.go(.home)
    check("opening Home hides everything again", vid.records.allSatisfy(vid.covers))
    vid.go(.history, showing: vid.records[3].id)
    check("opened from Home, only that one shows in History", vid.picked == vid.records[3].id && !vid.covers(vid.records[3]) && vid.records.filter(vid.covers).count == 3)
    vid.add(Record(id: "n1", at: Date().addingTimeInterval(1), app: "Slack", mode: "english", heard: "a", wrote: "a"), pick: true)
    check("a new talk comes in hidden", vid.covers(vid.records[0]))
    vid.add(Record(id: "n2", at: Date().addingTimeInterval(2), app: "Slack", mode: "english", heard: "", wrote: ""), pick: true)
    check("one that could not be read is not hidden, there is nothing in it", !vid.covers(vid.records[0]))
    vid.hiding = false
    check("they can turn hiding off and on", !vid.records.contains(where: vid.covers))
    vid.hiding = true
    check("and on again hides all", vid.records.dropFirst().allSatisfy(vid.covers))
    UserDefaults.standard.removeObject(forKey: "showAll")

    // Who writes
    check("the model says whose program it is", Brain.of(model: Writer.sol) == .chatgpt && Brain.of(model: Writer.sonnet) == .claude && Brain.of(model: Writer.opus) == .claude)
    check("what a Claude Code around us left behind does not slip in, and its own folder leads the PATH", Brain.surroundings().keys.allSatisfy { k in !k.hasPrefix("CLAUDECODE") && k != "CLAUDE_CODE_ENTRYPOINT" && k != "CLAUDE_CODE_SESSION_ID" } && Brain.surroundings(for: "/a/b/claude")["PATH"]?.hasPrefix("/a/b:") == true)

    check("they are told why", Brain.chatgpt.sorry("ChatGPT: You've hit your usage limit") == "ChatGPT is at its limit for now. Your Arabic is copied" && Brain.claude.sorry("Please run /login") == "Claude is signed out. Your Arabic is copied"
        && Brain.chatgpt.sorry("ChatGPT did not answer").hasPrefix("ChatGPT did not answer.") && Brain.claude.sorry("odd").hasPrefix("No English this time."))

    // A song or a video while they talk. A pretend Mac: nothing real is paused.
    var tune: Hush.Now? = .init(playing: true, app: "music"), sent: [String] = []
    let hush = Hush(look: { tune }, send: { play in sent.append(play ? "play" : "pause"); tune = tune.map { .init(playing: play, app: $0.app) } }, step: 0.01)
    func talk(_ meanwhile: () -> Void = {}) -> [String] { sent = []; hush.begin(); hush.settle(); meanwhile(); hush.end(); hush.end(); hush.settle(); return sent }
    check("a song stops and goes on, once", talk() == ["pause", "play"] && tune?.playing == true)
    check("again right after", talk() == ["pause", "play"])
    tune = .init(playing: false, app: "music")
    check("what was not playing is never started", talk().isEmpty)
    tune = .init(playing: true, app: "music")
    check("they pressed play themself: nothing is sent", talk { tune = .init(playing: true, app: "music") } == ["pause"])
    tune = .init(playing: true, app: "music")
    check("another app took over: it is left alone", talk { tune = .init(playing: false, app: "browser") } == ["pause"])
    tune = nil
    check("macOS does not say: nothing is touched", talk().isEmpty)
    check("macOS's answer is read", Hush.read("yes com.spotify.client\n") == .init(playing: true, app: "com.spotify.client") && Hush.read("no x.y") == .init(playing: false, app: "x.y")
        && Hush.read("no undefined") == nil && Hush.read("") == nil && Hush.read("error 1 2") == nil)

    // Finding their pauses, in a place that is never quiet
    func pausesHeard(_ noise: Double, zeros: Int, chunk: Int, seconds: Int = 60) -> [Int] {
        var g = SystemRandomNumberGenerator(), ends: [Int] = []
        let l = Live(hear: { c, a, _, _ in ends.append(a + c.count); return Said(text: "x") })
        let pcm = (0..<seconds * 16000).map { i -> Int16 in
            if i < zeros { return 0 }
            let t = Double(i) / 16000, talking = t.truncatingRemainder(dividingBy: 5) < 4.3  // 0.7 s of thinking every 5 s
            return Int16((talking ? 2600 * sin(Double(i) * 0.21) * (0.6 + 0.4 * sin(t * 25)) : 0) + noise * Double.random(in: -1...1, using: &g))
        }
        for i in stride(from: 0, to: pcm.count, by: chunk) { l.feed(Array(pcm[i..<min(i + chunk, pcm.count)])); l.settle() }
        return ends
    }
    for (name, noise) in [("quiet", 6.0), ("a cafe", 500.0)] {
        for chunk in [683, 4800] {
            let e = pausesHeard(noise, zeros: 8000, chunk: chunk)
            check("\(name): every pause is found, \(chunk) samples at a time", e.count >= 10 && e.first ?? .max < 6 * 16000, "\(e.count) readings, first at \((e.first ?? 0) / 16000)s")
        }
    }
    check("so loud that no pause shows: it still does not wait for the end", pausesHeard(2600, zeros: 8000, chunk: 1600).count >= 3)

    // Loud places
    func room(_ noise: Double) -> [Int16] {
        var g = SystemRandomNumberGenerator()
        return (0..<160_000).map { i in
            let talk = (i / 8000) % 2 == 0 ? 3000 * sin(Double(i) * 0.2) : 0
            return Int16(talk + noise * Double.random(in: -1...1, using: &g))
        }
    }
    check("a quiet room is quiet, a cafe is loud", !loudRoom(room(8)) && loudRoom(room(1200)) && !loudRoom([]))
    let calm = room(8)
    var starts: [Int] = [], sizes: [Int] = []
    let lv = Live(hear: { c, a, _, _ in starts.append(a); sizes.append(c.count); return Said(text: "x") })
    for chunk in stride(from: 0, to: 160_000, by: 640) { lv.feed(Array(calm[chunk..<chunk + 640])) }
    let grown = (try? Data(contentsOf: lv.raw))?.count
    _ = try? lv.finish()
    check("the ear can follow the talk, and knows where each part starts", grown == 320_000 && starts.last! + sizes.last! <= 160_000 && starts.first == 0, "\(grown ?? 0) \(starts) \(sizes)")

    // A long talk in parts
    check("parts become one text", Writer.join(["One. Two.", "Three.", "¶ New topic.", "", "- a\n- b", "- c", "After the list."]) == "One. Two. Three.\n\nNew topic.\n\n- a\n- b\n- c\n\nAfter the list.",
          Writer.join(["One. Two.", "Three.", "¶ New topic.", "", "- a\n- b", "- c", "After the list."]) ?? "nil")
    check("a missing full stop is put back in the middle", Writer.join(["had to travel for 2 days", "when i got back it piled up", "and i'm late"]) == "had to travel for 2 days. when i got back it piled up, and i'm late",
          Writer.join(["had to travel for 2 days", "when i got back it piled up", "and i'm late"]) ?? "nil")
    check("a part may begin with the end of the last sentence", Writer.join(["i read it", ". it's nice", ", so let's wait", "."]) == "i read it. it's nice, so let's wait.", Writer.join(["i read it", ". it's nice", ", so let's wait", "."]) ?? "nil")
    check("a repeated Arabic line is left out, an Arabic word is not hidden", Writer.join(["عايزك تعمل كده\n\ndo this"]) == "do this" && Writer.join(["call احمد now"]) == nil)
    check("a list has no gaps", Writer.join(["- a", "¶ - b\n\n- c", "¶ End."]) == "- a\n- b\n- c\n\nEnd.", Writer.join(["- a", "¶ - b\n\n- c", "¶ End."]) ?? "nil")
    check("an odd part means: write it in one go", Writer.join(["One.", "[redo] x"]) == nil && Writer.join(["اهلا"]) == nil && Writer.join(["", ""]) == nil)
    check("a few words are not enough to start early", Ahead.count(["a b c", "d"]) == 4 && Ahead.enough >= 25)

    // Too loud for words: never thrown away
    let noWords = Live(hear: { _, _, _, _ in throw NoWords() })
    noWords.feed(Array(calm[0..<64_000]))
    var kept = false
    do { _ = try noWords.finish() } catch { kept = error is NoWords }
    check("a talk with no words in it is kept, not called silence", kept)
    // A pretend ear: a word every half second with its time, and like the real one it makes up an ending when the sound stops early.
    let talk: [Int16] = (0..<45 * 16000).map { i in
        let t = Double(i) / 16000, thinking = [9.0, 17.5, 26.0, 38.0].contains { t >= $0 && t < $0 + 0.5 }
        return Int16((thinking ? 0 : 2600 * sin(Double(i) * 0.21) * (0.6 + 0.4 * sin(t * 25))) + Double.random(in: -8...8))
    }
    func pretend(_ c: [Int16], _ a: Int, times: Bool = true) -> Said {
        let s = Double(a) / 16000, e = Double(a + c.count) / 16000
        var w = (0..<90).map { Said.Word(text: "w\($0)", from: Double($0) * 0.5 + 0.05, to: Double($0) * 0.5 + 0.45) }.filter { $0.from >= s - 0.06 && $0.to <= e }
        if e < 44.9 { w.append(Said.Word(text: "MADE-UP", from: e - 0.2, to: e)) }
        return Said(text: w.map(\.text).joined(separator: " "), words: times ? w.map { Said.Word(text: $0.text, from: $0.from - s, to: $0.to - s) } : nil)
    }
    let right = (0..<90).map { "w\($0)" }.joined(separator: " ")
    for chunk in [683, 4800] {
        var early: [String] = []
        let lw = Live(hear: { c, a, _, _ in pretend(c, a) })
        lw.settled = { early.append($0) }
        for i in stride(from: 0, to: talk.count, by: chunk) { lw.feed(Array(talk[i..<min(i + chunk, talk.count)])); lw.settle() }
        let text = (try? lw.finish()) ?? ""
        check("a long talk: no word lost, doubled or made up, \(chunk) at a time", text == right && early.count >= 3, "\(early.count) parts ready early \(text == right ? "" : text)")
    }
    let half = Live(hear: { c, a, _, last in if last { throw NoWords() }; return pretend(c, a) })
    for i in stride(from: 0, to: 20 * 16000, by: 1600) { half.feed(Array(talk[i..<i + 1600])); half.settle() }
    let kept20 = (try? half.finish()) ?? ""
    check("a lost end does not lose the beginning", kept20.hasPrefix("w0 w1 w2") && !kept20.contains("MADE-UP"), kept20)
    let word = { (t: String, a: Double, b: Double) in Said.Word(text: t, from: a, to: b) }
    check("no cut in the last 3 seconds", Said.safe([word("a", 0, 1), word("b", 1.1, 3.2), word("c", 9.9, 10.2), word("d", 10.6, 11)], length: 12) == nil)
    check("it cuts at the pause, after the sentence", Said.safe([word("a", 0, 3), word("b.", 3.2, 4), word("c", 4.5, 5), word("d", 5.2, 6), word("e", 11, 12)], length: 12) == 2)

    // The sound of thinking
    for (x, y) in [("اه أنا خلصت الجزء بتاعي", "أنا خلصت الجزء بتاعي"), ("الفايل ده أو أي واحد تاني، اه ممكن نرفعه على الـ drive اه قبل بكرة", "الفايل ده أو أي واحد تاني، ممكن نرفعه على الـ drive قبل بكرة"),
                   ("خلصت الشغل اه. اه وبعدين", "خلصت الشغل. وبعدين"), ("اه موافق نبدأ يوم الحد", "اه موافق نبدأ يوم الحد"), ("سألته قالي اه جاي", "سألته قالي اه جاي"),
                   ("امم مش عارف", "مش عارف"), ("ايه الاخبار", "ايه الاخبار"), ("إيه ده", "إيه ده"), ("اه", "اه"), ("ابعتها uh بكرة", "ابعتها بكرة"), ("اهم حاجة امه وماما", "اهم حاجة امه وماما")] {
        check("thinking: \(x)", Words.still(x) == y, Words.still(x) == y ? "" : Words.still(x))
    }
    check("later in a talk it is never yes", Words.still("اه تمام كده", first: false) == "تمام كده")

    // Did it land?
    let a = Box(length: 10, cursor: 10, print: 1)
    check("a box that changed", Box.changed(a, Box(length: 14, cursor: 14, print: 2)) == true)
    check("a box that did not change", Box.changed(a, a) == false)
    check("only the cursor can be read", Box.changed(Box(cursor: 3), Box(cursor: 9)) == true)
    check("nothing to compare is not a no", Box.changed(Box(length: 3), Box(cursor: 9)) == nil && Box.changed(nil, a) == nil)
    check("a button is not a text box, a text area is", Box.isControl("AXButton") && !Box.isControl("AXTextArea") && !Box.isControl(nil) && !Box.isControl("AXGroup"))

    // Where can they write?
    check("Finder takes no text, unless they are changing a name", Spot.takes("com.apple.finder", "AXList") == .no && Spot.takes("com.apple.finder", nil) == .no && Spot.takes("com.apple.finder", "AXTextField") == .yes)
    check("a button is no, a text area is yes, an app that says nothing is maybe", Spot.takes("dev.warp.Warp", "AXButton") == .no && Spot.takes("dev.warp.Warp", "AXTextArea") == .yes && Spot.takes("com.tinyspeck.slackmacgap", nil) == .maybe)
    check("Sayit's own window counts only when they are in a box", Spot.takes("com.aboessa.sayit", "AXGroup") == .no && Spot.takes("com.aboessa.sayit", "AXTextArea") == .yes && Spot.takes(nil, nil) == .no)
    // Changing a selected text.
    check("a selected text in a text box counts", Picked.of(role: "AXTextArea", subrole: nil, text: "hello")?.text == "hello")
    check("an empty selection, a page, a password: no", Picked.of(role: "AXTextArea", subrole: nil, text: " \n") == nil && Picked.of(role: "AXWebArea", subrole: nil, text: "hello") == nil
        && Picked.of(role: "AXTextField", subrole: "AXSecureTextField", text: "hello") == nil)
    check("too long is noticed", Picked(text: String(repeating: "a", count: 6001)).tooLong && !Picked(text: "a").tooLong)
    check("the line end stays", Picked(text: "one\n\n").fit("two\n") == "two\n\n" && Picked(text: "one").fit("two\n") == "two")

    // The microphone.
    let now = Date()
    check("mic: opening slowly is fine", MicHealth.of(opened: now.addingTimeInterval(-4), last: nil, now: now) == .fine)
    check("mic: no sound at all", MicHealth.of(opened: now.addingTimeInterval(-9), last: nil, now: now) == .silent)
    check("mic: sound stopped", MicHealth.of(opened: now.addingTimeInterval(-30), last: now.addingTimeInterval(-3), now: now) == .stopped)
    check("mic: they are only quiet", MicHealth.of(opened: now.addingTimeInterval(-30), last: now.addingTimeInterval(-0.2), now: now) == .fine)

    // Two talks close together give back what they had copied, not our first text.
    board.clearContents()
    board.setString("their own copy", forType: .string)
    let l = Lander()
    l.lend("first text")
    let one = board.changeCount
    l.lend("second text")
    let two = board.changeCount
    l.giveBack(one)
    check("an old paste does not touch the clipboard", board.string(forType: .string) == "second text")
    l.giveBack(two)
    check("their own copy comes back", board.string(forType: .string) == "their own copy", board.string(forType: .string) ?? "nothing")

    // 29 Dec: a slow app read the clipboard late and pasted their old copy. It must always find the new text.
    let late = l.lend("the english"), count = board.changeCount
    var got: String?, how: Landing?
    DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { got = board.string(forType: .string) }  // the slow app
    DispatchQueue.global().async {
        let h = Lander.watch(late, before: nil, now: { nil })
        DispatchQueue.main.async { l.giveBack(count); how = h }
    }
    while how == nil { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
    check("a slow app still gets the new text", got == "the english" && how == .unchecked, "\(got ?? "nothing") \(how!)")
    check("and then their copy is back", board.string(forType: .string) == "their own copy")
    check("an app that never takes it is noticed", Lander.watch(Loan("x"), before: nil, now: { nil }, most: 0.4) == .notTaken)
    let t9 = Date()
    check("an app that answers but takes nothing does not cost 8 seconds", Lander.watch(Loan("x"), before: nil, now: { nil }, answers: { true }, most: 2) == .notTaken && Date().timeIntervalSince(t9) < 1.2)
    let hand = Hand(l)
    var ended: (Bool, String?)?
    board.clearContents(); board.setString("their copy", forType: .string)
    hand.hold("wait for me", for: 0.7) { ended = ($0, $1) }
    RunLoop.main.run(until: Date().addingTimeInterval(1.5))
    check("nobody clicks: it says so and stops", ended?.0 == false && !hand.busy)
    ended = nil
    hand.hold("wait for me", for: 5) { ended = ($0, $1) }
    let pasted = board.string(forType: .string)
    RunLoop.main.run(until: Date().addingTimeInterval(0.8))
    check("they paste it themself: done, and not a second time", pasted == "wait for me" && ended?.0 == true && !hand.busy)
    hand.hold("a", for: 5) { ended = ($0, $1) }
    hand.drop()
    check("a new talk ends the waiting", !hand.busy)
    var looks = 0
    let quick = Loan("y"), item = NSPasteboardItem()
    quick.pasteboard(nil, item: item, provideDataForType: .string)
    check("a box that fills is landed", Lander.watch(quick, before: Box(length: 1), now: { looks += 1; return Box(length: looks > 2 ? 9 : 1) }) == .landed)
    check("taken but the box stayed the same", Lander.watch(quick, before: Box(length: 1), now: { Box(length: 1) }) == .notSure)

    // An ear that dies once, then works. ear/bin/python in the test home is a small script.
    if FileManager.default.fileExists(atPath: place("dies-once").path) {
        let ear = Ear()
        check("the ear dies once and the words still come", (try? ear.hear(place("x.wav"), length: 1)) == "رجعت", "\((try? ear.hear(place("x.wav"), length: 1)) ?? "nothing")")
        ear.stop()
        try? Data().write(to: place("dies-always"))
        let ear2 = Ear()
        check("an ear that stays dead says so", (try? ear2.hear(place("x.wav"), length: 1)) == nil)
        try? FileManager.default.removeItem(at: place("dies-always"))
        let bad = Record(id: "bad.wav", at: Date(), app: "Slack", mode: "english", heard: "", wrote: "", length: 1)
        check("a failed one is kept as failed", bad.failed && !r.failed)
        s.add(bad, pick: true)
        s.hear = { try ear.hear($0, length: $1) }
        var again = offline
        if !offline { s.readAgain(bad) { ok, m in
            check("try again reads it and writes it", ok && s.record("bad.wav")?.heard == "رجعت" && s.record("bad.wav")?.failed == false, s.record("bad.wav")?.wrote ?? "")
            again = true
        } }
        while !again { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
        ear.stop()
    }

    // A real click on the card's first button.
    var pressed = false
    let v = ClickThrough(rootView: CardView(r: r, look: Look.all[0], fix: { pressed = true }, edit: {}, copy: {}, close: {}, hover: { _ in }))
    let panel = floating(v, v.fittingSize, clicks: true)
    panel.setFrameOrigin(NSPoint(x: -9000, y: -9000))
    panel.orderFrontRegardless()
    RunLoop.main.run(until: Date().addingTimeInterval(0.4))
    for t in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        if let e = NSEvent.mouseEvent(with: t, location: NSPoint(x: 24 + 16 + 40, y: 24 + 16 + 14), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                      windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { panel.sendEvent(e) }
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
    }
    check("the card's Fix a word button takes a click", pressed)
    check("an empty note, or the line that asks for one, tells the writer nothing", Know.blank("") && Know.blank("  \n") && Know.blank("Write here who you are, in one or two lines: your name") && !Know.blank("Sara runs a design studio."))

    // The part that hears, while it comes
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    check("how long it still takes is told from how fast it came", EarFetch.left([(t0, 0.12), (t0.addingTimeInterval(60), 0.42)], now: t0.addingTimeInterval(60)).map { abs($0 - 116) < 1 } == true
          && EarFetch.left([(t0, 0.01), (t0.addingTimeInterval(5), 0.08)], now: t0.addingTimeInterval(5)) == nil && EarFetch.left([(t0, 0.12), (t0.addingTimeInterval(9), 0.13)], now: t0.addingTimeInterval(9)) == nil, "")
    check("said in words a person can plan with", EarFetch.words(20) == "less than a minute left" && EarFetch.words(70) == "about a minute left" && EarFetch.words(400) == "about 7 minutes left" && EarFetch.words(nil) == "")

    // New versions
    check("a newer version is a newer number", Version.newer("4.10", than: "4.9") && Version.newer("5.0", than: "4.10.2") && !Version.newer("4.1", than: "4.1") && !Version.newer("4.0.9", than: "4.1"))
    check("GitHub's address holds the version", Version.inside(URL(string: "https://github.com/a/b/releases/tag/v4.2")) == "4.2" && Version.inside(URL(string: "https://github.com/a/b/releases/tag/4.2.1")) == "4.2.1")
    check("anything else is no version", ["https://github.com/a/b/releases", "https://github.com/a/b/releases/latest", "https://github.com/a/b/releases/tag/v4.2;rm", "https://github.com/a/b/releases/tag/beta", "https://github.com/login"].allSatisfy { Version.inside(URL(string: $0)) == nil } && Version.inside(nil) == nil)
    check("it looks once a day, also after the clock was wrong", Fresh.due(nil) && !Fresh.due(Date().addingTimeInterval(-3600)) && Fresh.due(Date().addingTimeInterval(-90000)) && Fresh.due(Date().addingTimeInterval(9000)))
    let ran = UserDefaults(suiteName: "sayit.check.\(getpid())")!
    check("it says once that it is newer", Fresh.cameFrom(ran, now: "4.1") == nil && Fresh.cameFrom(ran, now: "4.1") == nil && Fresh.cameFrom(ran, now: "4.2") == "4.1" && Fresh.cameFrom(ran, now: "4.2") == nil)
    ran.removePersistentDomain(forName: "sayit.check.\(getpid())")
    check("a copy that is not from the releases page never asks", Fresh.page == nil)

    print(bad == 0 ? "ALL PASS" : "\(bad) FAILED")
}

/// Plays a sound file into Sayit at normal speed, as if they were talking, and times the wait after the click.
func liveTest(_ path: String, _ ear: Ear) {
    guard let d = try? Data(contentsOf: URL(fileURLWithPath: path)) else { return print("no file") }
    let pcm = d.dropFirst(44).withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) }
    let live = Live(hear: { try ear.hear($0, from: $1, of: $2, last: $3) })
    ear.warm(args.contains("--everyone") ? nil : live.raw)
    guard let w = try? Writer(.english) else { return }
    defer { w.stop(); ear.stop() }
    let av = CommandLine.arguments
    let to = Reader.of(app: av.firstIndex(of: "--app").map { av[$0 + 1] } ?? "Claude")
    let early = av.contains("--in-one-go") ? nil : Ahead(writer: { w }, reader: { to }, before: { _ in "" })
    live.settled = { early?.add($0) }
    let t0 = Date()
    var i = 0
    while i < pcm.count {
        let j = min(i + 683, pcm.count)
        live.feed(Array(pcm[i..<j]))
        i = j
        let due = t0.addingTimeInterval(Double(i) / 16000).timeIntervalSinceNow
        if due > 0 { Thread.sleep(forTimeInterval: due) }
    }
    let click = Date()
    guard let r = try? turn({ try live.finish() }, writer: { early?.used == true ? try Writer(.english) : w }, to: to, before: "", ahead: early, parts: { live.all }) else { return print("failed") }
    let all = seconds(since: click)
    let whole = (try? ear.hear(pcm))?.text ?? ""
    print(json(["file": URL(fileURLWithPath: path).lastPathComponent, "talk": (Double(pcm.count) / 1600).rounded() / 10, "ahead": live.ahead, "written ahead": r.wasAhead,
                "ear": r.earTook, "writer": r.writerTook, "wait": all, "heard": r.heard, "whole": whole, "wrote": r.wrote]))
}

/// Lands two texts in a test window: once while it is in front, once after another app came forward.
/// Run through `open -n Sayit.app --args --land <pid>` so it has Sayit's own permission. Results go to the log.
final class LandTest: NSObject, NSApplicationDelegate {
    let pid: pid_t
    init(_ pid: pid_t) { self.pid = pid }
    /// One text into a slow app.
    func once() {
        guard AXIsProcessTrusted(), let target = NSRunningApplication(processIdentifier: pid) else { log("slow test: not allowed"); exit(1) }
        let app = App(), spot = Spot(app: target, box: Spot.focused(pid))
        let was = NSWorkspace.shared.runningApplications.first { $0.localizedName == "Warp" }
        spot.bringBack()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            app.lander.land("THE NEW TEXT", spot, sent: {}, done: { how in
                log("slow test: \(how)")
                if let was { Spot(app: was, box: nil).bringBack() }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { exit(0) }
            })
        }
    }

    /// Replaces a selected text for real, then refuses when something else is selected.
    func change() {
        guard AXIsProcessTrusted(), let target = NSRunningApplication(processIdentifier: pid), let box = Spot.focused(pid) else { log("edit test: not allowed"); exit(1) }
        let app = App(), spot = Spot(app: target, box: box)
        let was = NSWorkspace.shared.runningApplications.first { $0.localizedName == "Warp" }
        func select(_ from: Int, _ n: Int) {
            var r = CFRange(location: from, length: n)
            if let v = AXValueCreate(.cfRange, &r) { AXUIElementSetAttributeValue(box, kAXSelectedTextRangeAttribute as CFString, v) }
        }
        AXUIElementSetAttributeValue(box, kAXValueAttribute as CFString, "Keep this. Change me please. Keep that." as CFString)
        select(11, 17)
        spot.bringBack()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            let p = Picked.now(target)
            log("edit test: sees the selection \(p?.text == "Change me please.")")
            app.lander.land(p?.fit("Changed.") ?? "", spot, over: p?.text, sent: {}, done: { how in
                log("edit test: \(how)")
                select(0, 4)
                app.lander.land("WRONG", spot, over: "Change me please.", sent: {}, done: { how in
                    log("edit test: with another selection: \(how)")
                    if let was { Spot(app: was, box: nil).bringBack() }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { exit(0) }
                })
            })
        }
    }

    /// Finder is in front, a window with a text box is behind it. Then nothing can be written anywhere until they click.
    private var keep: App?
    func behind() {
        guard AXIsProcessTrusted(), let target = NSRunningApplication(processIdentifier: pid), let box = Spot.focused(pid),
            let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first else { log("behind test: not allowed"); exit(1) }
        let app = App(), was = NSWorkspace.shared.frontmostApplication
        keep = app
        func text() -> String { Box.get(box, kAXValueAttribute) as? String ?? "" }
        Spot(app: target, box: box).bringBack()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            Spot(app: finder, box: nil).bringBack()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                let front = NSWorkspace.shared.frontmostApplication?.localizedName ?? "?", t = Spot.target()
                log("behind test: \(front) in front, goes to the test window \(t.spot.app?.processIdentifier == self.pid), elsewhere \(t.elsewhere)")
                guard t.spot.app?.processIdentifier == self.pid else { exit(1) }
                app.lander.land("BEHIND ", t.spot, stay: true, sent: {}, done: { how in
                    log("behind test: \(how), text is there \(text().contains("BEHIND")), window stays in front \(t.spot.isFront)")
                    if let w = Box.get(box, kAXWindowAttribute) {
                        var c = CGPoint(x: 40, y: 60)
                        if let v = AXValueCreate(.cgPoint, &c) { AXUIElementSetAttributeValue(w as! AXUIElement, kAXPositionAttribute as CFString, v) }
                    }
                    finder.hide()
                    Spot(app: was, box: nil).bringBack()
                    app.holder.hold("CLICKED ", for: 6) { ok, name in
                        log("click test: landed \(ok), text is there \(text().contains("CLICKED"))")
                        if let was { Spot(app: was, box: nil).bringBack() }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { exit(0) }
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                        var p = CGPoint(), z = CGSize()
                        if let v = Box.get(box, kAXPositionAttribute) { AXValueGetValue(v as! AXValue, .cgPoint, &p) }
                        if let v = Box.get(box, kAXSizeAttribute) { AXValueGetValue(v as! AXValue, .cgSize, &z) }
                        let old = CGEvent(source: nil)?.location ?? .zero, at = CGPoint(x: p.x + min(z.width, 200) / 2, y: p.y + min(z.height, 60) / 2)
                        for k in [CGEventType.leftMouseDown, .leftMouseUp] { CGEvent(mouseEventSource: nil, mouseType: k, mouseCursorPosition: at, mouseButton: .left)?.post(tap: .cghidEventTap); usleep(40000) }
                        CGWarpMouseCursorPosition(old)
                        let top = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []).first { w in
                            guard w[kCGWindowLayer as String] as? Int == 0, let b = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: b) else { return false }
                            return r.contains(at)
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                            let n = Spot.now()
                            log("click test: clicked at \(Int(at.x)),\(Int(at.y)), window there is ours \(top?[kCGWindowOwnerPID as String] as? pid_t == self.pid), now in front \(n.app?.localizedName ?? "?"), can write \(n.takes)")
                        }
                    }
                })
            }
        }
    }

    /// Esc while recording must reach Sayit and not the app in front. After that it must be free again.
    func escape(_ spot: Spot, _ was: NSRunningApplication?) {
        func press() {
            guard spot.isFront else { return log("land test: skipped esc, the test window is not in front") }
            let src = CGEventSource(stateID: .hidSystemState)
            for d in [true, false] {
                CGEvent(keyboardEventSource: src, virtualKey: 53, keyDown: d)?.post(tap: .cghidEventTap)
                usleep(20000)
            }
        }
        var hit = 0
        let esc = EscKey { hit += 1 }
        spot.bringBack()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            esc.on()
            press()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                log("land test: esc reached Sayit \(hit) time")
                esc.off()
                press()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    log("land test: after letting go, esc reached Sayit \(hit - 1) more")
                    if let was { Spot(app: was, box: nil).bringBack() }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { exit(0) }
                }
            }
        }
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        if CommandLine.arguments.contains("change") { return change() }
        if CommandLine.arguments.contains("once") { return once() }
        if CommandLine.arguments.contains("behind") { return behind() }
        if CommandLine.arguments.contains("esc"), let target = NSRunningApplication(processIdentifier: pid) {
            return escape(Spot(app: target, box: Spot.focused(pid)), NSWorkspace.shared.runningApplications.first { $0.localizedName == "Warp" })
        }
        let app = App()
        guard AXIsProcessTrusted(), let target = NSRunningApplication(processIdentifier: pid) else { log("land test: not allowed"); exit(1) }
        let was = NSWorkspace.shared.runningApplications.first { $0.localizedName == "Warp" } ?? NSWorkspace.shared.frontmostApplication
        let spot = Spot(app: target, box: Spot.focused(pid))
        spot.bringBack()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            log("land test: box found \(spot.box != nil), in front \(spot.isFront)")
            app.lander.land("first one. ", spot, sent: {}) { how in
                log("land test: first \(how)")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                    if let was { Spot(app: was, box: nil).bringBack() }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        log("land test: moved away \(!spot.isFront)")
                        app.lander.land("second one. ", spot, sent: {}) { ok in
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                                log("land test: second \(ok), back in \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "?")")
                                self.escape(spot, was)
                            }
                        }
                    }
                }
            }
        }
    }
}

/// Real presses of keys nobody uses, to see what the Mac does with them. Only when Sayit is closed: while they hold their keys and talk
/// they look like they are away, and a pressed key would end their talk.
func pressTest() {
    let away = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    guard away > 60 else { return print("somebody is here (\(Int(away))s), not now") }
    guard NSRunningApplication.runningApplications(withBundleIdentifier: "com.aboessa.sayit").isEmpty else { return print("Sayit is open, close it first") }
    guard AXIsProcessTrusted() else { return print("not allowed to press keys") }
    var out: [String] = [], g = Grip(Shortcut(mods: [.command], side: .right)), seen = 0
    let src = CGEventSource(stateID: .hidSystemState)
    func post(_ k: CGKeyCode, _ down: Bool, _ flags: UInt64) {
        let e = CGEvent(keyboardEventSource: src, virtualKey: k, keyDown: down)
        e?.flags = CGEventFlags(rawValue: flags)
        e?.post(tap: .cghidEventTap)
        let until = Date().addingTimeInterval(0.12)
        while let e = NSApp.nextEvent(matching: .any, until: until, inMode: .default, dequeue: true) { NSApp.sendEvent(e) }
    }
    let m = NSEvent.addGlobalMonitorForEvents(matching: [.flagsChanged, .keyDown]) { e in
        if e.type == .keyDown { seen += 1; g.other(); return }
        for s in g.change(Down(e.modifierFlags), at: e.timestamp, free: false, touched: { touchedKeys(since: $0, mouse: true) }) { out.append("\(s)") }
    }
    let ok = HotKeys.shared.on(91, 90, UInt32(cmdKey), alone: true) { out.append($0 ? "HOT" : "hot up") }
    let right: UInt64 = 0x10_0110
    post(54, true, right); post(54, false, 0x100)
    print("right Command on its own:", out.joined(separator: ", ")); out = []
    post(54, true, right); post(90, true, right); post(90, false, right); post(54, false, 0x100)
    print("right Command + F20, kept by a hot key (\(ok)):", out.joined(separator: ", "), "| other apps saw \(seen) keys")
    HotKeys.shared.off(91)
    if let m { NSEvent.removeMonitor(m) }
}

/// Their keys, without touching a keyboard.
private func keysChecks(_ check: (String, Bool, String) -> Void) {
    typealias Mods = Set<Shortcut.Mod>
    /// Plays steps: which keys are down, at which second. Answers what the app is told.
    func play(_ s: Shortcut, _ steps: [(Down, Double)], free: Bool = false, touched: Bool = false) -> [Grip.Say] {
        var g = Grip(s)
        return steps.flatMap { g.change($0.0, at: $0.1, free: free, touched: { _ in touched }) }
    }
    let none = Down(), cf = Down([.control, .fn])
    let usual = Shortcut.usual, rcmd = Shortcut(mods: [.command], side: .right), lcmd = Shortcut(mods: [.command], side: .left), pair = Shortcut(mods: [.control, .option])
    let R = Down([.command], right: [.command]), L = Down([.command])

    // Control + Fn, the way it always was.
    check("Control + Fn: down and up", play(usual, [(Down([.control]), 0), (cf, 0.1), (Down([.control]), 2), (none, 2.1)]) == [.down(shift: false), .up], "")
    check("Fn first is fine too", play(usual, [(Down([.fn]), 0), (cf, 0.1), (none, 0.2)]) == [.down(shift: false), .up], "")
    check("Shift before, or a moment later", play(usual, [(Down([.shift]), 0), (Down([.shift, .control]), 0), (Down([.shift, .control, .fn]), 0.1), (none, 1)]) == [.down(shift: true), .up]
        && play(usual, [(cf, 0), (Down([.control, .fn, .shift]), 0.1), (cf, 0.3), (none, 1)]) == [.down(shift: false), .shift, .up], "")
    check("a finger on Option does no harm", play(usual, [(Down([.control, .fn, .option]), 0), (none, 0.2)], touched: true) == [.down(shift: false), .up], "")
    check("the same while it runs: down ends it", play(usual, [(cf, 0), (none, 0.1)], free: true) == [.down(shift: false), .up], "")

    // One key alone.
    check("right Command starts at once", play(rcmd, [(R, 0), (none, 3)]) == [.down(shift: false), .up], "")
    check("the left one is another key", play(rcmd, [(L, 0), (none, 1)]).isEmpty && play(lcmd, [(R, 0), (none, 1)]).isEmpty, "")
    check("right Command + Tab is not a talk", play(rcmd, [(R, 0), (none, 0.3)], touched: true) == [.down(shift: false), .broken], "")
    check("a long talk is not lost because of a click", play(rcmd, [(R, 0), (none, 9)], touched: true) == [.down(shift: false), .up], "")
    check("left Command waits, a clean press starts", play(lcmd, [(L, 0), (none, 0.2)]) == [.wait, .down(shift: false), .up], "")
    check("left Command + C does nothing", play(lcmd, [(L, 0), (none, 0.2)], touched: true) == [.wait], "")
    check("Command + Option does nothing, in any order", play(lcmd, [(L, 0), (Down([.command, .option]), 0.1), (L, 0.2), (none, 0.3)]) == [.wait], "")
    var g = Grip(lcmd)
    _ = g.change(L, at: 0, free: false)
    check("held on its own for a moment it starts", g.waiting == 0 && g.still(false) == [.down(shift: false)] && g.change(none, at: 4, free: false) == [.up], "")
    g = Grip(lcmd)
    _ = g.change(L, at: 0, free: false)
    g.other()
    check("a letter stops the waiting", g.still(false).isEmpty && g.change(none, at: 1, free: false).isEmpty, "")
    check("while a talk runs, only a clean press ends it", play(rcmd, [(R, 0), (none, 0.1)], free: true) == [.down(shift: false), .up]
        && play(rcmd, [(R, 0), (none, 0.1)], free: true, touched: true).isEmpty, "")

    // A few together.
    check("Control + Option", play(pair, [(Down([.control]), 0), (Down([.control, .option]), 0.1), (Down([.option]), 1), (none, 1.1)]) == [.down(shift: false), .up], "")
    check("part of Control + Option + Command: no", play(pair, [(Down([.command]), 0), (Down([.command, .control]), 0), (Down([.command, .control, .option]), 0.1), (Down([.control, .option]), 0.2), (none, 0.3)]).isEmpty, "")
    check("part of Control + Option + arrow: no", play(pair, [(Down([.control, .option]), 0), (none, 0.2)], touched: true) == [.down(shift: false), .broken], "")

    // Choosing.
    func choose(_ steps: [(Down, UInt16, Bool)]) -> [Catch.Say] { var c = Catch(); return steps.map { $0.2 ? c.press($0.1, $0.0) : c.change($0.0, key: $0.1) } }
    check("choose right Command", choose([(R, 54, false), (none, 54, false)]) == [.showing(["right command"]), .picked(rcmd)], "")
    check("choose Control + Option, letting go one by one", choose([(Down([.control]), 59, false), (Down([.control, .option]), 58, false), (Down([.option]), 59, false), (none, 58, false)])
        == [.showing(["left control"]), .showing(["control", "option"]), .picked(pair), .nothing], "")
    let cod = Shortcut(mods: [.control, .option], key: 2), f13 = Shortcut(mods: [], key: 105)
    check("choose Control + Option + D", choose([(Down([.control, .option]), 58, false), (Down([.control, .option]), 2, true), (Down([.option]), 59, false), (none, 58, false)])
        == [.showing(["control", "option"]), .picked(cod), .nothing, .nothing], "")
    check("F13 and an arrow carry no Fn", choose([(Down([.fn]), 105, true)]) == [.picked(f13)] && choose([(Down([.fn, .option, .control]), 123, true)]) == [.picked(Shortcut(mods: [.option, .control], key: 123))], "")
    check("Esc keeps the old ones, Caps Lock says why", choose([(none, 53, true)]) == [.stop] && { if case .no = choose([(none, 57, false)])[0] { return true }; return false }(), "")

    func no(_ s: Shortcut, _ sys: [Shortcut] = []) -> Bool { if case .no = s.verdict(system: sys) { return true }; return false }
    func but(_ s: Shortcut) -> Bool { if case .but = s.verdict(system: []) { return true }; return false }
    check("what cannot work is refused", no(Shortcut(mods: [.shift])) && no(Shortcut(mods: [], key: 2)) && no(Shortcut(mods: [.shift], key: 2)) && no(Shortcut(mods: [.command], key: 8))
        && no(Shortcut(mods: [.control], key: 8)) && no(Shortcut(mods: [.fn], key: 2)) && no(Shortcut(mods: [.control, .option], key: 53)) && no(Shortcut(mods: [.option], key: 49), [Shortcut(mods: [.option], key: 49)]), "")
    check("what works is taken, with a word about a catch", [usual, rcmd, pair, cod, f13].allSatisfy { $0.verdict(system: []) == .yes } && but(lcmd) && but(Shortcut(mods: [.fn])) && Shortcut(mods: [.fn]).verdict(system: [], fnFree: true) == .yes, "")
    check("macOS's own list is read", Shortcut.system().count > 5, "\(Shortcut.system().count)")
    check("kept and read again", [usual, rcmd, lcmd, pair, cod, f13, Shortcut(mods: [.fn])].allSatisfy { Shortcut(saved: $0.saved) == $0 }, cod.saved)
    check("nonsense in the settings means the usual keys", Shortcut(saved: "") == nil && Shortcut(saved: "shift") == nil && Shortcut(saved: "hello 999999") == nil, "")
    check("names", usual.name == "Control + Fn" && rcmd.name == "Right Command" && cod.name == "Control + Option + D" && f13.name == "F13" && cod.short == ["⌃", "⌥", "D"] && usual.short == ["control", "fn"], cod.name)

    // What the Mac tells us about a shortcut with a normal key in it. No key is pressed for this.
    var told: [String] = []
    let taken = HotKeys.shared.on(91, 90, cod.carbon) { told.append($0 ? "down" : "up") } && HotKeys.shared.on(92, 80, cod.carbon) { _ in told.append("other") }
    func tell(_ id: UInt32, _ kind: Int) {
        var e: EventRef?, h = EventHotKeyID(signature: 0x5341_5949, id: id)
        CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kind), 0, 0, &e)
        SetEventParameter(e, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), MemoryLayout<EventHotKeyID>.size, &h)
        SendEventToEventTarget(e, GetApplicationEventTarget())
    }
    tell(91, kEventHotKeyPressed); tell(91, kEventHotKeyReleased); tell(92, kEventHotKeyPressed)
    HotKeys.shared.off(91); HotKeys.shared.off(92)
    tell(91, kEventHotKeyPressed)
    check("a hot key says down and up, each to its own", taken && told == ["down", "up", "other"], told.joined(separator: " "))

    // The settings, with an app that has the keys already.
    let s = sampleStore("shorelight"), kept = UserDefaults.standard.string(forKey: "keys")
    s.use(pair)
    let saved = UserDefaults.standard.string(forKey: "keys")
    s.onKeys = { s.keys != cod }
    s.use(cod)
    check("keys another app has are not taken over", s.keys == pair && saved == "control option" && UserDefaults.standard.string(forKey: "keys") == saved && s.keysNote.contains("still works"), s.keysNote)
    s.use(Shortcut(mods: [], key: 2))
    check("a refused one changes nothing", s.keys == pair && !s.keysNote.isEmpty, s.keysNote)
    s.mayChoose = { false }
    s.chooseKeys()
    check("not in the middle of a talk", !s.choosing, "")
    UserDefaults.standard.set(kept, forKey: "keys")

    check("a quiet minute is counted down, a talk is not", Ending.of(quiet: 39, talked: 100) == nil && Ending.of(quiet: 41, talked: 100) == .quiet(19) && Ending.of(quiet: 59.5, talked: 100) == .quiet(1)
        && Ending.of(quiet: 61, talked: 100) == .quiet(0) && Ending.of(quiet: 0, talked: 575) == .long(25) && Ending.of(quiet: 0, talked: 601) == nil, "")
}

/// The memory of the last hour: the topic goes from app to app, what they wrote to people does not.
private func beforeChecks(_ check: (String, Bool, String) -> Void) {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    let ai = Reader(kind: "ai", name: "Warp"), chat = Reader(kind: "chat", name: "WhatsApp"), post = Reader(kind: "post", name: "linkedin.com in Dia")
    func said(_ min: Double, _ to: Reader, _ text: String, _ heard: String = "x") -> Record {
        Record(id: "\(min)", at: t0.addingTimeInterval(-min * 60), app: to.name, mode: "english", heard: heard, wrote: text, reader: to)
    }
    let long = String(repeating: "a", count: 900)
    var hour: [Record] = [said(0.5, ai, "newest"), said(5, post, "the\npost"), said(9, chat, "to family")]
    hour += [said(20, ai, long), said(61, ai, "too old"), said(3, ai, "", "")]
    let mind = Before.of(hour, for: ai, at: t0), lines = mind.split(separator: "\n")
    check("the last hour, oldest first, from other apps too", mind.hasSuffix("[linkedin.com in Dia, 5 min ago] the post\n[same place, just now] newest"), mind)
    check("a chat stays in its chat", !mind.contains("family"), "")
    check("and is remembered there", Before.of(hour, for: chat, at: t0).contains("[same place, 9 min ago] to family"), "")
    check("older than an hour or failed is not in it", !mind.contains("too old") && lines.count == 3, "\(lines.count)")
    check("an old long one is cut", (lines.first?.count ?? 999) < 540, "")
    check("nothing said yet is nothing", Before.of([], for: ai).isEmpty, "")
}
