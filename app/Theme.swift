// Otto's look: nine colors, a picture behind everything, see-through panels, one accent. (Otto, Apache 2.0)
import AppKit
import CoreText
import SwiftUI

struct Look: Equatable, Identifiable {
    let id: String, name: String, light: Bool
    let ink: Color, surface: Color, raised: Color, paper: Color, muted: Color
    let signal: Color, amber: Color, red: Color, cyan: Color

    init(_ id: String, _ name: String, light: Bool = false, _ hex: [UInt32]) {
        self.id = id; self.name = name; self.light = light
        let c = hex.map { Color(red: Double($0 >> 16 & 255) / 255, green: Double($0 >> 8 & 255) / 255, blue: Double($0 & 255) / 255) }
        ink = c[0]; surface = c[1]; raised = c[2]; paper = c[3]; muted = c[4]
        signal = c[5]; amber = c[6]; red = c[7]; cyan = c[8]
    }

    /// The first one is our own: the morning over the lake that the setup ends with. It is drawn by the program, there is no picture file.
    static let all = [
        Look("sunrise", "Sunrise", [0x1A1019, 0x261824, 0x33222F, 0xFFF4E2, 0xC9AEB2, 0xFFCC8F, 0xF2A65A, 0xF0645A, 0x8FC7D9]),
        Look("shorelight", "Shorelight", [0x081A1C, 0x0D2426, 0x143033, 0xF2EBD6, 0x94B2AB, 0xFAC24C, 0xEB8C4C, 0xF26954, 0x61CCD1]),
        Look("highfell", "Highfell", light: true, [0xEDE8D6, 0xF7F2E3, 0xFFFAED, 0x24291C, 0x5C614F, 0x216B33, 0x8C590D, 0xAD291F, 0x0D616B]),
        Look("nightspire", "Nightspire", [0x0E0D0B, 0x171513, 0x211E1B, 0xF0E6D4, 0xA3998A, 0xFCBD3D, 0xED9442, 0xF05C47, 0x70C7BD]),
        Look("farfield", "Farfield", [0x060F0D, 0x0B1A16, 0x13261F, 0xEBF2E6, 0x99AD9E, 0x73D966, 0xF28C40, 0xF25C4C, 0x66BFF2]),
        Look("ringfall", "Ringfall", [0x06111F, 0x0B1A2B, 0x12263B, 0xDBEDFA, 0x91ADC4, 0x4CDBEB, 0xF2AD45, 0xF55E6B, 0x61C7FF]),
        Look("halcyon", "Halcyon", [0x131018, 0x1F1A24, 0x2B2129, 0xF5E8D1, 0xADA19E, 0xE8874A, 0xF2B852, 0xF0594C, 0x66C9C2]),
    ]
    static func named(_ id: String) -> Look { all.first { $0.id == id } ?? all[0] }
    var picture: NSImage? { Look.picture(id) }

    private static var cache: [String: NSImage] = [:]
    private static func drawn(_ w: Int, _ h: Int) -> NSImage? {
        Sky.shared.still(Keepsake.morning, time: 20, w, h).map { NSImage(cgImage: $0, size: NSSize(width: w, height: h)) }
    }
    static func picture(_ id: String) -> NSImage? {
        if let i = cache[id] { return i }
        let i = id == "sunrise" ? drawn(1100, 688) : asset("themes/\(id).heic").flatMap { small($0, 2200) }
        cache = [id: i].compactMapValues { $0 }  // only the look in use stays in memory
        return i
    }

    /// The little pictures in Settings.
    static func thumb(_ id: String) -> NSImage? {
        if let i = thumbs[id] { return i }
        let i = id == "sunrise" ? drawn(320, 200) : asset("themes/\(id).heic").flatMap { small($0, 640) }
        thumbs[id] = i
        return i
    }
    private static var thumbs: [String: NSImage] = [:]

