# Helping Sayit

You do not have to write code. The most useful thing is a sentence it got wrong.

## A wrong sentence
[Open this form](../../issues/new?template=wrong.yml): what you said, what it wrote, what you meant, and your dialect. **Change names and numbers first.** Issues are public.

## Your dialect
Hearing has only been tested with Egyptian voices. If you speak Gulf, Levantine, Iraqi, Sudanese, Maghrebi or another one: use it for a day and tell us. The rules for each dialect are short text files in [`rules/talk`](rules/talk). Fixing one line there is a real contribution.

## Code
```bash
git clone https://github.com/mohamedabuissa777/sayit && cd sayit
SAYIT_OFFLINE=1 tests/check.sh   # every check, about a minute, no AI needed. It must say ALL PASS
./build.sh                       # builds it into ~/Applications
```
Swift for the app, a little Python for the ear, no other packages. [How it is built](docs/inside/DEVELOPMENT.md) explains the parts.

Before a pull request:
- One thing per pull request, and say what changes for the person who uses it.
- `tests/check.sh` passes. New behavior brings its own check.
- Never put real dictations in a test. Make the sentence up.
- Never put a test sentence, or one close to it, into the rules. Then it passes and has learned nothing.
- Nothing new may send data anywhere. That is a promise to everybody who uses it.

Big idea? Open an issue first, so nobody works for nothing.

Be kind. We follow the [Contributor Covenant](CODE_OF_CONDUCT.md).
