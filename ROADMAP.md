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

## To come, in order

| # | Feature | Done when | Brief |
|---|---|---|---|
| 1 | **Music and conducting comparison:** the sound's beats and tempo beside the gesture's, in three stages: metronome and recorded music (built, awaiting real recordings), live ensemble. See `docs/MUSIC_COMPARISON.md` | Each stage passes on real recordings. The owner chose to start recorded music before early and late were confirmed | New |
| 2 | **Automatic scores**, only for what the camera can measure | Beat and tempo have passed the metronome check; scores agree with the conductor's own | v1.2 |
| 3 | **Progress:** trends, comparisons, side-by-side videos | To be defined | v2.0 |
| 4 | **Hold the tempo:** the click drops out for a few bars, then returns | Shows whether the pulse was kept on a real recording | New |
| 5 | **More tracking:** posture, baton tip, gesture size and smoothness | To be defined | v1.1, v1.2 |
| 6 | **AI coaching** with timestamped critique and confidence ratings | The conductor judges the comments accurate; costs and consent agreed | v1.3 |
| 7 | **Rehearsal analysis:** playing versus talking, pacing, transcription | Privacy review of recorded voices finished first | v1.4 |
| 8 | **Score comparison** from MusicXML | To be defined | v1.5 |
| 9 | **PDF reports and faculty review** | To be defined | v2.0 |

**Order change:** tracking was built before the brief's v1.0 because it is the riskiest part and could be tested without Xcode.

**Later idea:** compare gesture size with how loud the music is.
