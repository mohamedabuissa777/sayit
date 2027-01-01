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

    /// Where its program may be, by the way it was installed.
    var program: String? {
        let h = NSHomeDirectory(), n = self == .claude ? "claude" : "codex"
        return (["\(h)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "\(h)/.npm-global/bin", "\(h)/.bun/bin", "\(h)/.volta/bin"].map { "\($0)/\(n)" } + (self == .claude ? ["\(h)/.claude/local/claude"] : []))
            .first { FileManager.default.isExecutableFile(atPath: $0) } ?? Self.inside(self)
    }

    /// The desktop app of the same maker, when the person has it.
    var app: URL? {
        for d in ["/Applications", "\(NSHomeDirectory())/Applications"] {
            for n in self == .claude ? ["Claude"] : ["ChatGPT", "Codex"] where FileManager.default.fileExists(atPath: "\(d)/\(n).app") { return URL(fileURLWithPath: "\(d)/\(n).app") }
        }
        return nil
    }
    /// Both desktop apps carry the same program inside. Then nobody has to install anything.
    static func inside(_ b: Brain, app: URL? = nil, home: String = NSHomeDirectory()) -> String? {
        guard let app = app ?? b.app else { return nil }
        let fm = FileManager.default
        if b == .chatgpt { return ["codex-cli/bin/codex", "codex-cli/CodexCLI.app/Contents/MacOS/codex", "codex"].map { "\(app.path)/Contents/Resources/\($0)" }.first { fm.isExecutableFile(atPath: $0) } }
        // Claude keeps it beside its data, one folder for each version, the newest one counts.
        let root = "\(home)/Library/Application Support/Claude/claude-code", end = "claude.app/Contents/MacOS/claude"
        let versions = ((try? fm.contentsOfDirectory(atPath: root)) ?? []).filter { $0.first?.isNumber == true }.sorted { $0.compare($1, options: .numeric) == .orderedDescending }
        for v in versions {
            if fm.isExecutableFile(atPath: "\(root)/\(v)/\(end)") { return "\(root)/\(v)/\(end)" }
            for d in (try? fm.contentsOfDirectory(atPath: "\(root)/\(v)")) ?? [] where fm.isExecutableFile(atPath: "\(root)/\(v)/\(d)/\(end)") { return "\(root)/\(v)/\(d)/\(end)" }
        }
        return nil
    }
    var inApp: Bool { program.map { $0.contains(".app/") } ?? false }

    /// Is the person signed in? nil: the program is not on this Mac. It asks the program itself and reads no file of it.
    var signedIn: Bool? {
        guard let program else { return nil }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: program)
        p.arguments = self == .claude ? ["auth", "status"] : ["login", "status"]
        p.environment = Self.surroundings
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        p.standardInput = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        let late = DispatchWorkItem { if p.isRunning { p.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + 10, execute: late)
        p.waitUntilExit()
        late.cancel()
        return p.terminationStatus == 0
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
    static var surroundings: [String: String] {
        var env = ProcessInfo.processInfo.environment.filter { e in theirs.contains(e.key) || !(e.key.hasPrefix("CLAUDE") || e.key.hasPrefix("CODEX")) }
        env["PATH"] = "\(NSHomeDirectory())/.local/bin:/opt/homebrew/bin:/usr/bin:/bin"
        return env
    }
}

/// `claude -p`, the way Anthropic ships it.
final class ClaudeChat: Chat {
    private let t: Talker

    init(model: String, system: String, effort: String, cwd: URL, live: Bool = false) throws {
        guard let claude = Brain.claude.program else { throw Trouble("Claude Code is not on this Mac") }
        t = try Talker(
            claude,
            ["-p", "--model", model, "--effort", effort, "--setting-sources", "", "--strict-mcp-config",
             "--tools", "", "--no-session-persistence", "--system-prompt", system,
             "--input-format", "stream-json", "--output-format", "stream-json", "--verbose"] + (live ? ["--include-partial-messages"] : []),
            cwd: cwd, env: Brain.surroundings)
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
        t = try Talker(codex, ["app-server", "--forced-login-method", "chatgpt"] + Self.off.flatMap { ["--disable", $0] }, cwd: cwd, env: Brain.surroundings)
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
