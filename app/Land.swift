// Landing the text where they were typing, and knowing whether it really landed.
import AppKit
import Carbon.HIToolbox

/// The app and the text box they were in when they finished talking.
struct Spot {
    let app: NSRunningApplication?
    let box: AXUIElement?

    static func now() -> Spot {
        let a = NSWorkspace.shared.frontmostApplication
        return Spot(app: a, box: a.flatMap { focused($0.processIdentifier) })
    }

    // MARK: can they write there?

    enum Takes { case yes, no, maybe }
    /// Apps with no place to write a text in. In Finder only a name they are changing counts.
    private static let mute = ["com.apple.finder", "com.apple.dock", "com.apple.loginwindow", "com.apple.systemuiserver", "com.apple.controlcenter",
                               "com.apple.notificationcenterui", "com.apple.systempreferences", "com.apple.WindowManager", "com.aboessa.sayit", "com.aboessa.sayit.new"]

    static func takes(_ id: String?, _ role: String?) -> Takes {
        if ["AXTextArea", "AXTextField", "AXComboBox", "AXSearchField"].contains(role) { return .yes }
        if id == nil || mute.contains(id!) || Box.isControl(role) { return .no }
        return .maybe  // many apps do not tell what is focused, and still take a paste
    }
    var takes: Takes { Spot.takes(app?.bundleIdentifier, box.flatMap { Box.get($0, kAXRoleAttribute) as? String }) }

    /// Where a talk goes. Normally where they are. If nothing can be written there (Finder, the desktop), the next window behind it.
    static func target() -> (spot: Spot, elsewhere: Bool) {
        let here = now()
        guard here.takes == .no else { return (here, false) }
        for w in CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? [] {
            guard w[kCGWindowLayer as String] as? Int == 0, let pid = w[kCGWindowOwnerPID as String] as? pid_t, pid != here.app?.processIdentifier,
                let b = w[kCGWindowBounds as String] as? [String: CGFloat], b["Width"] ?? 0 > 200, b["Height"] ?? 0 > 120,
                let a = NSRunningApplication(processIdentifier: pid), a.activationPolicy == .regular else { continue }
            let next = Spot(app: a, box: focused(pid))
            if next.takes != .no { return (next, true) }
        }
        return (here, false)
    }

    static func focused(_ pid: pid_t) -> AXUIElement? {
        let e = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(e, 0.25)
        let f = Box.get(e, kAXFocusedUIElementAttribute).flatMap { CFGetTypeID($0) == AXUIElementGetTypeID() ? ($0 as! AXUIElement) : nil }
        if f == nil { open(pid, e) }
        return f
    }

