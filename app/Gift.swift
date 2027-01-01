// Two small pictures of the first run: what the Mac is about to ask, and their first sentence to keep.
import AppKit
import SwiftUI
import UniformTypeIdentifiers

private let cream = Color(red: 1, green: 0.955, blue: 0.885), warm = Color(red: 1, green: 0.80, blue: 0.56), plum = Color(red: 0.13, green: 0.07, blue: 0.12)

/// The Mac's own window, drawn before it comes, with the hand where theirs has to go. Nobody has to guess.
struct MacAsk: View {
    let access: Bool
    @Environment(\.still) private var still
    private var name: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Sayit" }
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: still != nil)) { c in
            let long = access ? 6.4 : 3.6, t = still.map { _ in access ? 5.2 : 2.3 } ?? c.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: long)
            VStack(spacing: 10) {
                ZStack {
                    if access && t > 2.9 { list(t - 2.9).transition(.opacity) } else { ask(t).transition(.opacity) }
                }
                .frame(width: 340, height: 134)
                .animation(.easeInOut(duration: 0.35), value: access && t > 2.9)
                Text("What your Mac will show you").font(.our(.sans, 11.5)).foregroundStyle(cream.opacity(0.5))
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
    /// Our own icon, at its full size, so it is drawn sharp.
    private static let icon: NSImage = asset("Sayit.icns").flatMap { NSImage(contentsOf: $0) } ?? NSApp?.applicationIconImage ?? NSImage()
    private func ease(_ x: Double) -> Double { let q = min(1, max(0, x)); return q * q * (3 - 2 * q) }
    private func sheet<V: View>(@ViewBuilder _ v: () -> V) -> some View {
        v().frame(width: 340, height: 134).background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(white: 0.155))).overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 1)).shadow(color: .black.opacity(0.45), radius: 18, y: 9)
    }
    private func hand(_ from: CGPoint, _ to: CGPoint, _ x: Double, press: Double) -> some View {
        let e = ease(x), down = press > 0 && press < 0.25
        return ZStack {
            if press > 0 && press < 0.7 { Circle().stroke(warm.opacity(0.9 * (1 - press / 0.7)), lineWidth: 1.6).frame(width: 14 + 44 * press, height: 14 + 44 * press) }
            Image(systemName: "cursorarrow").font(.system(size: 19, weight: .medium)).foregroundStyle(.white).shadow(color: .black.opacity(0.6), radius: 3, y: 1.5).offset(x: 6, y: 8).scaleEffect(down ? 0.86 : 1)
        }
        .position(x: from.x + (to.x - from.x) * e, y: from.y + (to.y - from.y) * e)
    }
    private func ask(_ t: Double) -> some View {
        sheet {
            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .top, spacing: 12) {
                    Image(nsImage: Self.icon).resizable().interpolation(.high).frame(width: 40, height: 40)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(access ? "“\(name)” would like to control this computer using accessibility features." : "“\(name)” would like to access the microphone.").font(.system(size: 12.5, weight: .bold)).foregroundStyle(.white)
                        Text(access ? "Grant access in Privacy & Security settings." : "Sayit listens only after you press your talk keys.").font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.7))
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    button(access ? "Deny" : "Don’t Allow", false, false)
                    button(access ? "Open System Settings" : "Allow", true, t > 1.75 && t < 2.0)
                }
            }
            .padding(14)
        }
        .overlay { hand(CGPoint(x: 130, y: 122), CGPoint(x: access ? 314 : 288, y: 109), (t - 0.5) / 1.0, press: t - 1.75) }
    }
    private func button(_ s: String, _ main: Bool, _ down: Bool) -> some View {
        Text(s).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 28)
            .background(Capsule(style: .circular).fill(main ? Color(red: 0.04, green: 0.48, blue: 1).opacity(down ? 0.7 : 1) : .white.opacity(0.13)))
    }
    private func list(_ t: Double) -> some View {
        sheet {
            VStack(alignment: .leading, spacing: 6) {
                Text("Accessibility").font(.system(size: 12.5, weight: .bold)).foregroundStyle(.white)
                Text("Allow the applications below to control your computer.").font(.system(size: 10)).foregroundStyle(.white.opacity(0.6))
                VStack(spacing: 0) {
                    row(nil, false)
                    Rectangle().fill(.white.opacity(0.08)).frame(height: 1).padding(.leading, 38)
                    row(name, t > 1.45)
                }
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(0.07)))
            }
            .padding(14)
        }
        .overlay { hand(CGPoint(x: 180, y: 126), CGPoint(x: 299, y: 105), (t - 0.35) / 0.9, press: t - 1.4) }
    }
    private func row(_ s: String?, _ on: Bool) -> some View {
        HStack(spacing: 9) {
            if let s { Image(nsImage: Self.icon).resizable().interpolation(.high).frame(width: 22, height: 22); Text(s).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white) }
            else { RoundedRectangle(cornerRadius: 5).fill(.white.opacity(0.14)).frame(width: 21, height: 21); Capsule().fill(.white.opacity(0.14)).frame(width: 74, height: 7) }
            Spacer()
            Capsule(style: .circular).fill(on ? Color(red: 0.2, green: 0.78, blue: 0.35) : .white.opacity(0.18)).frame(width: 30, height: 18)
                .overlay(alignment: on ? .trailing : .leading) { Circle().fill(.white).padding(2) }.animation(.spring(duration: 0.3, bounce: 0.2), value: on)
        }
        .padding(.horizontal, 10).frame(height: 31)
    }
}

