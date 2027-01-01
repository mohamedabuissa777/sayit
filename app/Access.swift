// The Accessibility permission: Sayit needs it to notice the talk key and to put the text where the cursor is.
// macOS shows its own question only once for an app. After that the button has to open the right page itself, or it looks dead.
import AppKit
import ApplicationServices

enum Access {
    static var on: Bool { AXIsProcessTrusted() }

    /// macOS's own question about Accessibility is on the screen right now.
    static var asking: Bool {
        let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        // Every program has a thin strip for the menu bar. The question itself is taller.
        return all.contains { ($0[kCGWindowOwnerName as String] as? String) == "universalAccessAuthWarn" && (($0[kCGWindowBounds as String] as? [String: Any])?["Height"] as? Double ?? 0) > 60 }
    }
    static func openSettings() {
        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") { NSWorkspace.shared.open(u) }
    }

    /// One press always leads somewhere. macOS shows its own question only until somebody answered it once, and it needs about a second to come (measured: 0.8 to 1.1 s).
    /// So it is given two seconds. When it does not come, the page of System Settings opens, with Sayit in its list.
    /// `then` says whether the Mac's own question came.
    static func ask(then: @escaping (Bool) -> Void = { _ in }) {
        guard !on else { return then(false) }
        AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)  // this also puts Sayit into the list
        let t = Date()
        Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { timer in
            let came = asking
            guard came || on || Date().timeIntervalSince(t) > 2 else { return }
            timer.invalidate()
            if !came && !on { openSettings() }
            log("accessibility asked: \(on ? "it is on" : came ? "the Mac's own question came" : "System Settings opened")")
            then(came)
        }
    }

    /// Takes Sayit's own line out of the list, so macOS starts from the beginning. For a switch that is on and still does not count:
    /// that happens when an older Sayit with another signature stood in the list.
    static func startOver(then: @escaping (Bool) -> Void = { _ in }) {
        guard let id = Bundle.main.bundleIdentifier else { return then(false) }
        DispatchQueue.global(qos: .userInitiated).async {
            let r = Brain.run("/usr/bin/tccutil", ["reset", "Accessibility", id], within: 10, env: ["PATH": "/usr/bin:/bin"])
            log("accessibility started over: \(r.map { "\($0.code)" } ?? "no answer")")
            DispatchQueue.main.async { ask(then: then) }
        }
    }
}
