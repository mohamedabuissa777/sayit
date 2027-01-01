"""Sayit's ear. One JSON command in, one JSON line out. Runs only on this Mac.
load: bring the model into memory (sent the moment he presses the keys, so it is ready before he stops talking)
      with "raw", also follow that growing recording, to keep only his voice when the room is loud (voice.py)
hear: a 16 kHz mono WAV to text. With "raw" and "from", it is that part of the recording being followed
      "times" also gives every word with its start and end, so the app knows where it may cut
      "last" is the end of the talk, when they are waiting. "slow" comes back when there was no time to clean it
      "unsure" comes back when somebody talked and no words came out, so the talk is kept and not thrown away
The model leaves memory after a quiet minute. On an 8 GB Mac a model that sits there is pushed to swap,
and coming back from swap took 15 s (29 Dec 2026). A fresh load from its file takes about one."""
import gc, json, os, re, select, sys, time, wave

os.environ["HF_HUB_OFFLINE"] = "1"
out = os.fdopen(os.dup(1), "w", buffering=1)
os.dup2(2, 1)  # anything a library prints goes to the log, never into our answers

import mlx.core as mx
import numpy as np
from mlx_audio.stt.utils import load_model

sys.path.append(os.path.dirname(os.path.abspath(__file__)))  # -I leaves our own folder out
import voice

KEEP = float(os.environ.get("SAYIT_KEEP", "60"))
model = None
warmed = False
base = os.path.dirname(os.path.dirname(os.path.abspath(sys.argv[1])))
lock = voice.Lock(os.path.join(base, "models/voxlock"), os.path.join(base, "voice.wav"))
following = {}  # recording -> Follow. Two, because they can start a new talk while the last one is still being written
mx.set_cache_limit(200 << 20)


def load():
    global model, warmed
    if model is not None:
        return 0.0
    t = time.time()
    mx.set_wired_limit(1850 << 20)  # while it is in use it stays in real memory
    model = load_model(sys.argv[1])
    if not warmed:  # the very first run also builds the GPU programs
        model.generate(np.zeros(16000, dtype=np.float32), language="ar", max_tokens=4)
        warmed = True
    return time.time() - t


def free():
    global model
    model = None
    for f in following.values():
        f.stop()
    following.clear()
    lock.free()
    gc.collect()
    mx.clear_cache()
    mx.set_wired_limit(0)


def read(path):
    with wave.open(path) as w:
        assert w.getframerate() == 16000 and w.getnchannels() == 1 and w.getsampwidth() == 2
        return np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float32) / 32768


def clean(t):
    """The model marks noise and pauses with tags like <hesitation>. They should only see their words."""
    return re.sub(r"\s+", " ", re.sub(r"<[^<>]{1,30}>|@{2,}\S*", " ", t)).strip()


def words(a, times=False):
    """The text, and with times also every word with its start and end in seconds. None when not every word has a place."""
    # Nobody says more than 14 pieces of words a second. Without a limit it can go on writing after they stopped.
    r = model.generate(a, language="ar", max_tokens=int(len(a) / 16000 * 14) + 24, word_timestamps=times)
    text, placed = clean(r.text), None
    if times:
        placed = [[w["word"], round(w["start"], 2), round(w["end"], 2)] for s in r.segments for w in s.get("words", [])]
        if r.unaligned_words or " ".join(w[0] for w in placed).split() != text.split():
            placed = None
    return text, placed


def loudest(a, n=4800):
    """Loudest 0.3 s. A silent room gives a tiny number, and a speech model invents words on silence."""
    a = a[: len(a) // n * n]
    return float(np.sqrt((a.reshape(-1, n) ** 2).mean(1)).max()) if len(a) else 0.0


def only_him(a, c):
    """The same sound without the other people, when the room is loud and their voice is known."""
    if not c.get("only") or not lock.known():
        return None
    try:
        if "from" in c:
            f = following.get(c.get("raw"))
            x = f.part(c["from"], c["from"] + len(a), 1.5 if c.get("last") else 10) if f else None
            c["slow"] = bool(f and f.slow)
            return x
        return voice.gate(a, lock.whole(a)) if voice.loud_room(a) else None
    except Exception as e:
        print("voice:", type(e).__name__, e, file=sys.stderr)
        return None


def answer(c):
    t = time.time()
    if c["do"] == "load":
        if c.get("raw") and lock.known():
            while len(following) > 1:
                following.pop(next(iter(following))).stop()
            following[c["raw"]] = voice.Follow(c["raw"], lock)
        return {"loaded": round(load(), 2)}
    real = read(c["path"])
    his = only_him(real, c)
    a = real if his is None else his
    if loudest(a) < 0.003:
        return {"text": "", "took": 0}
    loaded = load()
    text, placed = words(a, c.get("times", False))
    if not text and his is not None:  # in heavy noise one of the two sounds can come back empty. Try the other
        text, placed = words(real, c.get("times", False))
    return {"text": text, "words": placed, "took": round(time.time() - t, 2), "loaded": round(loaded, 2), "only": his is not None, "unsure": not text and len(a) >= 32000, "slow": c.get("slow", False)}


load()
out.write(json.dumps({"ready": True}) + "\n")
buf = b""
while True:
    if b"\n" not in buf:
        if model is not None and not select.select([0], [], [], KEEP)[0]:
            # Quiet on this line does not mean they are done: they can talk for a minute without a pause.
            if not any(f.running for f in following.values()):
                free()
            continue
        d = os.read(0, 65536)
        if not d:
            break
        buf += d
        continue
    line, buf = buf.split(b"\n", 1)
    if not line.strip():
        continue
    try:
        r = answer(json.loads(line))
    except Exception as e:
        r = {"error": f"{type(e).__name__}: {e}"}
    out.write(json.dumps(r) + "\n")
