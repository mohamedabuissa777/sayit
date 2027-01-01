// The keys they talk with. Control + Fn until they pick others in Settings.
import AppKit
import Carbon

struct Shortcut: Equatable {
    enum Mod: String, CaseIterable { case control, option, shift, command, fn }
    enum Side: String { case left, right }
    var mods: Set<Mod>
    var side: Side?   // for one key alone: the left and the right one are different keys
    var key: UInt16?  // a normal key pressed with them, or F13 and so on

    static let usual = Shortcut(mods: [.control, .fn])

    /// One key like right Command.
    var alone: Bool { key == nil && mods.count == 1 }
    /// Left Command, left Option and Control are part of many shortcuts, so they wait a moment before the microphone opens.
    var busy: Bool { alone && side == .left }
    /// Fn with others next to it on the keyboard: a finger that also touches Option does no harm.
    var loose: Bool { key == nil && mods.count > 1 && mods.contains(.fn) }

    var caps: [String] {
        let m = Mod.allCases.filter(mods.contains).map(\.rawValue)
        return (alone ? [[side?.rawValue, m[0]].compactMap { $0 }.joined(separator: " ")] : m) + (key.map { [Self.label($0)] } ?? [])
    }
    /// For small places: signs when there are more than two.
    var short: [String] {
        let signs = ["control": "⌃", "option": "⌥", "shift": "⇧", "command": "⌘", "return": "↩", "tab": "⇥", "delete": "⌫", "forward delete": "⌦",
                     "enter": "⌤", "home": "↖", "end": "↘", "page up": "⇞", "page down": "⇟"]
        return caps.count > 2 ? caps.map { signs[$0] ?? $0 } : caps
    }
    /// "Control + Fn"
    var name: String { caps.map { $0.count == 1 ? $0 : $0.capitalized }.joined(separator: " + ") }

    // Kept as words, "right command" or "control option 2", where the number is the key.
    var saved: String { ([side?.rawValue].compactMap { $0 } + Mod.allCases.filter(mods.contains).map(\.rawValue) + (key.map { ["\($0)"] } ?? [])).joined(separator: " ") }
    init(mods: Set<Mod>, side: Side? = nil, key: UInt16? = nil) {
        self.mods = mods
        self.key = key
        self.side = key == nil && mods.count == 1 && mods != [.fn] ? side ?? .left : nil
    }
    init?(saved: String) {
        let w = saved.split(separator: " ").map(String.init)
        self.init(mods: Set(w.compactMap { Mod(rawValue: $0) }), side: w.compactMap { Side(rawValue: $0) }.first, key: w.compactMap { UInt16($0) }.first)
        if case .no = verdict(system: []) { return nil }
    }

    // MARK: the name of a key

    static let own: [UInt16: String] = [
        36: "return", 48: "tab", 49: "space", 51: "delete", 53: "esc", 76: "enter", 114: "help", 115: "home", 116: "page up", 117: "forward delete",
        119: "end", 121: "page down", 123: "←", 124: "→", 125: "↓", 126: "↑",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
        105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
    ]
    /// F1 to F20. They type nothing, so they may stand alone.
    static func isF(_ k: UInt16) -> Bool { own[k].map { $0.hasPrefix("F") } ?? false }
    /// macOS adds Fn by itself to these.
    static func addsFn(_ k: UInt16) -> Bool { isF(k) || (114...126).contains(k) }

    /// What is printed on the key, in English even while they type in Arabic.
    static func label(_ k: UInt16) -> String {
        if let n = own[k] { return n }
        guard let s = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
            let p = TISGetInputSourceProperty(s, kTISPropertyUnicodeKeyLayoutData) else { return "key \(k)" }
        let data = Unmanaged<CFData>.fromOpaque(p).takeUnretainedValue() as Data
        var dead: UInt32 = 0, n = 0, c = [UniChar](repeating: 0, count: 4)
        data.withUnsafeBytes {
            _ = UCKeyTranslate($0.bindMemory(to: UCKeyboardLayout.self).baseAddress!, k, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                               OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, 4, &n, &c)
        }
        let t = String(utf16CodeUnits: c, count: n).trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
        return t.isEmpty ? "key \(k)" : t.uppercased()
    }

    // MARK: can it be used?

    enum Verdict: Equatable { case yes, but(String), no(String) }

