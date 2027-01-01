// The signs of the two that can write: the first letter of each name, in Arabic. ك for Claude (كلود), ش for ChatGPT (شات جي بي تي).
// The makers' own logos are not in here, they may be used only with their permission.
import SwiftUI

struct BrandMark: Shape {
    let brain: Brain
    private static let signs = Dictionary(uniqueKeysWithValues: Brain.allCases.map { ($0, sign($0 == .claude ? "ك" : "ش")) })

    static func color(_ b: Brain) -> Color { Color(red: 1, green: 0.961, blue: 0.894) }

    func path(in r: CGRect) -> Path {
        let p = Self.signs[brain] ?? Path(), b = p.boundingRect, k = min(r.width / b.width, r.height / b.height)
        return p.applying(CGAffineTransform(translationX: -b.midX, y: -b.midY).concatenating(.init(scaleX: k, y: k)).concatenating(.init(translationX: r.midX, y: r.midY)))
    }

    private static func sign(_ s: String) -> Path {
        let all = CGMutablePath(), line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: Letter.black.ct(200)]))
        for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
            let n = CTRunGetGlyphCount(run), whole = CFRange(location: 0, length: n)
            guard let font = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName as String] else { continue }
            var g = [CGGlyph](repeating: 0, count: n), at = [CGPoint](repeating: .zero, count: n)
            CTRunGetGlyphs(run, whole, &g); CTRunGetPositions(run, whole, &at)
            for i in 0..<n {
                if let p = CTFontCreatePathForGlyph(font as! CTFont, g[i], nil) { all.addPath(p, transform: .init(translationX: at[i].x, y: at[i].y)) }
            }
        }
        return Path(all).applying(.init(scaleX: 1, y: -1))
    }
}
