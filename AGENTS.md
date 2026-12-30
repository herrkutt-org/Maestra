# Working on Maestra

Rules for any AI coding tool (Codex, Claude Code, ChatGPT). Read `NEXT_STEPS.md` first, then `ARCHITECTURE.md`.

- The product owner is not expected to write code. Explain choices in plain language and do the implementation.
- Work in small, tested steps. Run `scripts/test.sh` before saying something works.
- Build through `scripts/`, not bare `swift build`: they keep build files off the network drive and work around a
  toolchain fault on this Mac.
- `MaestraMotion` must keep working on both iPhone and Mac, so do not import AppKit or UIKit there.
- Coordinates are 0–1 with a top-left origin. Left and right mean the conductor's own left and right.
- Never present simulated data or invented analysis as real. Show coverage and confidence.
- Do not claim academic sources or endorsements that have not been checked.
- This repository is public. Never commit names or personal details; files ending `.private.md` stay local.
- Never commit recordings, results or credentials.
- Videos only ever show the conductor, because this is a learning tool for them. Live recordings may still contain students'
  voices, so keep audio on the phone and say so in the app wherever live sound is used or shared.
- Ask before adding a recurring cost, uploading a recording, or sending video to an outside service.
- Update `CHANGELOG.md` and `NEXT_STEPS.md` with each change, and `ARCHITECTURE.md` for each significant decision.