/// Their first sentence as a card: the morning, the English big, the Arabic it came from, and the day.
struct Keepsake: View {
    let wrote: String, heard: String, day: Date
    static let size = CGSize(width: 1500, height: 1000)
    static let morning = Mood(dawn: 1, sun: 1, line: 0.5, depth: 5)
    var body: some View {
        let n = wrote.count
        ZStack(alignment: .topLeading) {
            if let c = Sky.shared.still(Self.morning, time: 20, 1500, 1000) { Image(decorative: c, scale: 1).resizable() } else { warm }
            Text(wrote).font(.our(.medium, n > 220 ? 38 : n > 130 ? 47 : n > 70 ? 58 : 72)).foregroundStyle(cream).lineSpacing(8).lineLimit(7).minimumScaleFactor(0.6)
                .shadow(color: Color(red: 0.25, green: 0.08, blue: 0.16).opacity(0.55), radius: 22).frame(width: 1080, height: 440, alignment: .topLeading).padding(.leading, 96).padding(.top, 88)
            Text(heard).font(.our(.text, heard.count > 160 ? 25 : 32)).foregroundStyle(plum.opacity(0.9)).lineSpacing(8).lineLimit(4).environment(\.layoutDirection, .rightToLeft).multilineTextAlignment(.leading)
                .frame(width: 760, height: 220, alignment: .topTrailing).position(x: 1404 - 380, y: 790)
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                Text("Sayit").font(.our(.medium, 42)).foregroundStyle(cream)
                Text(day.formatted(.dateTime.day().month(.wide).year())).font(.our(.sans, 24)).foregroundStyle(cream.opacity(0.8))
            }
            .shadow(color: plum.opacity(0.45), radius: 9).padding(.leading, 96).padding(.top, 878)
        }
        .frame(width: Self.size.width, height: Self.size.height).environment(\.colorScheme, .dark)
    }
    @MainActor func picture() -> NSImage? {
        let r = ImageRenderer(content: self)
        r.scale = 1
        return r.cgImage.map { NSImage(cgImage: $0, size: Self.size) }
    }
}

/// The card slides onto the water, leans toward the pointer, and one click keeps it. It is a file on their Mac, nothing is sent.
struct Gift: View {
    let wrote: String, heard: String
    @Environment(\.still) private var still
    @State private var picture: NSImage?
    @State private var here = false
    @State private var lean = CGSize.zero
    @State private var kept = false
    var body: some View {
        let on = here || still != nil
        Button(action: keep) {
            VStack(spacing: 9) {
                ZStack { if let picture { Image(nsImage: picture).resizable() } else { warm } }
                    .frame(width: 192, height: 128).clipShape(RoundedRectangle(cornerRadius: 3)).padding(7).background(RoundedRectangle(cornerRadius: 5).fill(Color(red: 1, green: 0.985, blue: 0.955)))
                    .shadow(color: .black.opacity(0.35), radius: 16, y: 12)
                    .rotation3DEffect(.degrees(lean.width * 16), axis: (0, 1, 0), perspective: 0.6).rotation3DEffect(.degrees(-lean.height * 14), axis: (1, 0, 0), perspective: 0.6)
                    .rotationEffect(.degrees(lean == .zero ? -5 : -2)).scaleEffect(lean == .zero ? 1 : 1.07)
                Text(kept ? "Kept" : "Keep your first words").font(.our(.sansMedium, 12.5)).foregroundStyle(cream.opacity(0.95)).shadow(color: plum.opacity(0.5), radius: 5)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).offset(x: on ? 0 : -330, y: on ? 0 : 70).rotationEffect(.degrees(on ? 0 : -24))
        .onContinuousHover { p in
            withAnimation(.spring(duration: 0.35, bounce: 0.2)) { if case .active(let q) = p { lean = CGSize(width: q.x / 206 - 0.5, height: q.y / 142 - 0.5) } else { lean = .zero } }
        }
        .task {
            picture = Keepsake(wrote: wrote, heard: heard, day: Date()).picture()
            guard still == nil else { return }
            try? await Task.sleep(for: .seconds(3.4))
            Tune.shared.wood()
            withAnimation(.spring(duration: 1.0, bounce: 0.24)) { here = true }
        }
        .help("Saves it as a picture on your Mac")
    }
    private func keep() {
        guard let t = picture?.tiffRepresentation, let png = NSBitmapImageRep(data: t)?.representation(using: .png, properties: [:]) else { return }
        let p = NSSavePanel()
        p.allowedContentTypes = [.png]
        p.nameFieldStringValue = "My first words with Sayit"
        p.begin { r in if r == .OK, let u = p.url, (try? png.write(to: u)) != nil { withAnimation { kept = true }; Tune.shared.star(7) } }
    }
}
