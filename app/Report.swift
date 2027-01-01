// What Sayit sees on this Mac, as a few lines somebody can send when they are stuck. No words they said, no names, no file of theirs: only what is here and what is allowed.
import AppKit
import AVFoundation

enum Report {
    private static func short(_ p: String) -> String { p.replacingOccurrences(of: NSHomeDirectory(), with: "~") }

    static func ai(_ b: Brain, ask: Bool) -> String {
        guard let f = Brain.found(b) else { return "\(b.name): \(b.tool) not found. \(b.name) desktop app: \(b.app == nil ? "no" : "yes")" }
        let version = Brain.run(f.path, ["--version"], within: 8)?.said.split(separator: "\n").first.map(String.init) ?? "?"
        let signed = b.signedIn == true
        var l = "\(b.name): \(b.tool) \(version), found as \(f.from.rawValue) at \(short(f.path)). Signed in: \(signed ? "yes" : "no")"
        if signed && ask { l += ". Answers: " + (b.refuses().map { "no, it said “\($0.replacingOccurrences(of: "\n", with: " ").prefix(160))”" } ?? "yes") }
        return l
    }

    /// `ask`: also one real word from each AI that is signed in. It takes a few seconds and a crumb of their plan.
    static func make(ask: Bool = false, step: String? = nil) -> String {
        let info = Bundle.main.infoDictionary ?? [:], os = ProcessInfo.processInfo.operatingSystemVersion
        var size = 0, chip = [CChar](repeating: 0, count: 128)
        sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
        sysctlbyname("machdep.cpu.brand_string", &chip, &size, nil, 0)
        let mic: String = { switch AVCaptureDevice.authorizationStatus(for: .audio) { case .authorized: "allowed"; case .notDetermined: "not asked yet"; default: "refused" } }()
        let fm = FileManager.default
        let ear = [("Python", "ear/bin/python"), ("speech model", "models/cohere-2-4bit/model.safetensors"), ("voice filter", "models/voxlock/enroll.onnx")].map { "\($0.0) \(fm.fileExists(atPath: place($0.1).path) ? "yes" : "no")" }
        var l = ["Sayit \(info["CFBundleShortVersionString"] as? String ?? "?") (\(info["SayitReleases"] == nil ? "own build" : "release"), \(info["CFBundleIdentifier"] as? String ?? "?")) on macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion), \(String(cString: chip)), \(ProcessInfo.processInfo.physicalMemory / 1_073_741_824) GB",
                 "It lies in \(short(Bundle.main.bundlePath))"]
        l += Brain.allCases.map { ai($0, ask: ask) }
        l.append("Microphone: \(mic). Accessibility: \(Access.on ? "on" : "off")")
        l.append("Hearing: " + ear.joined(separator: ", "))
        l.append("Setup: \(UserDefaults.standard.bool(forKey: "firstDone") ? "done" : "at step \(step ?? "\(UserDefaults.standard.integer(forKey: "firstStep") + 1) of 6")"). Writes with \(UserDefaults.standard.string(forKey: "brain") ?? "nothing yet")")
        let tail = text("log.txt").split(separator: "\n").suffix(14)
        if !tail.isEmpty { l.append("Last lines of its log (times and errors, never words):"); l += tail.map { "  \($0)" } }
        return l.joined(separator: "\n")
    }
}
