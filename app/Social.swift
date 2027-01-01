// Pictures of the whole app to show to people. `--social <folder>`. The person, the words and the numbers in them are made up.
import AppKit
import SwiftUI

/// A week of somebody who does not exist.
private func demoStore(_ look: String) -> Store {
    let said: [(String, String, String)] = [
        ("Slack", "خلينا نأجل الميتنج لبكرة، الأرقام لسه مخلصتش ومش عايز ندخل من غيرها", "Let's push the meeting to tomorrow. The numbers aren't done yet and I don't want to go in without them."),
        ("Claude", "اعملي نسخة تانية من الـ landing page بس الهيدلاين يبقى أقصر والزرار أوضح", "Make a second version of the landing page, but with a shorter headline and a clearer button."),
        ("Gmail", "ابعت للعميل ان الديزاين جاهز ومستنيين رأيه قبل يوم الخميس", "Tell the client the design is ready and we're waiting for their feedback before Thursday."),
        ("Notion", "فكرني أراجع الـ brief بتاع صحارى فودز وأشوف ناقصه إيه", "Remind me to review the Sahara Foods brief and see what's missing."),
        ("Slack", "الصفحة بتفتح بطيء أوي على الموبايل، حد يبص عليها النهارده", "The page loads really slowly on mobile. Can someone take a look today?"),
        ("Linear", "نقفل التاسك دي ونفتح واحدة جديدة للـ onboarding", "Let's close this task and open a new one for the onboarding."),
        ("Figma", "كبر المسافات شوية بين الكروت وخلي الألوان أهدى", "Add a bit more space between the cards and make the colors calmer."),
    ]
    let now = Date(), perDay = [9, 14, 11, 17, 12, 21, 16]
    var r: [Record] = [], id = 0
    for (d, n) in perDay.reversed().enumerated() {
        for k in 0..<n {
            let s = said[(d * 3 + k) % said.count]
            id += 1
            r.append(Record(id: "\(id)", at: now.addingTimeInterval(-Double(d) * 86400 - Double(k) * 1260 - 140), app: s.0, mode: "english", heard: s.1, wrote: s.2, length: Double(s.1.split(separator: " ").count) / 2.3))
        }
    }
    func w(_ a: String, _ h: [String], _ n: String) -> Word { Word(word: a, heard: h.map { .init(text: $0) }, note: n) }
    let s = Store(sample: r, words: [w("Sahara Foods", ["صحارى فودز", "sahara foot"], "a client, sauces and spices"), w("Figma", ["فيجما", "figure"], "where we design"), w("landing page", ["لاندنج بيدج", "ليندن بيج"], "the first page of a campaign"),
                                     w("Rana", ["رنا", "رانا"], "designer in the team"), w("onboarding", ["اون بوردنج"], "the first days of a new user"), w("Nile Bikes", ["نايل بايكس", "nail bikes"], "a client, city bikes"), w("brief", ["بريف", "brave"], "what the client wants, on one page"), w("Webflow", ["ويب فلو", "web floor"], "where we build sites")], look: Look.named(look))
    s.hiding = false
    return s
}

private struct Pane: View {
    let picture: NSImage, wide: CGFloat
    var body: some View {
        Image(nsImage: picture).resizable().interpolation(.high).frame(width: wide, height: wide * picture.size.height / picture.size.width)
            .clipShape(RoundedRectangle(cornerRadius: wide * 0.026, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: wide * 0.026, style: .continuous).strokeBorder(.white.opacity(0.16), lineWidth: 1))
            .shadow(color: .black.opacity(0.5), radius: wide * 0.05, y: wide * 0.026)
    }
}
/// The night on top with the name in it, and every page of the app under it.
private struct Everything: View {
    let size: CGSize, sky: CGFloat, across: Int, pages: [NSImage], edge: CGFloat
    var body: some View {
        let gap: CGFloat = 16, wide = (size.width - edge * 2 - gap * CGFloat(across - 1)) / CGFloat(across)
        ZStack(alignment: .top) {
            Color(red: 0.012, green: 0.013, blue: 0.030)
            Frame(t: Reel.answer + 3.2, still: true).frame(width: size.width, height: sky)
                .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.80), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            VStack(spacing: gap) {
                ForEach(0..<((pages.count + across - 1) / across), id: \.self) { r in
                    HStack(spacing: gap) { ForEach(r * across..<min(pages.count, (r + 1) * across), id: \.self) { Pane(picture: pages[$0], wide: wide) } }
                }
            }
            .frame(width: size.width, height: size.height - edge, alignment: .bottom)
        }
        .frame(width: size.width, height: size.height)
    }
}