    private static func small(_ u: URL, _ px: Int) -> NSImage? {
        let o = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: px, kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        guard let s = CGImageSourceCreateWithURL(u as CFURL, nil), let c = CGImageSourceCreateThumbnailAtIndex(s, 0, o) else { return nil }
        return NSImage(cgImage: c, size: .zero)
    }
}

/// Files that ship inside the app. Test runs find them beside the code (SAYIT_ASSETS).
func asset(_ path: String) -> URL? {
    let roots = [Bundle.main.resourceURL, ProcessInfo.processInfo.environment["SAYIT_ASSETS"].map { URL(fileURLWithPath: $0) }]
    return roots.compactMap { $0?.appendingPathComponent(path) }.first { FileManager.default.fileExists(atPath: $0.path) }
}

private struct LookKey: EnvironmentKey { static let defaultValue = Look.named("shorelight") }
extension EnvironmentValues {
    var look: Look { get { self[LookKey.self] } set { self[LookKey.self] = newValue } }
}

// MARK: - Type: Inter for reading, mono for small labels, the system face for Arabic

private let interReady: Bool = {
    guard let u = asset("fonts/InterVariable.ttf") else { return false }
    return CTFontManagerRegisterFontsForURL(u as CFURL, .process, nil)
}()

extension Font {
    static func inter(_ size: CGFloat, _ w: Font.Weight = .regular) -> Font {
        interReady ? .custom("Inter Variable", fixedSize: size).weight(w) : .system(size: size, weight: w)
    }
    static func arabic(_ size: CGFloat) -> Font { .system(size: size) }
}

/// A small spaced capital label, Otto's way to name a section.
struct Micro: View {
    @Environment(\.look) private var look
    let s: String
    var color: Color?
    init(_ s: String, _ color: Color? = nil) { self.s = s; self.color = color }
    var body: some View {
        Text(s.uppercased()).font(.system(size: 9.5, weight: .semibold, design: .monospaced)).tracking(1.8)
            .foregroundStyle(color ?? look.muted)
    }
}

// MARK: - Surfaces

extension View {
    /// Hairline, a light top edge and a layered shadow.
    func lifted(_ look: Look, _ r: CGFloat, deep: Bool = false) -> some View {
        let s = RoundedRectangle(cornerRadius: r, style: .continuous)
        return overlay(s.strokeBorder(look.paper.opacity(0.10), lineWidth: 1))
            .shadow(color: .black.opacity(0.10), radius: 1, y: 1)
            .shadow(color: .black.opacity(deep ? 0.40 : 0.16), radius: deep ? 30 : 12, y: deep ? 18 : 6)
    }

    func card(_ look: Look, _ r: CGFloat = 12, pad: CGFloat = 18) -> some View {
        padding(pad).frame(maxWidth: .infinity, alignment: .leading)
            .background((look.light ? look.raised : look.ink).opacity(look.light ? 0.95 : 0.90), in: RoundedRectangle(cornerRadius: r, style: .continuous))
            .lifted(look, r)
    }

    func well(_ look: Look, focused: Bool = false, _ r: CGFloat = 9) -> some View {
        background(look.light ? look.raised : look.ink.opacity(0.55), in: RoundedRectangle(cornerRadius: r, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: r, style: .continuous)
                .strokeBorder(focused ? look.signal.opacity(0.9) : look.paper.opacity(0.12), lineWidth: focused ? 1.5 : 1))
            .animation(.easeOut(duration: 0.08), value: focused)
    }
}

struct Backdrop: View {
    @Environment(\.look) private var look
    /// How much of the picture is covered. Home shows it almost clear.
    let cover: Double
    var body: some View {
        GeometryReader { g in
            ZStack {
                look.ink
                if let p = look.picture {
                    Image(nsImage: p).resizable().aspectRatio(contentMode: .fill)
                        .frame(width: g.size.width, height: g.size.height).clipped()
                }
                LinearGradient(colors: [look.ink.opacity(cover), look.ink.opacity(cover), look.ink.opacity(min(cover + 0.28, 1))],
                               startPoint: .top, endPoint: .bottom)
            }
        }
    }
}

