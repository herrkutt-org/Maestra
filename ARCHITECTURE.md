# Architecture

## Shape

```
video ─▶ VideoTracker ─▶ [FrameSample] ─▶ TrajectoryBuilder ─▶ MotionTrack ─▶ OverlayRenderer ─▶ video
          Apple Vision     raw detections    clean, split paths   (also JSON)
```

| Part | Role |
|---|---|
| `Sources/MaestraMotion` | The engine. Uses only frameworks available on both iPhone and Mac. |
| `Sources/MaestraRubric` | Scoring categories, score descriptions, exercises and the sums behind a result. No dependencies. |
| `Sources/MaestraSound` | Finds a metronome in the sound and compares it with the gesture's beats. No dependencies. |
| `Sources/MaestraCapture` | Checks the camera setup from single frames and writes the recording. No dependencies. |
| `Sources/MaestraStore` | Saved sessions: one folder each, holding the original video, raw tracking and a description. Also makes and reads diagnostic files. Fields added to that format must be optional, so older files still open. |
| `Sources/maestra-track` | Mac command-line tool around the engine. |
| `Sources/SyntheticConductor` | Simulated conductor with known wrist positions. Tests only; every frame is labelled. |
| `Sources/maestra-synth` | Writes that simulated clip to a file. |
| `App/` | SwiftUI iPhone app: import, saved sessions and the review player. |
| `fastlane/`, `.github/workflows/` | Signing, building and TestFlight upload on GitHub. |

Planned: separate modules for scoring and AI coaching.

## Decisions

**1. Native Swift; no Python prototype.** Vision runs on the Mac with the same interface as on iPhone, so
experiments here are already app code. Python would mean writing the tracking twice. Revisit it if a custom model
(for example baton-tip detection) has to be trained.

**2. Apple Vision before MediaPipe.** It is built in, free, private and has no dependencies. MediaPipe is the
fallback if Vision proves too weak on real footage.

**3. Track wrists first.** At 3–5 m a hand is small in the frame, and a wrist from whole-body pose should be steadier
than finger landmarks. Hand landmarks and the baton tip come later.

**4. Never invent motion.** Long gaps and impossible jumps break the line instead of being drawn through, and each
hand reports the share of frames in which it was tracked. Scores must carry that coverage forward.

**5. Smooth without delay.** Smoothing looks equally forwards and backwards in time, so beat points are not shifted
late. This suits recorded video; live feedback would need a different filter.

**6. Measure relative to the body.** Speeds use shoulder widths, not pixels, so camera distance matters less.

**7. Keep raw detections.** The JSON stores unfiltered data so later versions can re-analyse without re-tracking.

**8. AI coaching (v1.3) sits behind one provider interface.** It should receive measurements and selected evidence, not
whole recordings, by default. It needs explicit consent, and API keys must never ship inside the app; that implies a
small server, which is a cost to agree first.

**9. SwiftData, Swift Charts, AVKit and PDFKit** are accepted as proposed in the brief. No departures so far apart from
decision 1.

**10. Build on GitHub, not on this Mac.** The owner already has an Apple Developer membership and working signing
secrets, and the Mac lacks space for Xcode. The cost is a slower loop and no simulator here. The Xcode project is
generated from `App/project.yml`. Workflows reuse the shared certificate and never renew or revoke it. The repository
is public because shared secrets do not reach private repositories on the free plan; tests run on every push.

**11. A beat is a low turning point of the dominant wrist.** The hand must fall and rise by at least 0.1 shoulder
widths. Tempo is averaged over the clip, because the low point falls early or late depending on the beat of the bar. If
fewer than 60% of gaps are within 20% of the typical gap, no tempo is shown.

**12. Hand independence compares movement in 1.5-second windows.** Resting means travelling less than 0.3 shoulder widths;
travel is used instead of speed so slow, sustained gestures still count as movement. Mirroring means the velocities, with
one hand flipped left to right, are at least 0.6 similar (allowing a 0.1 s lead or lag). Everything else is independent.
The cutoffs were chosen using one real clip.

**13. Build on GitHub's standard `macos-26` Macs with Xcode 26.6.** The `xcode-27` Macs used at first were often
unavailable: on 2026-12-30 one build failed three times in a row without starting. Apple raises the minimum Xcode for
uploads from time to time, so this will need revisiting.

**14. Sessions store raw tracking, not results.** Beats, tempo and hand independence are recalculated on opening, so old
sessions benefit from later improvements. Plain files were chosen over SwiftData because each session is one video plus
one block of tracking; revisit when progress charts need searching across sessions.

