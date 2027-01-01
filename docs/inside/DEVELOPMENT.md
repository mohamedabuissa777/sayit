# How Sayit is built

A Mac app in Swift without any packages, a small Python program for hearing, and plain text files that say how to write.

```mermaid
sequenceDiagram
  participant You
  participant App as Sayit (Swift)
  participant Ear as Ear (Python, on your Mac)
  participant AI as Your Claude or ChatGPT
  You->>App: hold the key and talk
  App->>Ear: load, and read each part at your pauses
  App->>AI: open the conversation already
  You->>App: let go
  Ear-->>App: what it heard
  App->>AI: the words, your terms, where you type
  AI-->>App: the English
  App->>You: it lands, and is checked
```

| Where | What |
|---|---|
| `app/Listen.swift` | The microphone, and where the pauses are |
| `ear/ear.py`, `ear/voice.py` | Hears with Cohere Transcribe 2 (MLX). In a loud place VoxLock keeps only your voice |
| `app/Where.swift` | Who will read it: an AI, a chat, an email, a document |
| `app/Chat.swift` | Finds Claude Code and Codex wherever they are, and talks to them (`claude -p`, `codex app-server`). The makers' own programs, signed in by you |
| `app/Link.swift` | One press: the maker's own installer when the program is missing, then the maker's own sign-in in your browser |
| `app/Access.swift` | The Accessibility permission: asks, opens the right page when the Mac does not ask any more, starts over |
| `app/Report.swift` | What Sayit sees on this Mac, for somebody who is stuck (`Sayit --doctor`) |
| `app/Sayit.swift` | The heart: from the key to the text. Long talks are written in parts while you still speak |
| `app/Land.swift` | Pastes, and checks that it really arrived. Then gives back what you had copied |
| `rules/` | How it writes. Plain text, easy to change. `rules/talk` has one file for each dialect |
| `app/Fresh.swift`, `install.sh` | New versions. Only the released app looks for them. It gets the new one with the same script as the line on the page, and takes it only with the right signature |
| `app/Know.swift` | Learns your names and work words in the first run |
| `app/FirstRun*.swift`, `Film.swift`, `Sky.swift`, `Press.swift`, `Tune.swift` | The first run: the film, the lake, the keys, the sounds |

## Things that are on purpose
- **The speech model leaves the memory after a quiet minute.** On a Mac with 8 GB an idle model is pushed to disk, and then it takes 15 seconds to come back.
- **The end of a sound is never trusted at once.** The model makes up an ending when a word is cut, so words count only when three more seconds came after them.
- **No fixed waits.** When the app can tell that something is done, we ask it.
- **Every sound in the first run is made by code.** The night is in maqam Bayati, the morning in major.
- **Between two lines of big Arabic there is always an empty strip.** A check measures it.

## Run it
```bash
SAYIT_OFFLINE=1 tests/check.sh   # every check that needs no AI
tests/link.sh                    # the sandbox for linking: many pretend Macs, what Sayit finds on each
tests/check.sh                   # all of them, uses your Claude a little
./build.sh                       # into ~/Applications, your words and history stay
./build.sh new                   # "Sayit New" beside it: the first run from the very beginning, in its own folder
./build.sh release               # the app for everybody, into dist/
tools/movie.sh <folder>          # the first run as a video
```

Useful while you work, with `S=~/Applications/Sayit.app/Contents/MacOS/Sayit`:
```bash
$S --heard "خلينا نأجل الميتنج لبكرة" --app Slack   # only the writing, without a microphone
$S --shot <folder> shorelight                       # a picture of every page
$S --first <folder>                                 # a picture of every step of the first run
```

Everything of yours is in `~/Library/Application Support/Sayit`. `log.txt` there holds times and errors, never words.