// MARK: - Controls

/// Quiet pill for everyday actions; `main` is the one gold button on a screen.
struct Pressable: ButtonStyle {
    enum Kind { case main, quiet, ghost, danger }
    var kind = Kind.quiet
    func makeBody(configuration c: Configuration) -> some View { Face(c: c, kind: kind) }

    struct Face: View {
        @Environment(\.look) private var look
        @Environment(\.isEnabled) private var on
        let c: ButtonStyleConfiguration
        let kind: Kind
        @State private var over = false

        private var fill: Color {
            switch kind {
            case .main: on ? look.signal : look.paper.opacity(0.08)
            case .quiet: look.paper.opacity(c.isPressed ? 0.18 : over && on ? 0.15 : 0.09)
            case .ghost, .danger: look.paper.opacity(c.isPressed ? 0.12 : over && on ? 0.08 : 0)
            }
        }
        private var tone: Color {
            switch kind {
            case .main: on ? (look.light ? look.raised : look.ink) : look.muted
            case .danger: look.red
            default: look.paper
            }
        }
        var body: some View {
            c.label.font(.inter(12.5, kind == .main ? .semibold : .medium)).foregroundStyle(tone)
                .labelStyle(Tight())
                .padding(.horizontal, 12).frame(height: 30)
                .background(fill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(.white.opacity(kind == .main && over && on && !c.isPressed ? 0.14 : 0)).allowsHitTesting(false))
                .contentShape(Rectangle())
                .scaleEffect(c.isPressed ? 0.97 : 1).opacity(on || kind == .main ? 1 : 0.45)
                .animation(.easeOut(duration: 0.08), value: over).animation(.spring(duration: 0.08), value: c.isPressed)
                .onHover { over = $0 }
        }
    }

    struct Tight: LabelStyle {
        func makeBody(configuration c: Configuration) -> some View {
            HStack(spacing: 6) { c.icon.font(.system(size: 11, weight: .medium)); c.title }
        }
    }
}

struct IconButton: View {
    @Environment(\.look) private var look
    let symbol: String, help: String
    var tint: Color?
    let action: () -> Void
    @State private var over = false
    init(_ symbol: String, _ help: String, tint: Color? = nil, action: @escaping () -> Void) {
        self.symbol = symbol; self.help = help; self.tint = tint; self.action = action
    }
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 12, weight: .medium)).foregroundStyle(tint ?? (over ? look.paper : look.muted))
                .frame(width: 30, height: 30)
                .background(look.paper.opacity(over ? 0.09 : 0), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(help).accessibilityLabel(help).onHover { over = $0 }.animation(.easeOut(duration: 0.08), value: over)
    }
}

