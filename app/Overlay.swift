// What floats over their other apps: the bar while they talk, and the card when the text lands.
import AppKit
import SwiftUI

/// Lets the first click work even though the panel never takes focus from their app.
final class ClickThrough<V: View>: NSHostingView<V> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

func floating(_ v: NSView, _ size: NSSize, clicks: Bool) -> NSPanel {
    let p = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    p.level = .statusBar
    p.isOpaque = false
    p.backgroundColor = .clear
    p.hasShadow = false
    p.hidesOnDeactivate = false
    p.isReleasedWhenClosed = false
    p.becomesKeyOnlyIfNeeded = true
    p.ignoresMouseEvents = !clicks
    p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
    p.contentView = v
    return p
}

/// The card sits top right, like a notification, so it never covers the text box they are writing in.
func corner(_ p: NSPanel) {
    let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
    if let f = screen?.visibleFrame { p.setFrameOrigin(NSPoint(x: f.maxX - p.frame.width + 8, y: f.maxY - p.frame.height + 12)) }
}

func bottom(_ p: NSPanel) {
    let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
    if let f = screen?.visibleFrame { p.setFrameOrigin(NSPoint(x: f.midX - p.frame.width / 2, y: f.minY + 6)) }
}

// MARK: - The bar

final class PillState: ObservableObject {
    enum Tone { case wait, live, busy, good, warn, bad }
    @Published var words = ""
    @Published var tone = Tone.wait
    @Published var keys = false
    @Published var bars: [CGFloat] = Array(repeating: 0.12, count: 7)
}

struct PillView: View {
    @ObservedObject var s: PillState
    @ObservedObject var store: Store
    private var color: Color {
        let l = store.look
        switch s.tone {
        case .live, .good: return l.signal
        case .busy, .warn: return l.amber
        case .bad: return l.red
        case .wait: return l.muted
        }
    }
    var body: some View {
        let look = store.look
        HStack(spacing: 10) {
            if s.tone == .live {
                HStack(spacing: 3) {
                    ForEach(s.bars.indices, id: \.self) { i in Capsule().fill(color).frame(width: 3, height: 4 + 16 * s.bars[i]) }
                }
                .frame(height: 20).animation(.easeOut(duration: 0.09), value: s.bars)
            } else if s.tone == .busy {
                Dots(color: color)
            } else {
                Circle().fill(color).frame(width: 8, height: 8)
            }
            Text(s.words).font(.inter(13, .medium)).foregroundStyle(look.paper).lineLimit(1).fixedSize()
            if s.keys {
                HStack(spacing: 5) {
                    Caps(store.keys.short)
                    Text("finish").foregroundStyle(look.muted)
                    Keycap("esc").padding(.leading, 4)
                    Text("cancel").foregroundStyle(look.muted)
                }
                .font(.inter(11.5)).padding(.leading, 2)
            }
        }
        .padding(.horizontal, 16).frame(height: 40)
        .background((look.light ? look.raised : look.ink).opacity(0.96), in: Capsule()).lifted(look, 20)
        .environment(\.look, look)
        .frame(width: 700, height: 84)
    }
}

struct Dots: View {
    let color: Color
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20)) { t in
            HStack(spacing: 4) {
                ForEach(0..<3) { i in
                    let w = sin(t.date.timeIntervalSinceReferenceDate * 6 - Double(i) * 0.9)
                    Circle().fill(color).frame(width: 6, height: 6).opacity(0.45 + 0.55 * max(0, w))
                }
            }
        }
    }
}

final class Pill {
    let state = PillState()
    private lazy var panel: NSPanel = floating(NSHostingView(rootView: PillView(s: state, store: .shared)), NSSize(width: 700, height: 84), clicks: false)
    private var hide: DispatchWorkItem?

    func show(_ s: String, _ tone: PillState.Tone, keys: Bool = false, for seconds: Double? = nil) {
        if Store.shared.first != nil { return }  // the sky says it
        hide?.cancel()
        state.words = s
        state.tone = tone
        state.keys = keys
        if !panel.isVisible { bottom(panel) }
        panel.orderFrontRegardless()
        if let seconds {
            let h = DispatchWorkItem { [weak self] in self?.gone() }
            hide = h
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: h)
        }
    }

    /// The bars follow their voice, so they can see it hears them.
    func level(_ l: Float) { state.bars = Array(state.bars.dropFirst()) + [CGFloat(min(1, max(0.06, (l * 9).squareRoot())))] }

    func gone() { hide?.cancel(); panel.orderOut(nil) }
}

// MARK: - The card

struct CardView: View {
    let r: Record
    let look: Look
    let fix: () -> Void, edit: () -> Void, copy: () -> Void, close: () -> Void
    let hover: (Bool) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(r.nowSaid).font(.arabic(13)).lineSpacing(4).foregroundStyle(look.muted).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, .rightToLeft)
            Text(r.nowEnglish).font(.inter(14.5, .medium)).lineSpacing(4).foregroundStyle(look.paper).lineLimit(5)
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 6) {
                Button(action: fix) { Label("Fix a word", systemImage: "text.badge.checkmark") }.buttonStyle(Pressable())
                Button(action: edit) { Label("Edit", systemImage: "pencil") }.buttonStyle(Pressable())
                Button(action: copy) { Label("Copy", systemImage: "doc.on.doc") }.buttonStyle(Pressable())
                Spacer()
                IconButton("xmark", "Close", action: close)
            }
            .padding(.top, 2)
        }
        .padding(16).frame(width: 480)
        .background((look.light ? look.raised : look.ink).opacity(0.96), in: RoundedRectangle(cornerRadius: 16, style: .continuous)).lifted(look, 16)
        .environment(\.look, look).environment(\.colorScheme, look.light ? .light : .dark)
        .onHover(perform: hover)
        .padding(24)
    }
}

final class Card {
    private var panel: NSPanel?
    private var hide: DispatchWorkItem?

    func show(_ r: Record, _ store: Store, fix: @escaping () -> Void, edit: @escaping () -> Void) {
        gone()
        let v = ClickThrough(rootView: CardView(
            r: r, look: store.look, fix: { [weak self] in self?.gone(); fix() }, edit: { [weak self] in self?.gone(); edit() },
            copy: { [weak self] in store.copy(r.nowEnglish); self?.gone() }, close: { [weak self] in self?.gone() },
            hover: { [weak self] over in if over { self?.hide?.cancel() } else { self?.leave(in: 3) } }))
        let p = floating(v, v.fittingSize, clicks: true)
        corner(p)
        p.orderFrontRegardless()
        panel = p
        leave(in: 8)
    }

    private func leave(in s: Double) {
        hide?.cancel()
        let h = DispatchWorkItem { [weak self] in self?.gone() }
        hide = h
        DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: h)
    }

    func gone() { hide?.cancel(); panel?.orderOut(nil); panel = nil }
}
