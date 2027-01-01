https://github.com/user-attachments/assets/d6af01f7-e5b9-404c-be96-e281e269659d

<h3 align="center">Talk your Arabic. Clear English lands where you type.</h3>

<p align="center">
  A free, open-source Mac app for people who think in Arabic and work in English.
</p>

<p align="center">
  <a href="LICENSE"><img alt="MIT licence" src="https://img.shields.io/badge/licence-MIT-C8B292?style=flat-square&labelColor=201921"></a>
  <img alt="macOS 15 or later" src="https://img.shields.io/badge/macOS-15%2B-C8B292?style=flat-square&labelColor=201921">
  <img alt="Apple silicon" src="https://img.shields.io/badge/chip-Apple%20silicon-C8B292?style=flat-square&labelColor=201921">
  <img alt="Your voice stays on your Mac" src="https://img.shields.io/badge/your%20voice-stays%20on%20your%20Mac-C8B292?style=flat-square&labelColor=201921">
</p>

<p align="center">
  <a href="#install">Install</a> ·
  <a href="#what-leaves-your-mac">Privacy</a> ·
  <a href="#how-good-is-it">How good is it</a> ·
  <a href="#questions">Questions</a> ·
  <a href="README.ar.md"><b>اقراها بالعربي</b></a>
</p>

Hold a key, talk the way you talk to a friend, let go. Sayit does not translate word by word. It writes what you meant, the way you would have typed it, in the app you are in.

<table>
  <tr><th align="left">Where</th><th align="right">You say</th><th align="left">It writes</th></tr>
  <tr><td>Slack</td><td align="right" dir="rtl">بصوا يا جماعة الميتنج بتاع بكرة هنأجله ليوم الاتنين عشان الأرقام لسه مخلصتش</td><td>hey all, we're pushing tomorrow's meeting to Monday, the numbers aren't done yet</td></tr>
  <tr><td>Mail</td><td align="right" dir="rtl">ابعت للعميل إن الديزاين جاهز ومستنيين رأيه قبل يوم الخميس</td><td>The design's ready, and we're waiting for your feedback before Thursday.</td></tr>
  <tr><td>Claude</td><td align="right" dir="rtl">خلي الصفحة دي أسرع شوية والزرار الأساسي يبقى واضح أكتر، مثلا زي اللي في سترايب</td><td>Make this page a bit faster and make the primary button stand out more, like the one on Stripe.</td></tr>
  <tr><td>Slack</td><td align="right" dir="rtl">ابعتها الساعة تلاتة لا استنى خليها خمسة</td><td>send it at 5</td></tr>
</table>