func social(_ to: String) {
    try? FileManager.default.createDirectory(atPath: "\(to)/pages", withIntermediateDirectories: true)
    let since = Calendar.current.date(from: DateComponents(year: 2026, month: 9, day: 3)), page = NSSize(width: 1080, height: 720)
    var n = 0, all: [NSImage] = []
    func keep(_ name: String, _ v: some View, light: Bool = false) {
        n += 1
        let p = "\(to)/pages/\(String(format: "%02d", n))-\(name).png"
        png(v, page, p, light: light)
        if let i = NSImage(contentsOfFile: p) { all.append(i) }
    }
    let both: [Brain: FirstRun.Here] = [.claude: .ready, .chatgpt: .ready]
    func step(_ name: String, _ go: (FirstRun) -> Void) {
        let s = sampleStore("shorelight")
        s.name = "Sara"
        s.use(.usual)
        let f = FirstRun(store: s, probe: pretendMac(), start: false)
        go(f)
        s.stopChoosing()
        keep(name, FirstRunView(f: f, store: s, still: 20))
    }
    step("hello") { $0.set(.hello) }
    step("who-writes") { $0.set(.brain, brains: both, pick: .claude) }
    step("learn-my-words") { $0.set(.know, brains: both, pick: .claude, counts: [(.claude, 3412, since), (.chatgpt, 208, since)]) }
    step("my-words") { $0.set(.know, brains: both, pick: .claude, knowing: .done, stars: madeUp, person: someone) }
    step("microphone") { $0.set(.hear, mic: .some(nil), access: false) }
    step("my-key") { $0.set(.key) }
    step("say-it") { $0.set(.say) }
    step("sunrise") { $0.set(.say); $0.got("النهارده قفلت الديزاين بتاع صحارى فودز وبعته لرنا، وبكرة هنبدأ في الموبايل", "Today I finished the Sahara Foods design and sent it to Rana. Tomorrow we start on mobile.") }
    for (name, where_) in [("home", Store.Place.home), ("history", .history), ("words", .words), ("settings", .settings)] {
        let s = demoStore("shorelight")
        s.name = "Sara"
        s.go(where_)
        s.hiding = false
        keep(name, Main(store: s))
    }
    guard all.count == 12 else { return print("only \(all.count) of 12 pages") }
    // Tall for LinkedIn and Instagram, wide for X and a website, and the name alone.
    png(Everything(size: CGSize(width: 1080, height: 1350), sky: 640, across: 3, pages: [0, 1, 3, 4, 5, 7, 8, 9, 11].map { all[$0] }, edge: 36), NSSize(width: 1080, height: 1350), "\(to)/sayit-everything-tall.png")
    png(Everything(size: CGSize(width: 1600, height: 1440), sky: 680, across: 4, pages: all, edge: 40), NSSize(width: 1600, height: 1440), "\(to)/sayit-everything-wide.png")
    png(Frame(t: Reel.answer + 3.2, still: true), NSSize(width: 1080, height: 1350), "\(to)/sayit-name-tall.png")
    png(Frame(t: Reel.answer + 3.2, still: true), NSSize(width: 1600, height: 900), "\(to)/sayit-name-wide.png")
    for k in ["firstStep", "brain", "dialect", "firstDone"] { UserDefaults.standard.removeObject(forKey: k) }
    print("12 pages and 4 posters in \(to)")
}
