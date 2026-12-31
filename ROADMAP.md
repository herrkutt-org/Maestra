# Roadmap

Each step should be tested by the conductor before the next begins. The last column shows the matching version in the brief.

## Built

| Version | What it added | Real-world check | Brief |
|---|---|---|---|
| 0.1–0.2 | Both wrists traced, on the Mac and then the iPhone | One real clip, checked by eye ✔ | v1.1 |
| 0.3 | Beat markers and tempo estimate | Plausible on one clip ✔ · Metronome check ☐ | v1.2 |
| 0.4 | Hand independence | The conductor agreed with the moments marked ✔ | v1.2 |
| 0.5 | Saved sessions and review player | On the iPhone ✔ | v1.0, v1.1 |
| 0.6 | Self-assessment scoring and practice exercises | The conductor completes one ☐ · Descriptions reviewed ☐ | v1.0 |
| 0.7–0.8 | Metronome stage of the music and conducting comparison | Tempo on one real recording ✔ · Early and late ☐ | New |
| 0.9 | Recording in the app, with a setup guide, framing checks and a metronome | A clip recorded in the app is analysed on the phone ☐ | v1.0 |
| 0.10 | Recorded-music stage of the comparison, and a reminder to save recordings | Real clips with music ☐ | New |
| 0.11–0.12 | Gesture size and posture, also shown while scoring | The conductor agrees with the moments listed ☐ | v1.2 |
| 0.13 | Beat pattern: its shape, evenness, rebound and hand speed | Flagged passages checked by eye in two clips ✔ · The conductor agrees ☐ | v1.2 |

## To come, in order

| # | Feature | Done when | Brief |
|---|---|---|---|
| 1 | **Baton tip**, using coloured tape on the baton. Without tape it could be found in only a few of 64 real frames | Follows the taped tip on a real recording, and says so when it can't | v1.1 |
| 2 | **Confirm the measurements** on real recordings: metronome, recorded music, posture, gesture size | Each passes on a recording it wasn't built with | v1.2 |
| 3 | **Progress:** trends, comparisons, side-by-side videos | To be defined | v2.0 |
| 4 | **Hold the tempo:** the click drops out for a few bars, then returns | Shows whether the pulse was kept on a real recording | New |
| 5 | **Automatic scores**, only for what the camera can measure | Step 2 has passed; scores agree with the conductor's own | v1.2 |
| 6 | **AI coaching** with timestamped critique and confidence ratings | The conductor judges the comments accurate; costs and consent agreed | v1.3 |
| 7 | **Live ensemble**, the last stage of the music comparison. See `docs/MUSIC_COMPARISON.md`. Postponed on 2026-12-30: recordings are only possible at home for now | Passes on real recordings; the school's rules on recording voices are known | New |
| 8 | **Rehearsal analysis:** playing versus talking, pacing, transcription | Privacy review of recorded voices finished first | v1.4 |
| 9 | **Score comparison** from MusicXML | To be defined | v1.5 |
| 10 | **PDF reports and faculty review** | To be defined | v2.0 |

Smoothness and sharpness at the beat are not built yet. They need 60 fps recordings. Rebound height was added in 0.13.

**Order change:** tracking was built before the brief's v1.0 because it is the riskiest part and could be tested without Xcode.

**Later idea:** compare gesture size with how loud the music is.