<sub>The app's own answers, copied as they came on 1 January 2027, with Claude Sonnet.</sub>

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/mohamedabuissa777/sayit/main/install.sh | bash
```

Paste it in Terminal. It gets the app, checks it, puts it in your Applications folder and opens it. The first run takes you through the rest.

The app itself is small and is there in seconds. The part that hears you is 1.7 GB and comes by itself while you go through the setup. Sayit shows how far it is and how long it still takes, and your talk key works the moment it is here.

**New versions** come to you: Sayit says when there is one, and one click gets it. Your words, your history and your settings stay.

**You need** a Mac with an Apple chip, macOS 15 or later, 4 GB of free space, and your own account with one of these:

- **Claude**, on a paid plan (Pro or higher). Anthropic's free plan does not let other apps write with it.
- **ChatGPT**.

**Linking is one press.** Sayit looks for [Claude Code](https://claude.com/claude-code) or [Codex](https://github.com/openai/codex), the makers' own programs, wherever they are on your Mac: installed for Terminal, inside the Claude app, inside Cursor or VS Code. If none is there, it gets the maker's own installer. Then your browser opens and you sign in with the maker. Sayit never sees your login.

Have the Claude app and it still asks you to sign in? The app keeps its sign-in to itself, so the part that writes for other apps asks once more.

<details>
<summary>Why a line in Terminal and not a download button?</summary>

Apple asks for $99 a year before a Mac opens a downloaded app without a warning. Sayit is free and does not pay that. An app that comes through Terminal opens normally. You can read [install.sh](install.sh) first, it is short.
</details>

<details>
<summary>Build it yourself</summary>

```bash
git clone https://github.com/mohamedabuissa777/sayit && cd sayit
./build.sh release && open dist/Sayit.app
```

You need Apple's Command Line Tools (`xcode-select --install`). The big Arabic letters are Thmanyah's typeface. It may not be in a repo, so get it from [font.thmanyah.com](https://font.thmanyah.com) into your Downloads folder first. Without it, the Mac's own letters are used.
</details>

## What it does

<img align="right" width="300" src="docs/media/key.webp" alt="The button in the setup: the Arabic goes down through it and comes out as English.">

- **One key.** Hold it, or press once to start and once to finish. Any key you like.
- **It knows your words.** Your clients, tools and colleagues. It learns them in the first run, and again each time you correct one.
- **It knows where you are.** Relaxed in Slack, clean in an email, precise for an AI.
- **You may change your mind.** "At three, no wait, five" becomes five. Stammers and "اه" are gone.
- **Loud places.** Let it learn your voice once, ten seconds, and in a cafe it keeps only yours.
- **Change a text by voice.** Select it, say "خليها أقصر", and it is rewritten in place.
- **As spoken.** Add Shift, and your Arabic stays Arabic.
- **It is polite.** Music stops while you talk and goes on after. What you said stays hidden until you click it.

## What leaves your Mac

| | Where it goes |
|---|---|
| Your voice | Nowhere. A speech model on your Mac turns it into words |
| The words it heard | To Claude or ChatGPT, through **your own** account |
| A text you selected | The same way, and only when you ask to change it |
| Your history and the last 100 recordings | They stay in a folder on your Mac |
| What Claude Code or Codex may look at | Only the words. Sayit starts them with your Desktop, Documents, Downloads and iCloud Drive closed to them |
| Your login | Nowhere near Sayit. You sign in with Anthropic or OpenAI, in your browser. Sayit reads no login, of no app and no browser |
| Things you dictated before | Once, and only when the note about you is still empty after a dozen talks: up to 60 short pieces go to your AI, so it can write that note. You see it in Settings and can change it |
| Your old chats with Claude Code or Codex | Read on your Mac, only if you press the button. What looks like a password, a key, a link or a number is thrown away first. Then names, work words and up to 90 short pieces of your messages go to your AI, once, to learn who you are |

No Sayit account, no server of ours, no tracking. The first run downloads the speech model and the Python it needs ([get.sh](ear/get.sh)). After that Sayit makes one connection of its own: once a day it asks GitHub for the number of the newest version. Nothing about you goes along, and one switch in Settings ends it ([Fresh.swift](app/Fresh.swift)). Your words travel only through Claude Code or Codex.

## Your dialect

Sayit finds out how you talk, and you can change it.

| | Writing it in English | Hearing it |
|---|---|---|
| Egyptian | tested most, used every day | tested with 24 real voices |
| Gulf, Levantine, Iraqi, Sudanese, Maghrebi | 71 of 80 sentences right | **not tested yet** |

**This is where you can help most.** If you speak one of these, [tell us what it got wrong](../../issues/new?template=wrong.yml).

## How good is it

Measured on 29 December 2026, on a Mac with an M1. These are small tests, so read them as a first idea and not as a promise.

- 24 recordings of real Egyptian voices: **21** kept the full meaning. The other 3 were misheard.
- Short talk: the English is there about **1.4 seconds** after you stop. After a minute of talk, about 4.
- In a very loud cafe it still gets words wrong. A microphone near your mouth helps a lot.

## How it works

```mermaid
flowchart LR
  A["Your voice"] --> B["Hears<br/>on your Mac"]
  B --> C["Your words,<br/>your corrections,<br/>where you type"]
  C --> D["Writes<br/>your Claude or ChatGPT"]
  D --> E["Lands<br/>where your cursor is"]
```

It reads each part of your talk at your pauses, so most of the work is done when you stop. After it pastes, it checks that the text really landed, and only then gives you back what you had copied. More in [how it is built](docs/inside/DEVELOPMENT.md).

## Questions

<details>
<summary>It does not find my Claude or ChatGPT, or I am stuck</summary>

Click Sayit in the menu bar and choose **Copy a report for help**. It holds what Sayit sees on your Mac: which programs, which permissions, the last errors. Nothing you said is in it. Paste it into [a new report](../../issues/new?template=bug.yml) and we will see what is wrong.
</details>

<details>
<summary>The switch for Accessibility is on, and Sayit still says it is off</summary>

That happens when an older Sayit stood in the list. In the setup, press **On, but nothing happens?** After the setup the same is in the menu bar. It takes Sayit out of the list and asks again from the beginning.
</details>

<details>
<summary>Is it really free?</summary>

The app is free, for everybody, also at work. The writing uses your own Claude or ChatGPT plan, so it counts there like your other messages.
</details>

<details>
<summary>Does it work without internet?</summary>

Hearing does, writing does not. Without internet your Arabic is copied, and nothing is lost.
</details>

<details>
<summary>Why does it ask for Accessibility?</summary>

So it can put the text where your cursor is, and notice your key. macOS has no smaller permission for that.
</details>

<details>
<summary>Windows, iPhone, Intel Macs?</summary>

Not now. The speech model runs on Apple chips only.
</details>

<details>
<summary>How do I remove it?</summary>

Put `~/Applications/Sayit.app` and `~/Library/Application Support/Sayit` in the Trash. If you did not have [uv](https://docs.astral.sh/uv/) before, the first run put it in `~/.local/bin` to get Python. You may remove that too.
</details>

## Help out

Read [CONTRIBUTING.md](CONTRIBUTING.md). A wrong sentence is as useful as a pull request.

Sayit is not made by Anthropic or OpenAI, and not connected to them. Claude and ChatGPT are their names.

[MIT](LICENSE) © Mohamed Abuissa
