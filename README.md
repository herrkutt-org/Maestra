# Maestra

*See your conducting. Shape your sound.*

An iPhone app, in development, that helps music educators study and improve their conducting.

## Where things stand

**v0.1: hand-tracking prototype (Mac command line).** Give it a conducting video and it returns a copy with
both wrists traced: electric blue for the dominant hand, purple for the other. A first iPhone screen is written in
`App/` and builds on GitHub, but has not been run on a phone yet.

It has been tested only on a **simulated** figure, not yet on a real conductor. See `NEXT_STEPS.md`.

## Trace a video

Needs a Mac with macOS 14 or later and Apple's Command Line Tools (`xcode-select --install`).

```bash
scripts/track.sh ~/Movies/conducting.mov
```

Results go in `Output/`. Add `--dominant left` for a left-handed conductor, or `--trail 3` for a longer trail.
Everything runs on the Mac; nothing is uploaded. Recordings and results are excluded from Git.

## Run the tests

```bash
scripts/test.sh
```

## Documents

| File | Contents |
|---|---|
| `PROJECT_BRIEF.md` | The original brief |
| `ROADMAP.md` | Versions and what each must prove |
| `ARCHITECTURE.md` | Technical decisions, reasons and known limits |
| `ASSESSMENT_RUBRIC.md` | Draft rubrics and their research status |
| `NEXT_STEPS.md` | What to do next, including the path to the iPhone |
| `CHANGELOG.md` | What changed |
| `AGENTS.md` / `CLAUDE.md` | Working rules for AI coding tools |
