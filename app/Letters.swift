// Big Arabic. The letters are Thmanyah's, set the way their own guide says: one word heavy and the rest light, a letter stretched once and never twice.
// The dots of the letters are stars: they come down from the sky and land where they belong.
import AppKit
import MachO
import SwiftUI

/// Thmanyah's letters, packed inside the program by letters.sh. When they are not there, the Mac's own letters stand in.
enum Letter: Int, CaseIterable {
    case black, light, medium, text, sans, sansMedium, sansBold

    private static let packed: [CTFontDescriptor?] = {
        let none = [CTFontDescriptor?](repeating: nil, count: allCases.count)
        var n: UInt = 0
        guard let p = getsectiondata(#dsohandle.assumingMemoryBound(to: mach_header_64.self), "__TEXT", "__letters", &n), n > 8 else { return none }
        let key = (0..<256).map { UInt8(truncatingIfNeeded: $0 * 73 + 41) }
        var all = [UInt8](repeating: 0, count: Int(n))
        for i in 0..<Int(n) { all[i] = p[i] ^ key[i & 255] }
        func number(_ i: Int) -> Int { (0..<4).reduce(0) { $0 | Int(all[i + $1]) << (8 * $1) } }
        var at = 0
        return allCases.map { _ in
            guard at + 8 <= all.count else { return nil }
            let z = number(at), raw = number(at + 4)
            defer { at += 8 + z }
            guard at + 8 + z <= all.count, let d = try? NSData(data: Data(all[(at + 8)..<(at + 8 + z)])).decompressed(using: .zlib), d.length == raw else { return nil }
            return (CTFontManagerCreateFontDescriptorsFromData(d) as? [CTFontDescriptor])?.first
        }
    }()
    static var here: Bool { !packed.contains { $0 == nil } }

    private static var made: [String: CTFont] = [:]
    /// `reach`: the last letter of a word sweeps out under it.
    func ct(_ size: CGFloat, reach: Bool = false) -> CTFont {
        let k = "\(rawValue) \(size) \(reach)"
        if let f = Self.made[k] { return f }
        let f: CTFont
        if let d = Self.packed[rawValue] {
            let on = reach ? [[kCTFontOpenTypeFeatureTag as String: "salt", kCTFontOpenTypeFeatureValue as String: 1] as [String: Any]] : []
            f = CTFontCreateWithFontDescriptor(CTFontDescriptorCreateCopyWithAttributes(d, [kCTFontFeatureSettingsAttribute: on] as CFDictionary), size, nil)
        } else {
            let w: NSFont.Weight = [.heavy, .light, .medium, .regular, .regular, .medium, .bold][rawValue]
            let s = NSFont.systemFont(ofSize: size, weight: w)
            f = rawValue < 4 ? s.fontDescriptor.withDesign(.serif).flatMap { NSFont(descriptor: $0, size: size) } ?? s : s
        }
        Self.made[k] = f
        return f
    }
}
extension Font {
    static func our(_ l: Letter, _ size: CGFloat) -> Font { Font(l.ct(size)) }
}

/// One headline, line by line. `heavy` is the word that carries it.
struct Lines: Equatable {
    struct Line: Equatable { let s: String, heavy: Bool, reach: Bool }
    let lines: [Line]
    /// "احكي زي ما / *بتحكي~": a star makes the line heavy, a wave lets its last letter reach out.
    init(_ s: String) {
        lines = s.components(separatedBy: " / ").map { l in
            Line(s: l.trimmingCharacters(in: CharacterSet(charactersIn: "*~")), heavy: l.hasPrefix("*"), reach: l.hasSuffix("~"))
        }
    }
    var said: String { lines.map { $0.s.replacingOccurrences(of: "ـ", with: "") }.joined(separator: " ") }

