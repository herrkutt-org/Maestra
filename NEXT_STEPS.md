# Next steps

## Now

1. **Test recording (0.9) on the iPhone.** None of this can be tried without a real camera:
   - the picture is upright and not mirrored, in both sideways positions and with both cameras
   - the click test passes at 3 to 5 metres, and the metronome comparison appears by itself after recording
   - closing the app or taking a call while recording leaves a usable recording on the home screen
2. **Review the score descriptions** with the conductor: does each level match how a conducting teacher would describe it?
3. **Confirm early and late (0.8) on a new recording.** Clip 2 in `docs/MUSIC_COMPARISON.md`, keeping early and late to a small,
   steady amount, well under half a beat. Then clip 1.
4. **Try recorded music (0.10)** on clips 5 to 7: a march, an obvious tempo change, and something slow or rubato. Tap the beat of
   the music by hand and compare. The owner chose to build this before step 3 was confirmed. Do not start the live ensemble
   stage until both pass.
5. **Check saving to Photos (0.10)** on the iPhone: the reminder appears on a new recording, saving asks permission once, and the
   reminder then disappears.
6. **Check posture and gesture size (0.11, 0.12)** on the iPhone: does the conductor agree with the moments listed, and with the head
   going into starts and marked cues? Do they help while scoring dynamics, economy of motion and eye contact? For a session made
   before 0.11, tap **Measure posture**.
7. **Check the beat pattern (0.13)** on the iPhone: does the drawing look like the conductor's own pattern, is the number of beats
   in the bar right, and did the pattern really change in the passages listed? Try a clip in three, which has not been tested.
8. **Record a clip with tape on the baton,** so tip tracking can be built: fluorescent green tape around the last 5 cm, 60 fps,
   bright light, plain background, no green in shot. Clip A: hold the baton still in five directions, a few seconds each.
   Clip B: 4/4 at 80 for a minute. Without tape the tip can't be followed: tried on 64 real frames on 2026-12-30.
9. **Live ensemble is postponed.** Everything above can be recorded at home.
10. **Use diagnostic files:** the conductor exports one from a session, then run
   `scripts/diagnose.sh "path/to/file.maestra.json"`. Never commit these files.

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

Conducting technique is at version 2, with graduate sources added. What is still missing is listed in
`ASSESSMENT_RUBRIC.md`.
