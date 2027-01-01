# Security

Sayit hears you talk, so this matters.

**Found a problem?** Please do not open a public issue. [Tell us in private](../../security/advisories/new). You get an answer as soon as a person has read it. This is a small project, give it a few days.

**What Sayit promises**
- Your voice never leaves your Mac.
- After the first run has downloaded the speech model, the app makes one connection of its own: once a day it asks GitHub for the number of the newest version. Nothing about you goes along, and a switch in Settings ends it. Your words go out only through Claude Code or Codex, signed in by you.
- An update is taken only when it carries the signature of the releases. A changed or broken file is refused, and the app you have stays.
- It never sees a password or a token of your accounts, and reads no login of any app or browser.
- The makers' programs get the words and nothing else: Sayit starts them with your Desktop, Documents, Downloads, iCloud Drive and other disks closed to them.
- Linking: at your press Sayit starts the maker's own installer (from claude.ai or chatgpt.com) and the maker's own sign-in. You sign in with them, in your browser.
- What you said is stored only in `~/Library/Application Support/Sayit`, readable only by you. The log holds times and errors, never words.

Anything that breaks one of these is a security problem, also when it looks small.

Only the newest version gets fixes. Sayit tells you when there is one.
