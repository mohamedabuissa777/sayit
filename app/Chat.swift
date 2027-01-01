// The AI that writes. Each one is the maker's own program, signed in by the person: Sayit never sees a password or a token.
import Foundation

/// One conversation with it. It starts when their keys go down, so it is ready when they stop talking.
protocol Chat {
    /// `live` gets the answer piece by piece while it is written.
    func ask(_ s: String, live: ((String) -> Void)?) throws -> String
    func stop()
}
extension Chat { func ask(_ s: String) throws -> String { try ask(s, live: nil) } }

enum Brain: String, CaseIterable {
    case claude, chatgpt
    var name: String { self == .claude ? "Claude" : "ChatGPT" }

    /// The maker's own program that Sayit talks to, and who makes it.
    var tool: String { self == .claude ? "Claude Code" : "Codex" }
    var maker: String { self == .claude ? "Anthropic" : "OpenAI" }

    /// How the program came to this Mac: installed for the Terminal, inside the maker's desktop app, inside an editor, or only their shell knows.
    enum From: String { case terminal, app, editor, shell }
    struct Found: Equatable { let path: String, from: From }

    var program: String? { Self.found(self)?.path }
    var inApp: Bool { Self.found(self)?.from == .app }

    /// The desktop app of the same maker, when the person has it.
    var app: URL? {
        for d in ["/Applications", "\(NSHomeDirectory())/Applications"] {
            for n in self == .claude ? ["Claude"] : ["ChatGPT", "Codex"] where FileManager.default.fileExists(atPath: "\(d)/\(n).app") { return URL(fileURLWithPath: "\(d)/\(n).app") }
        }
        return nil
    }

    // MARK: finding it

    private static var known: [Brain: (found: Found?, at: Date)] = [:], asked: [Brain: Date] = [:]
    private static let gate = NSLock()
    /// Found once, it is remembered while it is still there. "Not here" is looked up again every time in the files. Their shell is asked once in a run: it runs their whole profile, and that is not ours to repeat.
    static func found(_ b: Brain) -> Found? {
        gate.lock(); let k = known[b], last = asked[b]; gate.unlock()
        if let f = k?.found, runs(f.path) { return f }
        var f = places(b).first { works($0.path) }
        if f == nil, last == nil {
            gate.lock(); asked[b] = Date(); gate.unlock()
            f = shell(b)
        }
        gate.lock(); known[b] = (f, Date()); gate.unlock()
        if f != k?.found, let f { log("\(b.tool) found: \(f.from.rawValue), \(f.path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))") }
        return f
    }
    /// After an install, so nothing old is believed.
    static func forget() { gate.lock(); known = [:]; asked = [:]; gate.unlock() }