/// Two choices side by side, the chosen one filled.
struct Pick<T: Hashable>: View {
    @Environment(\.look) private var look
    @Binding var value: T
    let options: [(T, String)]
    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { o in
                let on = o.0 == value
                Button { value = o.0 } label: {
                    Text(o.1).font(.inter(12, on ? .semibold : .medium)).lineLimit(1).fixedSize()
                        .foregroundStyle(on ? (look.light ? look.raised : look.ink) : look.muted)
                        .padding(.horizontal, 10).frame(maxWidth: .infinity).frame(height: 26)
                        .background(on ? look.paper : .clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3).background(look.paper.opacity(0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .animation(.spring(duration: 0.16), value: value)
    }
}

/// A switch in the theme's own accent.
struct Switch: ToggleStyle {
    func makeBody(configuration c: Configuration) -> some View { Face(c: c) }
    struct Face: View {
        @Environment(\.look) private var look
        let c: ToggleStyleConfiguration
        var body: some View {
            Button { withAnimation(.spring(duration: 0.16)) { c.isOn.toggle() } } label: {
                Capsule().fill(c.isOn ? look.signal : look.paper.opacity(0.16)).frame(width: 38, height: 22)
                    .overlay(alignment: c.isOn ? .trailing : .leading) {
                        Circle().fill(c.isOn ? (look.light ? look.raised : look.ink) : look.paper).padding(3)
                    }
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain).accessibilityAddTraits(.isToggle).accessibilityValue(c.isOn ? "On" : "Off")
        }
    }
}

struct Keycap: View {
    @Environment(\.look) private var look
    let s: String
    init(_ s: String) { self.s = s }
    var body: some View {
        Text(s).font(.inter(11, .medium)).foregroundStyle(look.paper).padding(.horizontal, 7).frame(height: 21)
            .background(look.paper.opacity(0.10), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(look.paper.opacity(0.16)))
    }
}

/// The keys they talk with.
struct Caps: View {
    let keys: [String]
    init(_ keys: [String]) { self.keys = keys }
    var body: some View { HStack(spacing: 5) { ForEach(Array(keys.enumerated()), id: \.offset) { Keycap($1) } }.fixedSize() }
}

struct Line: View {
    @Environment(\.look) private var look
    var body: some View { Rectangle().fill(look.paper.opacity(0.08)).frame(height: 1) }
}

struct Field: View {
    @Environment(\.look) private var look
    let hint: String
    @Binding var text: String
    var lines = 1
    var icon: String?
    @FocusState private var focused: Bool
    init(_ hint: String, _ text: Binding<String>, lines: Int = 1, icon: String? = nil) {
        self.hint = hint; _text = text; self.lines = lines; self.icon = icon
    }
    var body: some View {
        HStack(spacing: 8) {
            if let icon { Image(systemName: icon).font(.system(size: 12)).foregroundStyle(look.muted) }
            TextField("", text: $text, axis: lines > 1 ? .vertical : .horizontal)
                .textFieldStyle(.plain).font(.inter(13)).foregroundStyle(look.paper).lineLimit(lines > 1 ? 1...lines : 1...1).focused($focused)
                .accessibilityLabel(hint)
                .background(alignment: .leading) {
                    if text.isEmpty { Text(hint).font(.inter(13)).foregroundStyle(look.muted.opacity(0.75)).lineLimit(1).allowsHitTesting(false) }
                }
        }
        .padding(.horizontal, 11).padding(.vertical, 8).frame(minHeight: 34)
        .well(look, focused: focused).contentShape(Rectangle()).onTapGesture { focused = true }
    }
}

/// Text they can change, Arabic from the right.
struct Page: View {
    @Environment(\.look) private var look
    @Binding var text: String
    let arabic: Bool
    @FocusState private var focused: Bool
    var body: some View {
        TextEditor(text: $text).font(arabic ? .arabic(15) : .inter(14)).lineSpacing(arabic ? 5 : 4).foregroundStyle(look.paper)
            .scrollContentBackground(.hidden).focused($focused)
            .environment(\.layoutDirection, arabic ? .rightToLeft : .leftToRight)
            .padding(.horizontal, 7).padding(.vertical, 10)
            .well(look, focused: focused, 10)
    }
}

/// Words that wrap like text. In a right-to-left view SwiftUI mirrors it.
struct Flow: Layout {
    var gap: CGFloat = 6
    private func rows(_ width: CGFloat, _ subs: Subviews) -> (points: [CGPoint], size: CGSize) {
        var x: CGFloat = 0, y: CGFloat = 0, h: CGFloat = 0, w: CGFloat = 0
        var p: [CGPoint] = []
        for s in subs {
            let z = s.sizeThatFits(.unspecified)
            if x > 0, x + z.width > width { x = 0; y += h + gap; h = 0 }
            p.append(CGPoint(x: x, y: y))
            x += z.width + gap
            w = max(w, x - gap)
            h = max(h, z.height)
        }
        return (p, CGSize(width: width.isFinite ? width : w, height: y + h))
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        rows(proposal.width ?? .infinity, subviews).size
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (s, p) in zip(subviews, rows(b.width, subviews).points) {
            s.place(at: CGPoint(x: b.minX + p.x, y: b.minY + p.y), proposal: .unspecified)
        }
    }
}
