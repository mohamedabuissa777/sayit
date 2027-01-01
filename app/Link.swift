// Linking the AI. Sayit starts the maker's own installer and the maker's own sign-in, and nothing else.
// The person signs in with the maker, in their own browser. Sayit sees no password and no token, and reads no login of any app or browser.
import AppKit

final class Link: ObservableObject {
    enum Stage: Equatable { case idle, getting, signing, failed(String) }
    static let shared = Link()
    @Published private(set) var stage: [Brain: Stage] = [:]
    private var running: [Brain: Process] = [:]
    private let q = DispatchQueue(label: "sayit.link", qos: .userInitiated, attributes: .concurrent)
    /// Called on the main thread when a try is over, good or not.
    var done: (Brain) -> Void = { _ in }

    /// The makers' own lines, from their own pages.
    static func install(_ b: Brain) -> String { b == .claude ? "curl -fsSL https://claude.ai/install.sh | bash" : "curl -fsSL https://chatgpt.com/codex/install.sh | sh" }
    static func signIn(_ b: Brain) -> [String] { b == .claude ? ["auth", "login"] : ["login"] }
    /// All of it as one line, for who would rather do it in Terminal. With the whole path: the copy inside a desktop app is not on the PATH.
    static func line(_ b: Brain, program: String? = nil) -> String {
        if let p = program ?? Brain.found(b)?.path { return "\"\(p)\" \(signIn(b).joined(separator: " "))" }
        return "\(install(b)) && ~/.local/bin/\(b == .claude ? "claude" : "codex") \(signIn(b).joined(separator: " "))"
    }

    func at(_ b: Brain) -> Stage { stage[b] ?? .idle }
    var busy: Bool { stage.values.contains { $0 == .getting || $0 == .signing } }

    /// Gets the program when it is missing, then opens the sign-in in the browser and waits for it.
    func start(_ b: Brain) {
        stop(b)
        set(b, Brain.found(b) == nil ? .getting : .signing)
        q.async { [self] in
            let h = NSHomeDirectory()
            if Brain.found(b) == nil {
                log("getting \(b.tool) with \(b.maker)'s own installer")
                let r = Brain.run("/bin/bash", ["-c", Self.install(b)], within: 900, env: ["HOME": h, "USER": NSUserName(), "LANG": "en_US.UTF-8", "PATH": "\(h)/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"])
                Brain.forget()
                guard Brain.found(b) != nil else {
                    log("the installer of \(b.tool) ended with \(r.map { "\($0.code)" } ?? "no answer")")
                    return end(b, .failed("\(b.tool) could not be installed. Check your internet and try again"))
                }
            }
            guard let program = Brain.found(b)?.path else { return end(b, .idle) }
            if b.signedIn == true { return end(b, .idle) }
            set(b, .signing)
            let p = Process(), keep = Pipe()
            p.executableURL = URL(fileURLWithPath: program)
            p.arguments = Self.signIn(b)
            p.environment = Brain.surroundings(for: program)
            p.standardInput = keep   // stays open and silent: the program waits for the browser, not for typing
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            guard (try? p.run()) != nil else { return end(b, .failed("The sign-in of \(b.tool) did not start")) }
            DispatchQueue.main.sync { self.running[b] = p }
            log("sign-in of \(b.tool) started, the browser has it")
            let late = DispatchWorkItem { if p.isRunning { p.terminate() } }
            DispatchQueue.global().asyncAfter(deadline: .now() + 600, execute: late)
            p.waitUntilExit()
            late.cancel()
            let mine = DispatchQueue.main.sync { () -> Bool in
                guard self.running[b] === p else { return false }   // a newer try took over
                self.running[b] = nil
                return true
            }
            guard mine else { return }
            let ok = p.terminationStatus == 0 && b.signedIn == true
            log("sign-in of \(b.tool): \(ok ? "done" : "not finished (\(p.terminationStatus))")")
            end(b, ok ? .idle : .failed("The sign-in was not finished. Try again, it takes one click in your browser"))
        }
    }

    func stop(_ b: Brain) {
        if let p = running[b], p.isRunning {
            p.terminate()
            // It must not go on waiting for a browser after we are gone: it would keep its port, and the next try would find it taken.
            let id = p.processIdentifier
            for _ in 0..<20 where p.isRunning { usleep(50_000) }
            if p.isRunning { kill(id, SIGKILL) }
        }
        running[b] = nil
        stage[b] = .idle
    }
    func stopAll() { for b in Brain.allCases { stop(b) } }

    /// For the pictures of the setup.
    func show(_ b: Brain, _ s: Stage) { stage[b] = s }

    private func set(_ b: Brain, _ s: Stage) { if Thread.isMainThread { stage[b] = s } else { DispatchQueue.main.async { self.stage[b] = s } } }
    private func end(_ b: Brain, _ s: Stage) { DispatchQueue.main.async { self.stage[b] = s; self.done(b) } }
}