    private static func runs(_ p: String) -> Bool {
        var dir: ObjCBool = false
        return FileManager.default.fileExists(atPath: p, isDirectory: &dir) && !dir.boolValue && FileManager.default.isExecutableFile(atPath: p)
    }
    private static func kids(_ d: String) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: d)) ?? []).sorted { $0.compare($1, options: .numeric) == .orderedDescending }.map { "\(d)/\($0)" }
    }
    private static func changed(_ p: String) -> Date { ((try? FileManager.default.attributesOfItem(atPath: p))?[.modificationDate] as? Date) ?? .distantPast }
    /// A program by its name under a folder, a few levels deep at most.
    private static func under(_ d: String, _ name: String, deep: Int, seen: inout Int) -> [String] {
        guard deep > 0, seen < 4000 else { return [] }
        var hits: [String] = []
        for k in kids(d) {
            seen += 1
            var dir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: k, isDirectory: &dir) else { continue }
            if dir.boolValue { if !k.hasSuffix(".asar.unpacked/node_modules") && !k.hasSuffix("/node_modules") { hits += under(k, name, deep: deep - 1, seen: &seen) } }
            else if (k as NSString).lastPathComponent == name, runs(k) { hits.append(k) }
        }
        return hits
    }

    /// Every place where it can be, the best first. Only looks at files: `root` and `home` let the checks give it a pretend Mac.
    static func places(_ b: Brain, home h: String = NSHomeDirectory(), root: String = "") -> [Found] {
        let n = b == .claude ? "claude" : "codex"
        // 1. Installed for the Terminal: the maker's installer, Homebrew, npm with any of the usual Node managers.
        var bins = ["\(h)/.local/bin", "\(root)/opt/homebrew/bin", "\(root)/usr/local/bin", "\(h)/.npm-global/bin", "\(h)/.bun/bin", "\(h)/.volta/bin", "\(h)/Library/pnpm", "\(h)/.local/share/pnpm",
                    "\(h)/.yarn/bin", "\(h)/.asdf/shims", "\(h)/.local/share/mise/shims", "\(h)/.nodenv/shims", "\(h)/n/bin"]
        bins += kids("\(h)/.nvm/versions/node").map { "\($0)/bin" }
        bins += ["\(h)/.local/share/fnm/node-versions", "\(h)/Library/Application Support/fnm/node-versions", "\(h)/.fnm/node-versions"].flatMap(kids).map { "\($0)/installation/bin" }
        var all = (bins.map { "\($0)/\(n)" } + (b == .claude ? ["\(h)/.claude/local/claude"] : [])).filter(runs).map { Found(path: $0, from: .terminal) }

        // 2. The maker's desktop app carries its own copy.
        var inApps: [String] = []
        if b == .claude {
            // Beside the app's data. Until December 2026 in claude-code/<version>[/<id>], since then in claude-code-fixed/<a or b>. The one written last is the one the app uses.
            let end = "claude.app/Contents/MacOS/claude"
            for d in kids("\(h)/Library/Application Support/Claude") where (d as NSString).lastPathComponent.hasPrefix("claude-code") {
                for a in kids(d) { inApps.append("\(a)/\(end)"); for x in kids(a) { inApps.append("\(x)/\(end)") } }
            }
            inApps = inApps.filter(runs).sorted { changed($0) > changed($1) }
        } else {
            for d in ["\(root)/Applications", "\(h)/Applications"] {
                for a in ["ChatGPT", "Codex"] {
                    let r = "\(d)/\(a).app/Contents/Resources"
                    var seen = 0
                    inApps += ["codex-cli/bin/codex", "codex-cli/CodexCLI.app/Contents/MacOS/codex", "codex", "bin/codex"].map { "\(r)/\($0)" }.filter(runs) + under(r, "codex", deep: 4, seen: &seen)
                }
            }
        }
        all += inApps.map { Found(path: $0, from: .app) }

        // 3. An editor's add-on brings one too.
        let mine = b == .claude ? "anthropic.claude-code" : "openai.chatgpt"
        for e in [".vscode", ".vscode-insiders", ".cursor", ".windsurf", ".antigravity", ".vscode-oss", ".kiro", ".trae"] {
            for x in kids("\(h)/\(e)/extensions") where (x as NSString).lastPathComponent.lowercased().hasPrefix(mine) {
                var seen = 0
                let hits = b == .claude ? ["\(x)/resources/native-binary/claude"].filter(runs) : under(x, "codex", deep: 4, seen: &seen).sorted { $0.contains("arm64") || $0.contains("aarch64") ? !($1.contains("arm64") || $1.contains("aarch64")) : false }
                all += hits.map { Found(path: $0, from: .editor) }
            }
        }
        var once = Set<String>()
        return all.filter { once.insert($0.path).inserted }
    }

    private static var proven: [String: Date] = [:]
    /// It is really a program that starts. A leftover link or a half download is passed over.
    static func works(_ p: String) -> Bool {
        let stamp = changed(p)
        gate.lock(); let ok = proven[p] == stamp; gate.unlock()
        if ok { return true }
        guard let r = run(p, ["--version"], within: 8), r.code == 0 else { return false }
        gate.lock(); proven[p] = stamp; gate.unlock()
        return true
    }

    /// The last place to ask: their own shell. Node managers like nvm put a program on the PATH only there.
    static func shell(_ b: Brain) -> Found? {
        let mine = getpwuid(getuid()).flatMap { $0.pointee.pw_shell }.map { String(cString: $0) } ?? "/bin/zsh"
        let h = NSHomeDirectory()
        // Their own shell first. Then zsh and bash, because the line that sets the PATH may stand in the file of another shell than the one they use today.
        var tried = Set<String>()
        for sh in [mine, "/bin/zsh", "/bin/bash"] where ["zsh", "bash", "fish"].contains((sh as NSString).lastPathComponent) && tried.insert(sh).inserted {
            let c = closed(sh, ["-lic", "command -v \(b == .claude ? "claude" : "codex")"])
            guard let r = run(c.program, c.args, within: 5, env: ["HOME": h, "USER": NSUserName(), "TERM": "dumb", "PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]) else { continue }
            if let p = r.said.split(separator: "\n").map(String.init).last(where: { $0.hasPrefix("/") && runs($0) }), works(p) { return Found(path: p, from: .shell) }
        }
        return nil
    }

    // MARK: what the makers' programs may not look into

    /// Claude Code looks around when it starts: into the folders of the person's projects, wherever they are. When that is Downloads, Documents or the Desktop,
    /// the Mac asks "Sayit would like to access files in your Downloads folder", in Sayit's name, and people wonder what a dictation app wants there.
    /// It wants nothing there. So the programs that write are started with these places closed to them. They answer just the same (measured with both).
    static func shut(home h: String = NSHomeDirectory()) -> [String] {
        ["\(h)/Desktop", "\(h)/Documents", "\(h)/Downloads", "\(h)/Library/Mobile Documents", "\(h)/Library/CloudStorage", "/Volumes"]
    }
    private static let fence = "/usr/bin/sandbox-exec"
    /// The program and its words, with those places closed. As they are when the program itself lies in one of them, or when the Mac has no fence.
    static func closed(_ program: String, _ args: [String], home h: String = NSHomeDirectory(), fenced: Bool? = nil) -> (program: String, args: [String]) {
        let real = (program as NSString).resolvingSymlinksInPath
        guard fenced ?? FileManager.default.isExecutableFile(atPath: fence), !shut(home: h).contains(where: { program.hasPrefix($0 + "/") || real.hasPrefix($0 + "/") }) else { return (program, args) }
        let places = shut(home: h).map { "(subpath \"\($0.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\""))\")" }.joined(separator: " ")
        return (fence, ["-p", "(version 1)(allow default)(deny file-read* file-write* \(places))", program] + args)
    }

    /// Runs one of the makers' programs and waits for it, but not for ever.
    static func run(_ program: String, _ args: [String], within seconds: Double, env: [String: String]? = nil) -> (code: Int32, said: String)? {
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: program)
        p.arguments = args
        p.environment = env ?? surroundings(for: program)
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        p.standardInput = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        var late = false
        let stop = DispatchWorkItem { if p.isRunning { late = true; p.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + seconds, execute: stop)
        let said = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        stop.cancel()
        return late ? nil : (p.terminationStatus, said)
    }

    /// Is the person signed in? nil: the program is not on this Mac. It asks the program itself and reads no file of it.
    var signedIn: Bool? {
        guard let program else { return nil }
        guard let r = Self.run(program, self == .claude ? ["auth", "status"] : ["login", "status"], within: 12) else { log("\(tool) did not say if it is signed in"); return false }
        return r.code == 0
    }

    /// One real word from it, the only proof that it can write for this person. nil: it answered. Otherwise its own words about why not.
    func refuses() -> String? {
        let quiet = place("quiet")
        try? FileManager.default.createDirectory(at: quiet, withIntermediateDirectories: true)
        do {
            if self == .chatgpt { Writer.pickChatGPT() }
            let c: Chat = self == .claude ? try ClaudeChat(model: Writer.sonnet, system: "Answer with the one word: ok", effort: "low", cwd: quiet) : try ChatGPTChat(model: Writer.sol, system: "Answer with the one word: ok", effort: "low", cwd: quiet)
            defer { c.stop() }
            _ = try c.ask("ok?")
            return nil
        } catch { return error.localizedDescription }
    }

    /// What they are told when no English came.
    func sorry(_ why: String) -> String {
        let w = why.lowercased()
        func has(_ s: String...) -> Bool { s.contains { w.contains($0) } }
        let what = has("login", "log in", "logged", "authenticat", "unauthorized", "sign in", "401") ? "\(name) is signed out"
            : has("limit", "too many", "429", "quota", "credits") ? "\(name) is at its limit for now"
            : has("not on this mac") ? "\(name) is not on this Mac" : has("did not answer", "disconnected", "connection") ? "\(name) did not answer" : "No English this time"
        return what + ". Your Arabic is copied"
    }

    static func of(model: String) -> Brain { model.hasPrefix("gpt") ? .chatgpt : .claude }

    /// What the program may know of this Mac. Whoever signed in with a key or through a cloud keeps that. Only what a Claude Code or Codex around us left behind goes.
    private static let theirs = ["CLAUDE_CONFIG_DIR", "CLAUDE_CODE_OAUTH_TOKEN", "CLAUDE_CODE_USE_BEDROCK", "CLAUDE_CODE_USE_VERTEX", "CLAUDE_CODE_USE_FOUNDRY", "CODEX_HOME", "CODEX_API_KEY"]
    /// Its own folder comes first on the PATH: a program installed with npm needs the `node` that lies beside it.
    static func surroundings(for program: String? = nil) -> [String: String] {
        var env = ProcessInfo.processInfo.environment.filter { e in theirs.contains(e.key) || !(e.key.hasPrefix("CLAUDE") || e.key.hasPrefix("CODEX")) }
        let h = NSHomeDirectory()
        env["PATH"] = ((program.map { [($0 as NSString).deletingLastPathComponent, (($0 as NSString).resolvingSymlinksInPath as NSString).deletingLastPathComponent] } ?? []) + ["\(h)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"]).joined(separator: ":")
        return env
    }
}