    /// `system`: the shortcuts macOS itself has switched on. `fnFree`: they told macOS that Fn alone does nothing.
    func verdict(system: [Shortcut], fnFree: Bool = false) -> Verdict {
        guard let key else {
            if mods.isEmpty { return .no("Press the keys you want") }
            if mods == [.shift] { return .no("Shift is for capital letters. Try right Option") }
            if mods.count > 3 { return .no("Three of these at most") }
            if mods == [.fn] { return fnFree ? .yes : .but("Your Mac may also change the keyboard language or show emoji when you press Fn. Choose Do Nothing for it in Keyboard settings") }
            if busy { return .but("\(name) is in many shortcuts, so it waits a moment before it listens. Right Option is quicker") }
            if mods.contains(.shift) { return .but("With Shift in it, you cannot hold Shift to switch between English and As spoken") }
            return .yes
        }
        if key == 53 { return .no("Esc cancels a talk, so it cannot start one") }
        if system.contains(self) { return .no("macOS uses \(name) already") }
        if Self.isF(key), !mods.contains(.fn) { return .yes }
        if mods.contains(.fn) { return .no("Fn does not work together with \(Self.label(key)). Use Control, Option or Command") }
        let strong = mods.subtracting([.shift])
        if strong.isEmpty { return .no("You type with \(Self.label(key)). Hold Control and Option with it") }
        if mods == [.command] || mods == [.control] { return .no("Apps use \(name) themselves. Add Option to it") }
        if mods.contains(.shift) { return .but("With Shift in it, you cannot hold Shift to switch between English and As spoken") }
        return .yes
    }

    /// The shortcuts macOS has on right now, like Command + Space.
    static func system() -> [Shortcut] {
        var a: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&a) == noErr, let all = a?.takeRetainedValue() as? [[String: Any]] else { return [] }
        return all.compactMap { d in
            guard d[kHISymbolicHotKeyEnabled as String] as? Bool == true, let k = d[kHISymbolicHotKeyCode as String] as? Int, k < 200,
                let m = d[kHISymbolicHotKeyModifiers as String] as? Int else { return nil }
            var s = Set<Mod>()
            for (bit, mod) in [(cmdKey, Mod.command), (shiftKey, .shift), (optionKey, .option), (controlKey, .control), (1 << 17, .fn)] where m & bit != 0 { s.insert(mod) }
            if addsFn(UInt16(k)) { s.remove(.fn) }
            return Shortcut(mods: s, key: UInt16(k))
        }
    }
    static var fnFree: Bool { CFPreferencesCopyAppValue("AppleFnUsageType" as CFString, "com.apple.HIToolbox" as CFString) as? Int == 0 }

    /// For the Mac's own hot keys.
    var carbon: UInt32 {
        [(Mod.command, cmdKey), (.shift, shiftKey), (.option, optionKey), (.control, controlKey)].reduce(0) { mods.contains($1.0) ? $0 | UInt32($1.1) : $0 }
    }
}

/// Which of the special keys are down now.
struct Down: Equatable {
    var mods: Set<Shortcut.Mod> = []
    var right: Set<Shortcut.Mod> = []

    init(_ m: Set<Shortcut.Mod> = [], right: Set<Shortcut.Mod> = []) { mods = m; self.right = right }
    init(_ f: NSEvent.ModifierFlags) {
        for (flag, m) in [(NSEvent.ModifierFlags.control, Shortcut.Mod.control), (.option, .option), (.shift, .shift), (.command, .command), (.function, .fn)] where f.contains(flag) { mods.insert(m) }
        // The side is in the low bits. A keyboard that does not say counts as left.
        for (bit, other, m) in [(UInt(0x10), UInt(0x08), Shortcut.Mod.command), (0x40, 0x20, .option), (0x2000, 0x01, .control), (0x04, 0x02, .shift)]
        where f.rawValue & bit != 0 && f.rawValue & other == 0 { right.insert(m) }
    }
}

/// Follows the special keys and says when theirs are pressed and let go. It touches nothing, so it can be checked without a keyboard.
/// A shortcut with a normal key in it does not come through here, the Mac tells us about that one (`HotKeys`).
struct Grip {
    enum Say: Equatable {
        case down(shift: Bool), up, shift
        case broken  // it was part of something else
        case wait    // ask `still` again after `Grip.pause`
    }
    static let pause = 0.35, click = 0.5

    let s: Shortcut
    private(set) var held = false
    private var armed: TimeInterval?  // one key alone, not sure yet that they mean us
    private var since: TimeInterval = 0
    private var mixed = false
    private var last: Down

    init(_ s: Shortcut, now: Down = Down()) { self.s = s; last = now }

    private func fits(_ d: Down) -> Bool {
        if s.loose { return d.mods.isSuperset(of: s.mods) }
        guard d.mods.subtracting(s.mods.contains(.shift) ? [] : [.shift]) == s.mods else { return false }
        return s.side == nil || d.right.isSuperset(of: s.mods) == (s.side == .right)
    }

    /// `free`: a talk runs without holding. `touched`: a key or the mouse was used since the time in `since`.
    mutating func change(_ d: Down, at t: TimeInterval, free: Bool, touched: (TimeInterval) -> Bool = { _ in false }) -> [Say] {
        guard s.key == nil else { return [] }
        let before = last
        last = d
        let shift = d.mods.contains(.shift) && !s.mods.contains(.shift)
        if held {
            if d.mods.isSuperset(of: s.mods) {
                if !d.mods.subtracting(s.mods).subtracting([.shift]).isEmpty { mixed = true }
                return shift && !before.mods.contains(.shift) ? [.shift] : []
            }
            held = false
            return [!s.loose && t - since < Self.click && (mixed || touched(since)) ? .broken : .up]
        }
        if let a = armed {
            if fits(d) { return [] }
            armed = nil
            return d.mods.isDisjoint(with: s.mods) && d.mods.subtracting([.shift]).isEmpty && !touched(a) ? [.down(shift: shift || before.mods.contains(.shift)), .up] : []
        }
        // Only a key that goes down starts it. Letting go of Command after Command + Option must not count as Option.
        guard fits(d), d.mods.isSuperset(of: before.mods), d.mods != before.mods || d.right != before.right else { return [] }
        since = t
        mixed = false
        if s.alone, free || s.busy {
            armed = t
            return free ? [] : [.wait]
        }
        held = true
        return [.down(shift: shift)]
    }

