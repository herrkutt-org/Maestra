# Next steps

## Now

1. **Test 0.5 on the iPhone:** save, reopen, rename and delete a session; slow motion; frame and beat stepping; the switches;
   and sharing a traced copy.
2. **Build self-assessment scoring.** The rubric research below has to come first, because each score needs a described standard.
3. **Then the music and conducting comparison**, metronome first. It is planned in `docs/MUSIC_COMPARISON.md`. Clips 1 and 2
   there can be recorded at any time, and would also prove the existing tempo estimate.

The full order is in `ROADMAP.md`.

## 1. Try a real conducting video

First clip passed on 2026-12-30. Crossed hands, 60 fps and a music stand are still untested.

Record 1–2 minutes of the conductor conducting **alone in shot**:

- landscape, on a tripod, 3–5 m away, at chest height, from the ensemble's viewpoint
- head to hips and the full reach of both hands in frame; stand low
- plain background, sleeves that contrast with it, 1080p at 60 fps
- include 30 seconds of plain 4/4 with an audible metronome, then something lyrical

```bash
scripts/track.sh path/to/video.mov
```

**Pass:** each hand tracked in at least 95% of frames, with no visible left/right swaps in plain 4/4. These are proposed
targets. If it fails, compare hand-landmark detection and MediaPipe on the same clip.

## 2. Prove the beat and tempo estimate

On 2026-12-30 the iPhone marked 63 beats at 102 per minute in the first real clip, matching the Mac. Version 0.4 also
finds the one shallow beat that was missed.

A first version is in 0.3. To check it:

1. Record about 30 seconds of plain 4/4 with an audible metronome at a known tempo, landscape, 60 fps, closer to the camera.
2. Compare Maestra's tempo with the metronome (proposed target: within 2%).
3. Compare the yellow markers with beats marked by hand, counting missed and extra ones.
4. Then separate real unsteadiness from the shape of the beat pattern, probably by comparing the same beat in each bar.

The metronome recordings for the music comparison (`docs/MUSIC_COMPARISON.md`, clips 1 to 4) cover this check too.

## 3. Get onto the conductor's iPhone

GitHub builds the app and sends it to TestFlight, following the NightStride setup. No Xcode is needed on this Mac.

1. The repository stays public so it can use the organization's signing secrets on GitHub's free plan. Keep real names,
   recordings and student information out of it.
2. The **Tests** workflow runs on every push and compiles the iPhone app.
3. Done 2026-12-29: **1. Set up signing**. It registered `com.<team id>.maestra` and reused the existing certificate.
4. Done: in App Store Connect, the owner created the Maestra app record with that identifier. Apple has no automatic way to do it.
5. Build 1 is on TestFlight. For later builds, run **2. Build for TestFlight** (if GitHub reports that no runner was available, run it again), then invite the conductor as a tester.

Secrets used: `TEAMID`, `GH_PAT`, `MATCH_PASSWORD`, `FASTLANE_KEY_ID`, `FASTLANE_ISSUER_ID`, `FASTLANE_KEY`.

## 4. Rubric research

Needed for self-assessment scoring, which is next. See `ASSESSMENT_RUBRIC.md`.