**15. Sessions are excluded from backups.** This keeps recordings off iCloud, but they are lost if the phone is lost or the
app is deleted.

**16. Only the conductor is filmed.** Decided by the product owner on 2026-12-30, because this is a learning tool for the
conductor. The brief's ideas for blurring or cropping students are therefore not planned. Live recordings may still contain
students' voices, so audio stays on the phone; the app must say so when the music comparison is built, and warn that a shared
traced copy includes the sound. Backups are already switched off (decision 15).

**17. Sound will be analysed on the phone with Apple's own frameworks** (AVFoundation and Accelerate): no uploads, no running
costs. The analysis will be a separate module, so the hand-tracking engine does not depend on audio.

**18. Scores are levels, not percentages.** The conductor chooses a described level and the app does the sums. This avoids
false precision. Scores are stored per session with the rubric version.

**19. The beat of music is found without machine learning.** `MusicBeatDetector` finds the most convincing row of beats four
times: from all pitches, and from low, middle and high pitches alone. It reports a stretch only where those agree, the beats are
even, and there is usually a new sound on them. This needs no model, no licence and no network. A trained model would probably
cope with more music; consider one if real recordings show too many unclear stretches.

**20. Maestra can add to Photos but not read it.** Recordings are excluded from backups (decision 15), so the app reminds the
conductor to save a copy. Photos may upload its copy to iCloud, which the app says.

**21. Posture is relative to the same video.** Camera height, camera angle, clothing and build change the plain figures, so
`PostureAnalyser` reports departures from the conductor's own usual position. A habit that lasts the whole video is therefore
invisible, which the app says. A lowered head is measured from nose and ears, not from the eyes.

**22. The baton tip needs a coloured marker.** Apple Vision has no baton detection. A search for a thin line leaving the hand was
right in only a few of 64 frames of two real clips: the stick blurs into a fan at 30 fps, disappears against light clothing, and
door frames look like batons.

**23. A start is only named after clear stillness.** The first evenly spaced beat was tried and gave 0:12 for a clip already under
way at 0:00. `StartFinder` needs the hand still for 0.8 seconds. The conductor's own marks cover everything else.

**24. The bar is found by laying the movement over itself.** The shortest number of beats after which the path clearly repeats is
the bar, so no metre has to be entered. A measurement is only added if it hardly changes when worked out from every other frame of
real clips. AI scoring was priced on 2026-12-30 and set aside by the owner in favour of more measurements.

## Known limits

- **Lightly tested on real people:** one clip, checked by eye. The measured accuracy figures come from a drawn figure.
- Do not re-track an exported overlay video: the drawn dots hide the wrists and cause false jumps. Use the original.
- Vision can differ between devices: on one identical clip, GitHub's virtual Macs missed 11 of 90 frames that the
  development Mac tracked. Check coverage on the actual iPhone.
- Beats are experimental: rebounds can be counted, smooth beats missed, and "variation" includes the shape of the beat
  pattern as well as real unsteadiness. It must not be used as a score yet.
- Hand independence is experimental. On the real clip, moving the mirroring cutoff from 0.5 to 0.7 changed mirroring from
  32% to 5%, so treat the split as approximate. Changes between states can be up to about a second off. Both hands
  moving the same way sideways, not as mirror images, counts as independent.
- 2D only: movement towards or away from the camera is mostly invisible.
- No fingers or baton detection yet. Posture limits (0.09 shoulder widths, 4 degrees) were set by eye on two clips of one person.
- If hands cross or are hidden, left and right may swap. Sudden swaps are cut; slow ones may not be.
- The largest person at the start is assumed to be the conductor. Only the conductor should be in shot (decision 16).
- Speed on the development Mac (M2) was about 100 frames per second on the 6-second 720p simulated clip, and 24 on a
  first run while tests were also running. An iPhone took
  about 15 seconds for a 39-second 30 fps clip. 60 fps has not been measured.

## Recording in the app

- Camera and microphone samples go through one queue to `MovieWriter`, rather than Apple's ready-made movie recorder, because
  the same frames are needed for the setup checks and Apple's documentation did not settle whether both can run together.
- The metronome is played by the app and heard by the microphone. Timing is always measured from what the microphone heard, so
  delay in a Bluetooth speaker does not matter.
- New recordings live in `RecordingBox` until they are saved as sessions. Nothing there is deleted automatically.
- Stabilisation, mirroring and Center Stage are off: each would change the picture the measurements depend on.