    /// Slack, Notion and other apps built on Electron keep their text boxes to themselves until they are asked once.
    private static var asked = Set<pid_t>()
    private static let askedLock = NSLock()
    private static func open(_ pid: pid_t, _ e: AXUIElement) {
        askedLock.lock()
        defer { askedLock.unlock() }
        guard !asked.contains(pid), let u = NSRunningApplication(processIdentifier: pid)?.bundleURL else { return }
        asked.insert(pid)
        if FileManager.default.fileExists(atPath: u.appendingPathComponent("Contents/Frameworks/Electron Framework.framework").path) {
            AXUIElementSetAttributeValue(e, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        }
    }

    var isFront: Bool { NSWorkspace.shared.frontmostApplication?.processIdentifier == app?.processIdentifier }

    /// Brings their app and their text box back to the front.
    func bringBack() {
        guard let app else { return }
        AXUIElementSetAttributeValue(AXUIElementCreateApplication(app.processIdentifier), kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        app.activate()
    }

    func focusBox() { if let box { AXUIElementSetAttributeValue(box, kAXFocusedAttribute as CFString, kCFBooleanTrue) } }
}

/// A text they selected before talking, in a box they can write in.
struct Picked {
    static let most = 6000
    let text: String
    var tooLong: Bool { text.count > Picked.most }

    /// Terminals keep an old selection long after they forgot it, and nothing in them can be replaced.
    private static let never = ["warp", "terminal", "iterm2", "ghostty", "kitty", "alacritty", "wezterm", "finder", "sayit"]

    static func now(_ app: NSRunningApplication?) -> Picked? {
        guard let app, !never.contains((app.localizedName ?? "").lowercased()), let e = Spot.focused(app.processIdentifier) else { return nil }
        return of(role: Box.get(e, kAXRoleAttribute) as? String, subrole: Box.get(e, kAXSubroleAttribute) as? String,
                  text: Box.get(e, kAXSelectedTextAttribute) as? String)
    }

    static func of(role: String?, subrole: String?, text: String?) -> Picked? {
        guard let role, ["AXTextArea", "AXTextField", "AXComboBox", "AXSearchField"].contains(role), subrole != "AXSecureTextField",
            let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return Picked(text: text)
    }

    /// The new text with the same line end the old one had, so the next paragraph does not jump up.
    func fit(_ new: String) -> String {
        let end = text.reversed().prefix { $0.isWhitespace }
        return new.trimmingCharacters(in: .whitespacesAndNewlines) + String(end.reversed())
    }
}

/// What can be seen of a text box: how long the text is, where the cursor is, a fingerprint of the text. Never the text itself.
struct Box: Equatable {
    var length: Int?
    var cursor: Int?
    var print: Int?

    static func get(_ e: AXUIElement, _ k: String) -> CFTypeRef? {
        AXUIElementSetMessagingTimeout(e, 0.25)
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(e, k as CFString, &v) == .success ? v : nil
    }

    static func read(_ e: AXUIElement) -> Box? {
        if get(e, kAXSubroleAttribute) as? String == "AXSecureTextField" { return nil }
        var b = Box()
        b.length = get(e, kAXNumberOfCharactersAttribute) as? Int
        if let r = get(e, kAXSelectedTextRangeAttribute), CFGetTypeID(r) == AXValueGetTypeID() {
            var c = CFRange()
            if AXValueGetValue(r as! AXValue, .cfRange, &c) { b.cursor = c.location }
        }
        if (b.length ?? 0) < 20000, let s = get(e, kAXValueAttribute) as? String { b.print = s.hashValue; b.length = b.length ?? s.utf16.count }
        return b == Box() ? nil : b
    }

    /// Did the paste change anything we can see? nil when the two cannot be compared.
    static func changed(_ a: Box?, _ b: Box?) -> Bool? {
        guard let a, let b else { return nil }
        var seen = false
        for (x, y) in [(a.length, b.length), (a.cursor, b.cursor), (a.print, b.print)] {
            if let x, let y { seen = true; if x != y { return true } }
        }
        return seen ? false : nil
    }

    /// The keys would go to a button or a menu, so a paste would vanish.
    static func isControl(_ role: String?) -> Bool {
        guard let role else { return false }
        return ["AXButton", "AXMenuButton", "AXPopUpButton", "AXMenu", "AXMenuItem", "AXMenuBar", "AXMenuBarItem", "AXLink", "AXImage", "AXCheckBox",
                "AXRadioButton", "AXSlider", "AXDockItem", "AXScrollBar", "AXToolbar"].contains(role)
    }
}

/// The clipboard. Tests swap it for one of their own, so they never touch theirs.
var board = NSPasteboard.general

/// Lends the text to the clipboard and notices the moment an app really takes it.
final class Loan: NSObject, NSPasteboardItemDataProvider {
    let text: String
    private let lock = NSLock()
    private var at: Date?
    var taken: Date? { lock.lock(); defer { lock.unlock() }; return at }
    init(_ text: String) { self.text = text }

    func pasteboard(_ p: NSPasteboard?, item: NSPasteboardItem, provideDataForType type: NSPasteboard.PasteboardType) {
        item.setString(text, forType: type)
        lock.lock()
        at = at ?? Date()
        lock.unlock()
    }
}

/// notTaken: the app never took the text, so it is safe to put it somewhere else.
enum Landing { case landed, unchecked, notSure, notTaken, noBox, unreachable, moved }

final class Lander {
    private let eyes = DispatchQueue(label: "sayit.eyes", qos: .userInitiated)
    private var clip: (old: [NSPasteboardItem], mine: Int, loan: Loan)?

    /// Puts the text there. `sent` comes at once, `done` when it is known whether it landed.
    /// If they moved on, their app comes forward for a blink and then they are back where they were.
    /// `over` is the selected text it should replace: if that is not selected any more, nothing is pasted.
    /// `stay`: do not go back, they should see where it went.
    func land(_ s: String, _ spot: Spot, over: String? = nil, stay: Bool = false, patience: Int = 50, sent: @escaping () -> Void, done: @escaping (Landing) -> Void) {
        if spot.isFront { return put(s, spot, over, sent: sent, done: done) }
        // They are typing somewhere else right now: wait for a short break, so none of their keys fall in the wrong app.
        if CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) < 0.6, patience > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self.land(s, spot, over: over, stay: stay, patience: patience - 1, sent: sent, done: done) }
            return
        }
        let went = NSWorkspace.shared.frontmostApplication
        spot.bringBack()
        var tries = 0
        func check() {
            if spot.isFront {
                spot.focusBox()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                    self.put(s, spot, over, sent: {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            if !stay, spot.isFront, let went { Spot(app: went, box: nil).bringBack() }
                            sent()
                        }
                    }, done: done)
                }
                return
            }
            tries += 1
            guard tries < 30 else { sent(); return done(.unreachable) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.03, execute: check)
        }
        check()
    }

    private func put(_ s: String, _ spot: Spot, _ over: String?, sent: @escaping () -> Void, done: @escaping (Landing) -> Void) {
        let e = spot.app.flatMap { Spot.focused($0.processIdentifier) }
        if Box.isControl(e.flatMap { Box.get($0, kAXRoleAttribute) as? String }) { sent(); return done(.noBox) }
        if let over, e.flatMap({ Box.get($0, kAXSelectedTextAttribute) as? String }) != over { sent(); return done(.moved) }
        let before = e.flatMap(Box.read)
        let loan = lend(s)
        let mine = board.changeCount
        press()
        sent()
        eyes.async {
            // An app that answers but takes nothing in 3 seconds has no place for it. Only a frozen one gets 8.
            let how = Lander.watch(loan, before: before, now: { e.flatMap(Box.read) }, answers: { spot.app.map { Lander.answers($0.processIdentifier) } ?? false })
            DispatchQueue.main.async {
                // Only when the app has the text does they get their old copy back. A slow app once pasted the old copy instead.
                if how == .landed || how == .unchecked { self.giveBack(mine) }
                done(how)
            }
        }
    }

    /// Waits until the text is in the box, or the app has taken it from the clipboard. A frozen app gets 8 seconds.
    static func watch(_ loan: Loan, before: Box?, now: () -> Box?, answers: () -> Bool = { false }, step: Double = 0.1, most: Double = 8) -> Landing {
        let start = Date()
        while Date().timeIntervalSince(start) < most {
            Thread.sleep(forTimeInterval: step)
            if before != nil, Box.changed(before, now()) == true, loan.taken != nil { return .landed }
            if let t = loan.taken, Date().timeIntervalSince(t) > 2 {
                return before == nil || Box.changed(before, now()) == nil ? .unchecked : .notSure
            }
            if loan.taken == nil, Date().timeIntervalSince(start) > most * 0.375, answers() { return .notTaken }
        }
        return loan.taken == nil ? .notTaken : .notSure
    }

    static func answers(_ pid: pid_t) -> Bool {
        let e = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(e, 0.3)
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(e, kAXRoleAttribute as CFString, &v) == .success
    }

    /// Puts the text on the clipboard. Marked so clipboard managers skip it.
    @discardableResult
    func lend(_ s: String) -> Loan {
        // Two talks close together: what is on the clipboard now is our first text, not theirs. Keep theirs.
        let old = clip.flatMap { $0.mine == board.changeCount ? $0.old : nil } ?? Self.copies(board)
        let loan = Loan(s)
        let i = NSPasteboardItem()
        i.setDataProvider(loan, forTypes: [.string])
        i.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
        board.clearContents()
        board.writeObjects([i])
        clip = (old, board.changeCount, loan)
        return loan
    }

    private(set) static var pasted: TimeInterval = 0

    private func press() {
        Self.pasted = ProcessInfo.processInfo.systemUptime
        let src = CGEventSource(stateID: .privateState)
        for d in [true, false] {
            let e = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: d)
            e?.flags = .maskCommand
            e?.setIntegerValueField(.eventSourceUserData, value: ourPaste)
            e?.post(tap: .cghidEventTap)
            if d { usleep(8000) }  // some apps miss a key that goes up in the same instant
        }
    }

    static func copies(_ pb: NSPasteboard) -> [NSPasteboardItem] {
        (pb.pasteboardItems ?? []).map { i in
            let c = NSPasteboardItem()
            for t in i.types { if let d = i.data(forType: t) { c.setData(d, forType: t) } }
            return c
        }
    }

    /// Gives them back what they had copied before.
    func giveBack(_ mine: Int) {
        guard let c = clip, c.mine == mine else { return }  // a newer paste took over
        clip = nil
        guard board.changeCount == mine else { return }  // they copied something themself
        board.clearContents()
        if !c.old.isEmpty { board.writeObjects(c.old) }
    }
}