    struct Drawn {
        struct Dot { let path: Path, mid: CGPoint, size: CGFloat, part: Double }
        struct Row { let ink: Path, box: CGRect, dots: [Dot] }
        let rows: [Row], size: CGSize
    }
    private static var made: [String: Drawn] = [:]
    /// How high the empty strip between two lines is, for a heavy letter of 1.
    static let strip: CGFloat = 0.075
    /// The outlines, with the right edge at 0 and the last line standing on 0.
    func drawn(heavy: CGFloat, light: CGFloat) -> Drawn {
        let key = "\(said) \(heavy) \(light)"
        if let d = Self.made[key] { return d }
        var rows: [Drawn.Row] = [], roof: CGFloat?
        for l in lines.reversed() {
            let size = l.heavy ? heavy : light, face = l.heavy ? Letter.black : .light
            let word = NSMutableAttributedString(string: l.s, attributes: [.font: face.ct(size), .writingDirection: [NSWritingDirection.rightToLeft.rawValue]])
            // Only the last letter reaches. One stretch in a word, never two.
            if l.reach { word.addAttribute(.font, value: face.ct(size, reach: true), range: NSRange(location: word.length - 1, length: 1)) }
            let line = CTLineCreateWithAttributedString(word)
            let wide = CTLineGetTypographicBounds(line, nil, nil, nil)
            var ink = Path(), dots: [(Path, CGRect)] = []
            for r in CTLineGetGlyphRuns(line) as! [CTRun] {
                let f = (CTRunGetAttributes(r) as NSDictionary)[kCTFontAttributeName] as! CTFont, n = CTRunGetGlyphCount(r)
                var g = [CGGlyph](repeating: 0, count: n), p = [CGPoint](repeating: .zero, count: n)
                CTRunGetGlyphs(r, CFRange(), &g)
                CTRunGetPositions(r, CFRange(), &p)
                for i in 0..<n {
                    guard let path = CTFontCreatePathForGlyph(f, g[i], nil) else { continue }
                    let put = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: p[i].x - wide, ty: -p[i].y)
                    for (piece, dot) in Self.pieces(path, size) {
                        let q = Path(piece).applying(put)
                        if dot { dots.append((q, q.boundingRect)) } else { ink.addPath(q) }
                    }
                }
            }
            // Between two lines there is always an empty strip, as wide as the page. No letter climbs into the line above it.
            let own = dots.reduce(ink.boundingRect) { $0.union($1.1) }
            let y = roof.map { $0 - own.maxY - heavy * Self.strip } ?? 0
            roof = own.minY + y
            let down = CGAffineTransform(translationX: 0, y: y)
            ink = ink.applying(down)
            dots = dots.map { ($0.0.applying(down), $0.1.offsetBy(dx: 0, dy: y)) }
            let box = dots.reduce(ink.boundingRect) { $0.union($1.1) }
            rows.insert(.init(ink: ink, box: box, dots: dots.map { p, b in
                .init(path: p.applying(.init(translationX: -b.midX, y: -b.midY)), mid: CGPoint(x: b.midX, y: b.midY), size: max(b.width, b.height), part: (box.maxX - b.midX) / max(1, box.width))
            }), at: 0)
        }
        let all = rows.reduce(CGRect.null) { $0.union($1.box) }
        let d = Drawn(rows: rows, size: CGSize(width: -all.minX, height: all.height))
        Self.made[key] = d
        return d
    }

