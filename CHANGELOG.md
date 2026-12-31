# Changelog

## 0.13.0 (2026-12-30)

- **Beat pattern:** a drawing of one real bar, after how many beats the movement repeats, how alike neighbouring bars were, and
  passages where the pattern changed.
- Where each beat landed compared with the usual height, how far the hand rises after a beat, and hand speed. All in shoulder widths.
- Scoring shows the beat pattern figures beside beat clarity, without affecting the score. Diagnostic files include them.
- On two real clips each figure hardly changed when worked out from every other frame. Smoothness and sharpness at the beat did
  change, so they are left out until there are 60 fps recordings.

## 0.12.0 (2026-12-30)

- Scoring shows gesture size, with its larger and smaller passages ready to play, beside dynamics and economy of motion.
- Maestra says whether the head was up going into a start, when the hand was clearly still beforehand. A video that begins with
  conducting under way has no visible start, and none is guessed. Not yet seen on a real recording.
- Beside eye contact, it also checks the head before the moments marked under preparatory gestures and cueing.
- Neither affects a score. The cutoffs come from real clips, not from published standards: the research found none.

## 0.11.0 (2026-12-30)

- **Gesture size:** usual width and height of the dominant hand's gesture in shoulder widths, a chart of both hands over time,
  and where the gesture was clearly larger or smaller than usual.
- **Posture:** when the head was lowered, one shoulder was higher, or the conductor leaned more than usual, compared with their
  own usual position in the same video. Observations, not scores.
- Green posture lines can be switched on over the video and in traced copies.
- Sessions made before this version can be put through posture tracking again from their saved video. Scores are kept.
- Scoring shows the posture figures beside posture and eye contact, without affecting the score.
- Diagnostic files now also hold nose, ear, shoulder and hip positions.
- Baton tip: tried without tape on two real clips, and not reliable enough to include.

## 0.10.0 (2026-12-30)

- Compare the gesture with **recorded music**: tempo beside tempo, where the gesture moved early or late, and how quickly it
  followed a tempo change. Stretches without a clear beat are left out and named as such.
- Music heard in half beats, or in twos, is counted the way it was conducted, and the app says so.
- **Save a copy** reminder on every video recorded in Maestra, with Save to Photos, until there is one. The home screen marks
  those sessions, and the recording screen says so beforehand. Asks only for permission to add to Photos.
- Diagnostic files made after a music comparison include how strongly new sounds start, so the beat can be worked out again.
- Hand tracking runs on a thread of its own, after tests hung on GitHub's smaller Macs.
- Tested on synthetic pieces and ordinary songs only, not yet on a real conducting video with music.

## 0.9.0 (2026-12-30)

- Record inside Maestra, at 1080p and up to 60 frames a second, then go straight into the analysis.
- A setup guide checks that the phone is sideways and still, the light, the distance, and that head, hands and hips are in
  view. It advises but never blocks recording.
- A metronome for recordings: off, one bar of count-in, or throughout. When it plays throughout, the comparison is done
  automatically, without the count-in. A test shows whether the microphone hears the click.
- A recording that is cancelled or interrupted waits on the home screen, because it may be the only copy.
- The original video can be shared from a session. The version number is on the home screen.
- Not yet tried on a real camera when this was written.

## 0.8.0 (2026-12-30)

- When single beats can't be paired with the clicks, Maestra follows the shape of each whole bar instead, so sideways beats and
  large early or late gaps no longer confuse it. It reports changes from the usual timing, not the exact place of the beat.
- It says when a stretch is about half a beat away, where early and late can't be told apart.
- Movement without a repeating shape is still reported as unclear.
- A metronome that is drowned out for a few beats is treated as one metronome, not two.

## 0.7.1 (2026-12-30)

- Added a diagnostic file for each session: raw wrist tracking, results, sudden-sound times, technical details and a note. No
  video or sound. Scores only if switched on. Named after the session, with the time of export.
- Added `scripts/diagnose.sh`, which compares what the phone showed with what the current code gives.
- First real metronome recording: tempo heard 80.0 for a setting of 80, gesture tempo 79 on the phone. Early and late did
  **not** pass: the beats were paired wrongly, so the figures shown in 0.7 for that recording were not reliable.
