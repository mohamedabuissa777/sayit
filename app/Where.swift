// Who will read the text: an AI, people in a chat, an email, a document, a public post.
import AppKit

struct Reader: Equatable {
    var kind = "other"
    var name = ""  // the app, and in a browser the site's address. Never the page, its title or its text.

    private static let apps: [String: [String]] = [
        "ai": ["claude", "chatgpt", "codex", "cursor", "grok build", "gemini", "warp", "terminal", "iterm2", "ghostty", "otto", "orca",
               "visual studio code", "code", "xcode", "zed", "windsurf", "antigravity", "claude code"],
        "chat": ["slack", "whatsapp", "telegram", "messages", "discord", "microsoft teams", "messenger", "zoom.us"],
        "mail": ["mail", "microsoft outlook", "spark", "superhuman", "gmail"],
        "doc": ["notion", "pages", "microsoft word", "notes", "obsidian", "google docs", "linear", "textedit"],
        "post": ["linkedin", "x"],
    ]
    private static let sites: [(String, String)] = [
        ("claude.ai", "ai"), ("chatgpt.com", "ai"), ("gemini.google.com", "ai"), ("aistudio.google.com", "ai"), ("grok.com", "ai"),
        ("perplexity.ai", "ai"), ("notebooklm.google.com", "ai"), ("lovable.dev", "ai"), ("v0.app", "ai"), ("cursor.com", "ai"), ("manus.im", "ai"),
        ("slack.com", "chat"), ("web.whatsapp.com", "chat"), ("web.telegram.org", "chat"), ("discord.com", "chat"), ("teams.microsoft.com", "chat"),
        ("messenger.com", "chat"), ("linkedin.com/messaging", "chat"), ("x.com/messages", "chat"), ("mail.google.com", "mail"), ("outlook.", "mail"),
        ("notion.so", "doc"), ("notion.site", "doc"), ("docs.google.com", "doc"), ("linear.app", "doc"), ("airtable.com", "doc"),
        ("linkedin.com", "post"), ("x.com", "post"), ("facebook.com", "post"), ("substack.com", "post"), ("reddit.com", "post"), ("skool.com", "post"),
    ]
    private static let titles: [(String, String)] = [
        ("claude", "ai"), ("chatgpt", "ai"), ("gemini", "ai"), ("grok", "ai"), ("slack", "chat"), ("whatsapp", "chat"), ("gmail", "mail"),
        ("linkedin", "post"), ("notion", "doc"),
    ]

    static func of(app: String, url: URL? = nil, title: String = "") -> Reader {
        if let k = apps.first(where: { $0.value.contains(app.lowercased()) })?.key { return Reader(kind: k, name: app) }
        if let url, let host = url.host?.replacingOccurrences(of: "www.", with: "") {
            let full = host + url.path
            let k = sites.first { s in s.0.contains("/") ? full.hasPrefix(s.0) : host == s.0 || host.hasSuffix("." + s.0) || (s.0.hasSuffix(".") && host.hasPrefix(s.0)) }
            return Reader(kind: k?.1 ?? "other", name: "\(host) in \(app)")
        }
        // No address: a known name in the window's title is enough. Only that name goes on.
        let low = title.lowercased()
        if let t = titles.first(where: { low.contains($0.0) }) { return Reader(kind: t.1, name: "\(t.0) in \(app)") }
        return Reader(kind: "other", name: app)
    }

    static func now(_ app: NSRunningApplication?) -> Reader {
        guard let app else { return Reader() }
        let name = app.localizedName ?? "unknown"
        let plain = of(app: name)
        if plain.kind != "other" { return plain }
        let e = AXUIElementCreateApplication(app.processIdentifier)
        func get(_ e: AXUIElement, _ k: String) -> CFTypeRef? {
            AXUIElementSetMessagingTimeout(e, 0.2)
            var v: CFTypeRef?
            return AXUIElementCopyAttributeValue(e, k as CFString, &v) == .success ? v : nil
        }
        func element(_ v: CFTypeRef?) -> AXUIElement? { v.flatMap { CFGetTypeID($0) == AXUIElementGetTypeID() ? ($0 as! AXUIElement) : nil } }
        let started = Date()
        // Up from the text box to the web page that holds it.
        var at = element(get(e, kAXFocusedUIElementAttribute))
        for _ in 0..<60 {
            guard let x = at, Date().timeIntervalSince(started) < 0.6 else { break }
            if get(x, kAXRoleAttribute) as? String == "AXWebArea", let u = get(x, "AXURL") as? URL, u.host != nil { return of(app: name, url: u) }
            at = element(get(x, kAXParentAttribute))
        }
        let w = element(get(e, kAXFocusedWindowAttribute))
        if let w, let d = get(w, "AXDocument") as? String, let u = URL(string: d), u.host != nil { return of(app: name, url: u) }
        return of(app: name, title: w.flatMap { get($0, kAXTitleAttribute) as? String } ?? "")
    }

    /// The lines of rules/styles.txt for this reader.
    var style: String {
        let all = text("rules/styles.txt").components(separatedBy: "\n[")
        let mine = all.first { $0.hasPrefix(kind + "]") || $0.hasPrefix("[" + kind + "]") }
        return mine.map { String($0[$0.index(after: $0.firstIndex(of: "]")!)...]).trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
    }
}