    /// The closed shapes of one letter. A dot is a small diamond, alone or two that touch, and not a hole.
    static func pieces(_ path: CGPath, _ size: CGFloat) -> [(CGPath, Bool)] {
        var all: [(CGMutablePath, CGFloat, Int, Int)] = [], now = CGMutablePath(), area: CGFloat = 0, straight = 0, round = 0, last = CGPoint.zero, first = CGPoint.zero
        path.applyWithBlock { e in
            let k = e.pointee
            func to(_ p: CGPoint) { area += last.x * p.y - p.x * last.y; last = p }
            switch k.type {
            case .moveToPoint: now = CGMutablePath(); now.move(to: k.points[0]); first = k.points[0]; last = first; area = 0; straight = 0; round = 0
            case .addLineToPoint: now.addLine(to: k.points[0]); to(k.points[0]); straight += 1
            case .addQuadCurveToPoint: now.addQuadCurve(to: k.points[1], control: k.points[0]); to(k.points[1]); round += 1
            case .addCurveToPoint: now.addCurve(to: k.points[2], control1: k.points[0], control2: k.points[1]); to(k.points[0]); to(k.points[1]); to(k.points[2]); round += 1
            case .closeSubpath: to(first); now.closeSubpath(); all.append((now, area, straight, round))
            @unknown default: break
            }
        }
        let main = all.max { abs($0.1) < abs($1.1) }?.1 ?? 1
        return all.map { p, a, straight, round in
            let b = p.boundingBoxOfPath
            let big = max(b.width, b.height), pair = all.count > 1 && straight >= 4 && round <= 1 && big < size * 0.36
            // The Mac's own letters keep their dots as pieces of their own.
            let one = straight >= 3 && round == 0 && big < size * 0.24 && min(b.width, b.height) > big * 0.72
            return (p, a * main > 0 && (pair || one))
        }
    }
}

/// What each step says. One place, so every one can be checked: the font has all its letters, no line touches another.
enum Heads {
    static let hello = Lines("احكي زي ما / *بتحكي~"), brain = Lines("مين / *يكتبلك؟"), know = Lines("خليني / *أعرفك~"), may = Lines("ممكن / *أسمعك؟"), hear = Lines("*سامعك~")
    static func key(_ d: Know.Dialect) -> Lines {
        switch d {
        case .egyptian: Lines("*زرارك / إيه؟")
        case .gulf: Lines("وش / *زرّك؟")
        case .levantine: Lines("شو / *زرّك؟")
        case .iraqi: Lines("شنو / *زرّك؟")
        case .sudanese: Lines("*زرّك / شنو؟")
        case .maghrebi: Lines("شنو / *زرّك؟")
        }
    }
    static func say(_ d: Know.Dialect) -> Lines {
        switch d {
        case .egyptian: Lines("قولي عملت إيه / *النهارده")
        case .gulf: Lines("قل لي وش سويت / *اليوم")
        case .levantine: Lines("احكيلي شو عملت / *اليوم")
        case .iraqi: Lines("قلي شسويت / *اليوم")
        case .sudanese: Lines("قول لي عملت شنو / *الليلــة")
        case .maghrebi: Lines("قولي شنو درتي / *اليوم")
        }
    }
    /// The film: four times "I want to say", each from another place, and one answer.
    static let film = [Lines("نفسي أقول"), Lines("ودي أقول"), Lines("بدي أقول"), Lines("بغيت نقول")], title = Lines("*قولها")
    static var all: [Lines] { film + [title, hello, brain, know, may, hear] + Know.Dialect.allCases.flatMap { [key($0), say($0)] } }
}

/// The headline being written: a light goes from right to left and leaves the letters behind it, and the stars come down as their dots.
struct Written: View, Animatable {
    let d: Lines.Drawn
    var t: Double
    var ink = Color.white, star = Color.orange
    /// Where the right end of the last line stands.
    let at: CGPoint
    /// Every star waits until this moment. For one big word: first the word, then the star.
    var last: Double?
    var animatableData: Double { get { t } set { t = newValue } }

    static let line = 0.85, gap = 0.42, fall = 0.62
    /// When the star of this dot lands, in seconds.
    static func land(_ row: Int, _ part: Double) -> Double { Double(row) * gap + line * (0.18 + 0.72 * part) + 0.30 }
    static func lands(_ d: Lines.Drawn) -> [Double] { d.rows.enumerated().flatMap { i, r in r.dots.map { land(i, $0.part) } }.sorted() }
    static func long(_ rows: Int) -> Double { Double(rows - 1) * gap + line + fall + 0.35 }