- Maestra now says when early and late are too unclear to call, instead of showing doubtful figures.
- Score descriptions, version 2: refined using a master's conducting form, a master's-level diploma, a graduate syllabus,
  graduate audition requirements and a band directors' self-evaluation form. Categories and weights are unchanged.
- Results scored with the earlier descriptions say so.

## 0.7.0 (2026-12-30)

- Added the metronome stage of the music and conducting comparison: the metronome's tempo beside the gesture's, whether the
  gesture was early or late, where that changed, and the reaction to a tempo change. Every moment can be played.
- Maestra asks what the sound is first. Recorded music and live ensemble are listed as coming later.
- Sound is analysed on the phone and only click times are saved. Sharing a traced copy now warns that it includes the sound.
- Shown as an observation, not a score. Tested on simulated clicks only.

## 0.6.0 (2026-12-30)

- Added self-assessment: 12 categories scored one at a time with the video in view, with notes and marked moments. Scores
  save as they are made and stay with the session.
- Added results: overall figure with coverage, strengths, three things to work on, and every category with its weight.
- Added 17 practice exercises matched to the categories, each saying where it came from.
- Researched the score descriptions. Sources, support and limits are in `ASSESSMENT_RUBRIC.md`.
- 0.5 was confirmed on the iPhone: sessions survive closing the app, and traces stay on the hands during playback.

## 0.5.0 (2026-12-30)

- Added saved sessions: each analysed video is kept on the phone with its results and can be reopened, renamed or deleted.
  Sessions are left out of iCloud and computer backups.
- Added a review player: quarter and half speed, frame by frame, previous and next beat, and a position slider.
- Traces are now drawn live, so each hand and the beats can be switched on or off and the trail length changed. A traced
  copy for sharing is made only when asked for.
- "Independent" has its own colour instead of sharing purple with the non-dominant hand.
- Planned, not built: music and conducting comparison. Recorded the decision that only the conductor is filmed.
- On the first real clip in 0.4 the phone showed 64 beats, 102 beats per minute, 15% mirroring, 18% independent and 66%
  resting. The conductor agreed with the moments marked.

## 0.4.0 (2026-12-30)

- Added hand independence: when the non-dominant hand mirrors, moves independently or rests, on a timeline that plays the
  video from any moment. Shown as an observation, not a score.
- A shallow beat is now recovered when it falls in the middle of a double-length gap (64 beats on the real clip, was 63).
- One long beat is no longer at risk of being counted as two in the tempo.
- On the real clip: 66% resting, 17% independent, 16% mirroring. Two stretches were checked by eye and agreed.

## 0.3.0 (2026-12-30)

- Added experimental beat and tempo estimates from the dominant hand, with yellow beat markers on the video.
- The app shows tempo, beats found and typical variation, or says that no steady tempo was found.
- Checks: simulated tempos of 60, 90 and 132 recovered within 2%. On one real clip, beat detection gave 101 beats per
  minute and the repeat of the whole motion gave 100. Not yet compared with a metronome.

## 0.2.0 (2026-12-30, TestFlight build 1)

- Added the first iPhone screen: choose a video, trace both hands on the phone, watch and share the result.
- Added GitHub workflows for tests, signing setup and TestFlight builds.
- First run on a real iPhone with a real conductor holding a baton (39 s, portrait, 30 fps): the app reported 100%
  coverage for both hands in about 15 seconds. In 24 frames checked by eye, both traces were on the correct wrists.

## 0.1.0 (2026-12-29)

- Added `MaestraMotion`: wrist tracking with Apple Vision, gap-aware paths and video overlays.
- Added the `maestra-track` Mac tool and `scripts/track.sh`.
- Added a clearly labelled simulated conductor for measuring accuracy, plus automated tests.
- Added a workaround for a stale Command Line Tools file that stops Swift packages building.
- Added project documentation.

Simulated-clip results: both wrists tracked in 100% of frames; median error 0.03–0.06 shoulder widths.
Not yet tested on real footage.