/// There was no place for the text. They click in any text box and it lands there. Command + V works too: the text is on the clipboard.
final class Hand {
    private let lander: Lander
    private var watch: Any?, tick: Timer?, loan: Loan?, text = "", until = Date(), landing = false
    private var over: ((Bool, String?) -> Void)?
    init(_ l: Lander) { lander = l }
    var busy: Bool { over != nil }

    /// `end`: true and the app's name when it landed, false when time was up.
    func hold(_ s: String, for seconds: Double = 60, end: @escaping (Bool, String?) -> Void) {
        drop()
        text = s
        over = end
        until = Date().addingTimeInterval(seconds)
        loan = lander.lend(s)
        watch = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { self?.clicked(Spot.now()) }  // the box needs a blink to take the focus
        }
        tick = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
            guard let self, !self.landing else { return }
            if self.loan?.taken != nil { return self.finish(true, NSWorkspace.shared.frontmostApplication?.localizedName) }  // they pasted it themself
            if Date() > self.until { self.finish(false, nil) }
        }
    }

    func clicked(_ spot: Spot) {
        guard busy, !landing, spot.takes == .yes || (spot.takes == .maybe && spot.box == nil) else { return }
        landing = true
        lander.land(text, spot, sent: {}, done: { [weak self] how in
            guard let self, self.busy else { return }
            self.landing = false
            if how == .landed || how == .unchecked { self.finish(true, spot.app?.localizedName) }
            else { self.loan = self.lander.lend(self.text) }  // not this one, keep waiting
        })
    }

    private func finish(_ ok: Bool, _ name: String?) {
        let f = over
        drop()
        f?(ok, name)
    }

    func drop() {
        if let watch { NSEvent.removeMonitor(watch) }
        tick?.invalidate()
        watch = nil; tick = nil; over = nil; loan = nil; landing = false
    }
}

/// While a clicked recording runs, Esc belongs to Sayit. Without this it would also reach the app in front, and in Claude Code Esc stops Claude.
final class EscKey {
    private let pressed: () -> Void
    init(_ pressed: @escaping () -> Void) { self.pressed = pressed }
    func on() { HotKeys.shared.on(1, UInt32(kVK_Escape), 0) { [pressed] down in if down { pressed() } } }
    func off() { HotKeys.shared.off(1) }
}

/// Is sound still coming in?
enum MicHealth: Equatable { case fine, stopped, silent
    /// `last` is when sound last arrived. Their Mac once needed 3.3 s to open the microphone, so the first sound gets 8.
    static func of(opened: Date, last: Date?, now: Date) -> MicHealth {
        if let last { return now.timeIntervalSince(last) > 2.5 ? .stopped : .fine }
        return now.timeIntervalSince(opened) > 8 ? .silent : .fine
    }
}