    var body: some View {
        Canvas { c, z in
            c.translateBy(x: at.x, y: at.y)
            for (i, r) in d.rows.enumerated() {
                let x = min(1, max(0, (t - Double(i) * Self.gap) / Self.line)), e = x * x * (3 - 2 * x)
                if x > 0 {
                    let soft = r.box.width * 0.20, edge = r.box.maxX - e * (r.box.width + soft), all = r.box.insetBy(dx: -30, dy: -30)
                    if e >= 1 { c.fill(r.ink, with: .color(ink)) } else {
                        c.drawLayer { k in
                            k.clipToLayer { m in m.fill(Path(all), with: .linearGradient(Gradient(colors: [.clear, .white]), startPoint: CGPoint(x: edge, y: 0), endPoint: CGPoint(x: edge + soft, y: 0))) }
                            k.fill(r.ink, with: .color(ink))
                        }
                        // The light of the pen itself.
                        c.drawLayer { k in
                            k.blendMode = .plusLighter
                            k.opacity = min(1, (1 - e) * 5)
                            k.clipToLayer { m in m.fill(Path(all), with: .linearGradient(Gradient(colors: [.clear, .white, .clear]), startPoint: CGPoint(x: edge - soft * 0.2, y: 0), endPoint: CGPoint(x: edge + soft * 1.1, y: 0))) }
                            k.addFilter(.blur(radius: 7))
                            k.fill(r.ink, with: .color(star))
                        }
                    }
                }
                for (j, s) in r.dots.enumerated() {
                    // It lands a moment after the light went by.
                    let land = last ?? Self.land(i, s.part)
                    let q = min(1, max(0, (t - land + Self.fall) / Self.fall))
                    if q <= 0 { continue }
                    let g = q * q, away = CGFloat((j * 47 + i * 31) % 100) / 100 - 0.35
                    let from = CGPoint(x: s.mid.x + 210 * away + 60, y: -at.y - 30)
                    func place(_ g: Double) -> CGPoint { CGPoint(x: from.x + (s.mid.x - from.x) * (1 - pow(1 - g, 1.4)), y: from.y + (s.mid.y - from.y) * g) }
                    let p = place(g), big = q < 1 ? 0.34 + 0.5 * g : 1 + 0.38 * exp(-(t - land) * 7) * cos((t - land) * 16)
                    if q < 1 {
                        var tail = Path()
                        tail.move(to: place(max(0, g - 0.16)))
                        tail.addLine(to: p)
                        c.stroke(tail, with: .linearGradient(Gradient(colors: [star.opacity(0), star.opacity(0.75)]), startPoint: place(max(0, g - 0.16)), endPoint: p), style: .init(lineWidth: s.size * 0.10, lineCap: .round))
                    }
                    let flash = q < 1 ? 0.8 : 0.30 + 0.70 * exp(-(t - land) * 3.2)
                    var h = c
                    h.translateBy(x: p.x, y: p.y)
                    h.rotate(by: .degrees(q < 1 ? 90 * (1 - g) : 0))
                    h.scaleBy(x: big, y: big)
                    var glow = h
                    glow.blendMode = .plusLighter
                    glow.opacity = flash * min(1, q * 4)
                    glow.addFilter(.blur(radius: s.size * 0.42))
                    glow.fill(s.path, with: .color(star))
                    h.opacity = min(1, q * 4)
                    h.fill(s.path, with: .color(star))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Running Arabic that is written from right to left in one go. Joined letters are never pulled apart.
struct Ink: TextRenderer, Animatable {
    var t: Double
    var animatableData: Double { get { t } set { t = newValue } }
    func draw(layout: Text.Layout, in c: inout GraphicsContext) {
        for l in layout {
            let b = l.typographicBounds.rect.insetBy(dx: -8, dy: -12)
            if t >= 1 { c.draw(l); continue }
            let soft = b.width * 0.25, edge = b.maxX - t * (b.width + soft)
            c.drawLayer { k in
                k.clipToLayer { m in m.fill(Path(b), with: .linearGradient(Gradient(colors: [.clear, .white]), startPoint: CGPoint(x: edge, y: 0), endPoint: CGPoint(x: edge + soft, y: 0))) }
                k.draw(l)
            }
        }
    }
}