    /// They still hold it, and pressed nothing else: they mean us.
    mutating func still(_ touched: Bool) -> [Say] {
        guard armed != nil else { return [] }
        armed = nil
        if touched { return [] }
        held = true
        return [.down(shift: last.mods.contains(.shift))]
    }
    /// When the key that waits went down.
    var waiting: TimeInterval? { armed }

    /// A normal key went down: the special key was part of another shortcut.
    mutating func other() { armed = nil }
}

/// Listens while they show the keys they want.
struct Catch {
    enum Say: Equatable { case nothing, showing([String]), picked(Shortcut), stop, no(String) }
    private var most = Down()
    private var rest = false  // that one is settled: wait until everything is let go

    mutating func change(_ d: Down, key: UInt16) -> Say {
        if key == 57 { return .no("Caps Lock cannot be used. Try right Option") }
        if d.mods.isEmpty { defer { most = Down(); rest = false }; return rest || most.mods.isEmpty ? .nothing : .picked(only(most)) }
        if rest { return .nothing }
        if d.mods.isSuperset(of: most.mods) { most = d; return .showing(only(d).caps) }
        rest = true
        return .picked(only(most))
    }
    mutating func press(_ k: UInt16, _ d: Down) -> Say {
        if k == 179 { return .nothing }  // Fn alone sends this by itself
        var m = d.mods
        if Shortcut.addsFn(k) { m.remove(.fn) }
        if k == 53, m.isEmpty { return .stop }
        rest = !d.mods.isEmpty
        most = Down()
        return .picked(Shortcut(mods: m, key: k))
    }
    private func only(_ d: Down) -> Shortcut { Shortcut(mods: d.mods, side: d.right.isEmpty ? .left : .right) }
}

/// Was a key or the mouse used in the last moments? This also sees Command + Tab and the like, which macOS keeps for itself.
func touchedKeys(since t: TimeInterval, mouse: Bool) -> Bool {
    if Lander.pasted > t { return false }  // that was Sayit itself, putting the last text in place
    let ago = ProcessInfo.processInfo.systemUptime - t
    return ([.keyDown] + (mouse ? [.leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel] : []))
        .contains { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) < ago }
}

/// Keys the Mac gives to Sayit alone: the app in front never sees them.
final class HotKeys {
    static let shared = HotKeys()
    private var refs: [UInt32: EventHotKeyRef] = [:]
    private var acts: [UInt32: (Bool) -> Void] = [:]
    private var handler: EventHandlerRef?

    /// `act` gets true when it goes down and false when it goes up. False back: another app has it.
    @discardableResult
    func on(_ id: UInt32, _ key: UInt32, _ mods: UInt32, alone: Bool = false, _ act: @escaping (Bool) -> Void) -> Bool {
        if handler == nil {
            var kinds = [kEventHotKeyPressed, kEventHotKeyReleased].map { EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0)) }
            InstallEventHandler(GetApplicationEventTarget(), { _, e, me in
                var h = EventHotKeyID()
                guard GetEventParameter(e, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &h) == noErr
                else { return OSStatus(eventNotHandledErr) }
                Unmanaged<HotKeys>.fromOpaque(me!).takeUnretainedValue().acts[h.id]?(GetEventKind(e) == UInt32(kEventHotKeyPressed))
                return noErr
            }, 2, &kinds, Unmanaged.passUnretained(self).toOpaque(), &handler)
        }
        acts[id] = act
        guard refs[id] == nil else { return true }
        var ref: EventHotKeyRef?
        let r = RegisterEventHotKey(key, mods, EventHotKeyID(signature: 0x5341_5949, id: id), GetApplicationEventTarget(), alone ? OptionBits(kEventHotKeyExclusive) : 0, &ref)
        if r != noErr { log("hot key \(id) is taken by another app (\(r))") }
        refs[id] = ref
        return r == noErr
    }

    func off(_ id: UInt32) {
        if let r = refs.removeValue(forKey: id) { UnregisterEventHotKey(r) }
        acts[id] = nil
    }
}

/// A talk that is about to end by itself, and in how many seconds.
enum Ending: Equatable {
    case quiet(Int), long(Int)
    static let most = 600.0
    static func of(quiet: Double, talked: Double) -> Ending? {
        if quiet > 60 { return .quiet(0) }
        if talked > most - 30, talked < most { return .long(Int((most - talked).rounded(.up))) }
        return quiet > 40 ? .quiet(max(1, Int((60 - quiet).rounded(.up)))) : nil
    }
}
