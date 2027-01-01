"""Only his voice, in a loud place. VoxLock (Apache 2.0) knows his voice from one quiet recording, voice.wav.
It runs along while he talks, on two CPU threads, so there is nothing to wait for at the end.
In a quiet room it never starts. Learned on 29 Dec 2026 on his own recordings in made-up cafes:
- Its sound alone loses soft words, so the ear gets half of it and half of the real sound, turned down while he is quiet.
- After about 30 seconds it slowly forgets who he is and mutes him. In talks of 2 minutes that made things worse than
  doing nothing (36 words wrong in a hundred against 16). Started fresh every 15 seconds it is 13.
- The loudest voice is him, he is the one at the microphone. The gate never closes on it."""
import os, threading, time, wave
import numpy as np

QUIET = 28.0   # dB between their loud moments and the very softest. Their quiet recordings have 37 to 50, a cafe 13 to 24
OPEN = 25.0    # the gate opens for sound up to this far under their own loud level
NEAR = 6.0     # and always for sound this close to the loudest in the room
DOWN = 0.2     # how much is left of the others
FRESH, WARM = 15 * 16000, 3 * 16000   # VoxLock starts again this often, and listens this far back when it does
HOLD = 25      # and stays open 0.25 s on both sides, for soft first and last letters
F = 160        # one frame, 10 ms


def levels(a, n=F):
    a = a[: len(a) // n * n]
    return 10 * np.log10((a.reshape(-1, n) ** 2).mean(1) + 1e-10)


def loud_room(a):
    e = levels(a, 480)
    e = e[e > -85]  # a microphone that is still opening gives pure zeros
    return len(e) >= 50 and np.percentile(e, 90) - np.percentile(e, 2) < QUIET


def gate(raw, his):
    """raw and his are the whole talk so far. Gives the sound for the ear, or None when it is not them who talks."""
    n = min(len(raw), len(his)) // F * F
    if n < 50 * F:
        return None
    r, h = levels(raw[:n]), levels(his[:n])
    top = np.percentile(h, 95)
    if top < np.percentile(r, 95) - 6:  # the main voice here is somebody else's: change nothing
        return None
    on = (h > top - OPEN) | (r > np.percentile(r, 95) - NEAR)
    on = np.convolve(on, np.ones(2 * HOLD + 1), "same") > 1.5
    g = np.repeat(np.where(on, 1.0, DOWN), F)
    w = np.hanning(480)
    g = np.convolve(g, w / w.sum(), "same")
    out = (raw[:n] + his[:n]) * 0.5 * g
    return np.concatenate([out, raw[n:] * g[-1]]).astype(np.float32)


class Lock:
    """The model, in memory only while a loud talk needs it."""

    def __init__(self, folder, sample):
        self.folder, self.sample, self.m = folder, sample, None

    def known(self):
        return os.path.exists(self.sample) and os.path.exists(os.path.join(self.folder, "chunk_int8.onnx"))

    def stream(self):
        if self.m is None:
            import voxlock
            self.m = voxlock.VoxLock(model_dir=self.folder, threads=2)
        with wave.open(self.sample) as w:
            s = np.frombuffer(w.readframes(w.getnframes()), np.int16).astype(np.float32) / 32768
        return self.m.stream(s)

    def free(self):
        self.m = None

    def whole(self, a):
        """A finished recording."""
        c, out = Cleaner(self), []
        while c.at < len(a):
            out.append(c.step(a))
        return np.concatenate(out + [c.rest()])[: len(a)]


class Cleaner:
    """VoxLock over a talk of any length, started fresh so it does not drift. What comes out lines up with what went in."""

    def __init__(self, lock):
        self.s = lock.stream()
        self.at = self.skip = 0    # samples taken in, and samples of an old warm-up still to throw away
        self.next = FRESH

    def cut(self, y):
        k = min(self.skip, len(y))
        self.skip -= k
        return y[k:]

    def rest(self):
        return self.cut(self.s.flush())

    def step(self, raw, most=8000):
        """The next half second at most."""
        out = []
        if self.at >= self.next:
            out.append(self.rest())
            self.s.h, self.s.c = np.zeros_like(self.s.h), np.zeros_like(self.s.c)
            back = max(0, self.at - WARM)
            y = self.s.push(raw[back:self.at])
            self.skip = self.at - back - len(y)
            self.next = self.at + FRESH
        to = min(self.at + most, len(raw), self.next)
        out.append(self.cut(self.s.push(raw[self.at:to])))
        self.at = to
        return np.concatenate(out)


class Follow:
    """Reads the recording while it grows, and cleans it as soon as the room turns out to be loud."""

    def __init__(self, path, lock):
        self.path, self.lock, self.loud, self.over = path, lock, False, False
        self.raw, self.his, self.c = np.zeros(0, np.float32), np.zeros(0, np.float32), threading.Condition()
        self.error, self.slow, self.running = None, False, True
        threading.Thread(target=self.run, daemon=True).start()

    def run(self):
        try:
            s, rest, looked, fresh = None, b"", 0, time.time()
            with open(self.path, "rb") as f:
                while not self.over:
                    d = rest + f.read()
                    rest = d[len(d) // 2 * 2:]
                    d = d[: len(d) // 2 * 2]
                    if d:
                        fresh = time.time()
                        with self.c:
                            self.raw = np.concatenate([self.raw, np.frombuffer(d, np.int16).astype(np.float32) / 32768])
                            # Only a guess, to start the work early. part() decides, on the whole talk so far.
                            if not self.loud and len(self.raw) - looked >= 8000:
                                looked, self.loud = len(self.raw), len(self.raw) >= 32000 and loud_room(self.raw)
                            self.c.notify_all()
                    if self.loud:
                        s = s or Cleaner(self.lock)
                        if s.at < len(self.raw):
                            y = s.step(self.raw)
                            with self.c:
                                self.his = np.concatenate([self.his, y])
                                self.c.notify_all()
                            continue
                    if time.time() - fresh > 3:  # an open microphone never stops sending: this talk is over
                        break
                    if not d:
                        time.sleep(0.04)
        except Exception as e:  # their words matter more than a clean sound: the ear goes on with the real one
            with self.c:
                self.error = f"{type(e).__name__}: {e}"
                self.c.notify_all()
        finally:
            self.running = False

    def part(self, a, b, patience):
        """The sound from sample a to b, only him if the room is loud. None: use the recording as it is.
        While he still talks there is time to wait on a slow moment. At the end there is not."""
        self.slow = False
        late = time.time() + patience
        with self.c:
            self.c.wait_for(lambda: self.error or len(self.raw) >= b, patience)
            if self.error or not loud_room(self.raw[:b]):
                return None
            self.loud = True  # a short talk can be over before the first look
            end = b - 600  # VoxLock holds the last 0.03 s back
            if not self.c.wait_for(lambda: self.error or len(self.his) >= end, max(0.05, late - time.time())) or self.error:
                self.slow = True
                return None
            his = np.pad(self.his[:b], (0, max(0, b - len(self.his))))
            x = gate(self.raw[:b], his)
        return None if x is None else x[a:b]

    def stop(self):
        self.over = True
