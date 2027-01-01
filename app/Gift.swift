// Two small pictures of the first run: what the Mac is about to ask, and their first sentence to keep.
import AppKit
import SwiftUI
import UniformTypeIdentifiers

private let cream = Color(red: 1, green: 0.955, blue: 0.885), warm = Color(red: 1, green: 0.80, blue: 0.56), plum = Color(red: 0.13, green: 0.07, blue: 0.12)

/// What to switch on in System Settings, in Sayit's own look: its icon, its name, and a switch that goes on.
/// It is no picture of a window of the Mac. Those looked real, people pressed them, and nothing happened. This one is a button: pressing it opens the real list.
struct MacAsk: View {
    let go: () -> Void
    @Environment(\.still) private var still
    private var name: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Sayit" }
    private static let icon: NSImage = asset("Sayit.icns").flatMap { NSImage(contentsOf: $0) } ?? NSApp?.applicationIconImage ?? NSImage()
    var body: some View {
        Button(action: go) {
            TimelineView(.animation(minimumInterval: 1 / 30, paused: still != nil)) { c in
                let on = still != nil || c.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.8) > 1.3
                VStack(alignment: .leading, spacing: 9) {
                    Text("In the list, find this and switch it on").font(.our(.sansMedium, 12)).foregroundStyle(cream.opacity(0.72))
                    HStack(spacing: 10) {
                        Image(nsImage: Self.icon).resizable().interpolation(.high).frame(width: 26, height: 26)
                        Text(name).font(.our(.sansBold, 14)).foregroundStyle(cream)
                        Spacer()
                        Capsule().fill(on ? warm : cream.opacity(0.16)).frame(width: 36, height: 21)
                            .overlay(alignment: on ? .trailing : .leading) { Circle().fill(on ? plum : cream.opacity(0.8)).padding(2.5) }
                            .animation(.spring(duration: 0.35, bounce: 0.25), value: on)
                    }
                    .padding(.horizontal, 12).frame(height: 46).background(cream.opacity(0.07), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .padding(14).frame(width: 340).background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(red: 0.11, green: 0.09, blue: 0.14).opacity(0.86)))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(cream.opacity(0.14)))
            }
        }
        .buttonStyle(.plain).help("Opens the list in System Settings")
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
