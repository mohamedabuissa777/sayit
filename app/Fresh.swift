// New versions. Once a day Sayit asks GitHub which version is the newest. The question carries nothing about the person, and one switch in Settings ends it.
// Only the app from the releases page does this. Who builds Sayit alone updates it alone.
import AppKit

enum Version {
    static var mine: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }
    static func newer(_ a: String, than b: String) -> Bool { a.compare(b, options: .numeric) == .orderedDescending }
    /// GitHub sends ".../releases/latest" on to ".../releases/tag/v4.2". Anything that is not a plain number is no version.
    static func inside(_ u: URL?) -> String? {
        guard let u, u.pathComponents.dropLast().last == "tag" else { return nil }
        let v = u.lastPathComponent.hasPrefix("v") ? String(u.lastPathComponent.dropFirst()) : u.lastPathComponent
        return v.range(of: #"^\d{1,4}(\.\d{1,4}){0,3}$"#, options: .regularExpression) == nil ? nil : v
    }
}

final class Fresh: ObservableObject {
    enum State: Equatable { case quiet, looking, newest, new(String), getting(String), failed(String) }
    static let shared = Fresh()

    /// The page of the newest release. build.sh writes it into the released app only.
    static let page = (Bundle.main.infoDictionary?["SayitReleases"] as? String).flatMap(URL.init)
    @Published private(set) var state = State.quiet
    @Published var daily: Bool { didSet { UserDefaults.standard.set(!daily, forKey: "noLook") } }
    /// A new one was found by the daily look. Told once for each version.
    var found: (String) -> Void = { _ in }
    private var timer: Timer?

    init() { daily = !UserDefaults.standard.bool(forKey: "noLook") }

    /// What this copy was the last time it ran, when that was an older one.
    static func cameFrom(_ u: UserDefaults = .standard, now: String = Version.mine) -> String? {
        let was = u.string(forKey: "ran")
        u.set(now, forKey: "ran")
        return was.flatMap { Version.newer(now, than: $0) ? $0 : nil }
    }
    static func due(_ last: Date?, now: Date = Date()) -> Bool { last.map { now.timeIntervalSince($0) >= 24 * 3600 || $0 > now } ?? true }

    func start() {
        guard Self.page != nil, timer == nil else { return }
        let t = Timer(timeInterval: 1800, repeats: true) { [weak self] _ in self?.sometimes() }
        t.tolerance = 600
        RunLoop.main.add(t, forMode: .common); timer = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in self?.sometimes() }
    }
    private func sometimes() {
        let u = UserDefaults.standard
        guard daily, Self.due(u.object(forKey: "looked") as? Date) else { return }
        look { [weak self] in
            guard let self, case .new(let v) = self.state, u.string(forKey: "told") != v else { return }
            u.set(v, forKey: "told")
            self.found(v)
        }
    }

    func look(_ then: @escaping () -> Void = {}) {
        if case .getting = state { return }
        guard let page = Self.page, state != .looking else { return }
        let before = state
        state = .looking
        var r = URLRequest(url: page, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        r.httpMethod = "HEAD"
        r.setValue("Sayit", forHTTPHeaderField: "User-Agent")
        URLSession(configuration: .ephemeral).dataTask(with: r) { _, a, e in
            let v = (a as? HTTPURLResponse).flatMap { $0.statusCode == 200 ? Version.inside($0.url) : nil }
            DispatchQueue.main.async {
                if let v {
                    UserDefaults.standard.set(Date(), forKey: "looked")
                    self.state = Version.newer(v, than: Version.mine) ? .new(v) : .newest
                } else {
                    log("new versions: no answer \(e.map { ($0 as NSError).code.description } ?? "")")
                    if case .new = before { self.state = before } else { self.state = .failed("GitHub did not answer. Try again later") }
                }
                then()
            }
        }.resume()
    }

    /// The same script as the line on the page. It gets and checks the new app first. Only then this one closes and the new one opens.
    func get() {
        guard case .new(let v) = state, let page = Self.page, let script = asset("install.sh") else { return }
        let here = Bundle.main.bundleURL.deletingLastPathComponent().path
        guard FileManager.default.isWritableFile(atPath: here) else { state = .failed("Sayit may not change the folder it is in"); return }
        state = .getting(v)
        log("getting version \(v)")
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process(), out = Pipe()
            p.executableURL = URL(fileURLWithPath: "/bin/bash")
            p.arguments = ["-c", (try? String(contentsOf: script, encoding: .utf8)) ?? "exit 1"]  // as text: the file goes away with the old app
            p.environment = ["HOME": NSHomeDirectory(), "PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "SAYIT_APPS": here, "SAYIT_FROM": page.absoluteString + "/download"]
            p.standardOutput = FileHandle.nullDevice
            p.standardError = out
            var why = "The update did not start"
            if (try? p.run()) != nil {
                let said = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                p.waitUntilExit()
                why = said.split(separator: "\n").last { $0.hasPrefix("Stopped: ") }.map { String($0.dropFirst(9)) } ?? "The update did not finish"
            }
            DispatchQueue.main.async { log("update: \(why)"); self.state = .failed(why) }  // still here, so it did not work
        }
    }

    var line: String {
        switch state {
        case .quiet: "You have \(Version.mine). Once a day it asks GitHub for a newer one, nothing about you goes along"
        case .looking: "Asking GitHub…"
        case .newest: "You have the newest one, \(Version.mine)"
        case .new(let v): "\(v) is there, you have \(Version.mine). Your words and your history stay"
        case .getting(let v): "Getting \(v). Sayit closes and opens again by itself"
        case .failed(let s): s
        }
    }
}