/// `claude -p`, the way Anthropic ships it.
final class ClaudeChat: Chat {
    private let t: Talker

    init(model: String, system: String, effort: String, cwd: URL, live: Bool = false) throws {
        guard let claude = Brain.claude.program else { throw Trouble("Claude Code is not on this Mac") }
        let c = Brain.closed(claude,
            ["-p", "--model", model, "--effort", effort, "--setting-sources", "", "--strict-mcp-config",
             "--tools", "", "--no-session-persistence", "--system-prompt", system,
             "--input-format", "stream-json", "--output-format", "stream-json", "--verbose"] + (live ? ["--include-partial-messages"] : []))
        t = try Talker(c.program, c.args, cwd: cwd, env: Brain.surroundings(for: claude))
    }

    func ask(_ s: String, live: ((String) -> Void)?) throws -> String {
        try t.send(json(["type": "user", "message": ["role": "user", "content": s]]))
        while let l = t.line(within: 45) {
            let o = object(l)
            if let live, let d = (o["event"] as? [String: Any])?["delta"] as? [String: Any], let x = d["text"] as? String { live(x) }
            guard o["type"] as? String == "result" else { continue }
            if let u = o["usage"] as? [String: Any], ProcessInfo.processInfo.environment["SAYIT_TRACE"] != nil {
                log("trace: all \(o["duration_ms"] ?? 0) ms, api \(o["duration_api_ms"] ?? 0) ms, first word \(o["ttft_ms"] ?? "?") ms, out \(u["output_tokens"] ?? 0), new in \(u["input_tokens"] ?? 0), saved \(u["cache_creation_input_tokens"] ?? 0), reused \(u["cache_read_input_tokens"] ?? 0)")
            }
            let r = (o["result"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if o["is_error"] as? Bool == true { throw Trouble(r.isEmpty ? "Claude gave an error" : r) }
            return r
        }
        throw Trouble("Claude did not answer")
    }

    func stop() { t.stop() }
}

/// `codex app-server`, which OpenAI made for other apps. Everything it has for writing code is off: it only writes text here.
final class ChatGPTChat: Chat {
    private let t: Talker
    private let effort: String
    private var thread: String?
    private var n = 2

    /// All that would send more words along, or could touch the Mac. A third of the text it sent was about these.
    private static let off = ["apps", "plugins", "remote_plugin", "multi_agent", "shell_tool", "unified_exec", "image_generation", "view_image", "tool_suggest", "hooks", "memories", "goals",
                              "sleep_tool", "browser_use", "computer_use", "in_app_browser", "shell_snapshot", "skill_mcp_dependency_install", "workspace_dependencies", "code_mode_host"]

    init(model: String, system: String, effort: String, cwd: URL) throws {
        guard let codex = Brain.chatgpt.program else { throw Trouble("Codex, the program for ChatGPT, is not on this Mac") }
        self.effort = effort
        let c = Brain.closed(codex, ["app-server", "--forced-login-method", "chatgpt"] + Self.off.flatMap { ["--disable", $0] })
        t = try Talker(c.program, c.args, cwd: cwd, env: Brain.surroundings(for: codex))
        // All three at once: the answers wait in the pipe until they have finished talking.
        try send(1, "initialize", ["clientInfo": ["name": "sayit", "title": "Sayit", "version": "1"]])
        try t.send(json(["method": "initialized", "params": [String: Any]()]))
        var start: [String: Any] = [
            "model": model, "baseInstructions": system, "developerInstructions": "", "ephemeral": true, "approvalPolicy": "never", "sandbox": "read-only", "cwd": cwd.path,
            "config": ["web_search": "disabled", "project_doc_max_bytes": 0, "include_environment_context": false, "include_apps_instructions": false,
                       "include_permissions_instructions": false, "skills": ["include_instructions": false]] as [String: Any],
        ]
        // OpenAI's fast lane costs more of the plan and gave nothing here: 1.65 s against 1.73, the same 16 sentences.
        if let tier = ProcessInfo.processInfo.environment["SAYIT_TIER"] { start["serviceTier"] = tier }
        try send(2, "thread/start", start)
    }

    private func send(_ id: Int, _ method: String, _ params: [String: Any]) throws { try t.send(json(["id": id, "method": method, "params": params])) }

    func ask(_ s: String, live: ((String) -> Void)?) throws -> String {
        while thread == nil {
            guard let l = t.line(within: 20) else { throw Trouble("ChatGPT did not start") }
            let o = object(l)
            guard o["id"] as? Int != nil, o["method"] == nil else { continue }
            if let e = o["error"] as? [String: Any] { throw Trouble("ChatGPT: \(e["message"] as? String ?? "it did not start")") }
            if o["id"] as? Int == 2 { thread = ((o["result"] as? [String: Any])?["thread"] as? [String: Any])?["id"] as? String }
        }
        n += 1
        try send(n, "turn/start", ["threadId": thread!, "effort": effort, "input": [["type": "text", "text": s]]])
        var said = ""
        while let l = t.line(within: 45) {
            let o = object(l), p = o["params"] as? [String: Any] ?? [:]
            if o["id"] as? Int == n, let e = o["error"] as? [String: Any] { throw Trouble("ChatGPT: \(e["message"] as? String ?? "error")") }
            switch o["method"] as? String {
            case "item/agentMessage/delta": if let live, let x = p["delta"] as? String { live(x) }
            case "item/completed":
                if let i = p["item"] as? [String: Any], i["type"] as? String == "agentMessage", i["phase"] as? String != "commentary" { said = i["text"] as? String ?? said }
            case "thread/tokenUsage/updated":
                if ProcessInfo.processInfo.environment["SAYIT_TRACE"] != nil, let u = (p["tokenUsage"] as? [String: Any])?["last"] as? [String: Any] {
                    log("trace: in \(u["inputTokens"] ?? 0), reused \(u["cachedInputTokens"] ?? 0), out \(u["outputTokens"] ?? 0), thinking \(u["reasoningOutputTokens"] ?? 0)")
                }
            case "error":
                let e = p["error"] as? [String: Any]
                if p["willRetry"] as? Bool == true { log("ChatGPT: \(e?["additionalDetails"] as? String ?? e?["message"] as? String ?? "a problem"), it tries again") }
            case "turn/completed":
                let turn = p["turn"] as? [String: Any]
                if let e = turn?["error"] as? [String: Any] { throw Trouble("ChatGPT: \(e["message"] as? String ?? "error")") }
                return said.trimmingCharacters(in: .whitespacesAndNewlines)
            default: break
            }
        }
        throw Trouble("ChatGPT did not answer")
    }

    func stop() { t.stop() }
}

extension ChatGPTChat {
    /// The models this account may use, as Codex itself lists them. A free account has fewer.
    static func models() -> [String] {
        guard let codex = Brain.chatgpt.program else { return [] }
        let quiet = place("quiet")
        try? FileManager.default.createDirectory(at: quiet, withIntermediateDirectories: true)
        let c = Brain.closed(codex, ["app-server", "--forced-login-method", "chatgpt"])
        guard let t = try? Talker(c.program, c.args, cwd: quiet, env: Brain.surroundings(for: codex)) else { return [] }
        defer { t.stop() }
        try? t.send(json(["id": 1, "method": "initialize", "params": ["clientInfo": ["name": "sayit", "title": "Sayit", "version": "1"]]]))
        try? t.send(json(["method": "initialized", "params": [String: Any]()]))
        try? t.send(json(["id": 2, "method": "model/list", "params": [String: Any]()]))
        while let l = t.line(within: 15) {
            let o = object(l)
            guard o["id"] as? Int == 2 else { continue }
            let r = o["result"] as? [String: Any]
            return ((r?["data"] ?? r?["models"]) as? [[String: Any]] ?? []).compactMap { ($0["id"] ?? $0["model"]) as? String }
        }
        return []
    }
    /// Sol understands best. Where the account has no Sol, the newest Luna, and after that whatever it has.
    static func best(of all: [String]) -> String? {
        func newest(_ kind: String) -> String? { all.filter { $0.hasSuffix("-\(kind)") }.sorted { $0.compare($1, options: .numeric) == .orderedDescending }.first }
        return all.contains("gpt-6.2-sol") ? "gpt-6.2-sol" : newest("sol") ?? newest("luna") ?? all.first
    }
}
