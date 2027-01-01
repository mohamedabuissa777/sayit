// A song or a video that plays stops while they talk, and goes on when they are done.
import Foundation

/// It touches only what was really playing, and starts again only what it stopped itself.
/// A "play" sent without looking once woke a video they had stopped long before.
final class Hush {
    struct Now: Equatable { let playing: Bool, app: String }
    private let look: () -> Now?      // nil: macOS does not say, then nothing is touched
    private let send: (Bool) -> Void  // true plays, false pauses
    private let q = DispatchQueue(label: "sayit.hush", qos: .userInitiated)
    private var stopped: String?      // the app that waits for them
    private var went = Date.distantPast
    private let step: Double

    init(look: @escaping () -> Now? = Hush.macLook, send: @escaping (Bool) -> Void = Hush.macSend, step: Double = 0.1) {
        self.look = look
        self.send = send
        self.step = step
    }

    /// Their keys went down.
    func begin() {
        q.async { [self] in
            guard stopped == nil else { return }
            var now = look()
            // They talk again at once: what just got its "play" may need a blink to say so.
            for _ in 0..<5 where now?.playing == false && Date().timeIntervalSince(went) < 1 {
                Thread.sleep(forTimeInterval: step)
                now = look()
            }
            guard let now, now.playing else { return }
            send(false)
            stopped = now.app
            log("paused \(now.app)")
        }
    }

    /// They are done, or it was no talk after all.
    func end() {
        q.async { [self] in
            guard let app = stopped else { return }
            stopped = nil
            // They started something else meanwhile, or pressed play themself: then it is theirs.
            guard let now = look(), !now.playing, now.app == app else { return }
            send(true)
            went = Date()
            log("goes on: \(app)")
        }
    }
    /// Waits until it is done. For closing the app, and for the checks.
    func settle() { q.sync {} }

    // MARK: macOS

    /// Since macOS 15.4 only Apple's own programs may ask what is playing. `osascript` is one, it answers in 0.05 s and needs no permission.
    static func macLook() -> Now? {
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-l", "JavaScript", "-e", """
            ObjC.import("Foundation");
            $.NSBundle.bundleWithPath("/System/Library/PrivateFrameworks/MediaRemote.framework/").load;
            const r = $.NSClassFromString("MRNowPlayingRequest");
            const a = r.localNowPlayingPlayerPath;
            (r.localIsPlaying ? "yes " : "no ") + ObjC.unwrap(a.client.bundleIdentifier);
            """]
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        let late = DispatchWorkItem { if p.isRunning { p.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + 1.5, execute: late)
        let said = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        late.cancel()
        return read(said)
    }
    static func read(_ s: String) -> Now? {
        let w = s.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ").map(String.init)
        guard w.count == 2, w[0] == "yes" || w[0] == "no", w[1] != "undefined", w[1] != "null" else { return nil }
        return Now(playing: w[0] == "yes", app: w[1])
    }

    private static let command: (@convention(c) (UInt32, CFDictionary?) -> Bool)? = {
        guard let h = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW),
            let f = dlsym(h, "MRMediaRemoteSendCommand") else { return nil }
        return unsafeBitCast(f, to: (@convention(c) (UInt32, CFDictionary?) -> Bool).self)
    }()
    static func macSend(_ play: Bool) { _ = command?(play ? 0 : 1, nil) }
}
