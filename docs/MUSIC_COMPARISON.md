# Music and conducting comparison

> **Status: metronome stage built. Tempo passed its first real recording. Early and late were rebuilt in 0.8 after failing it, and
> need a second recording to confirm.**
> Recorded music is built (0.10) but not yet tried on a real conducting video. Live ensemble is not built, and is postponed while recordings are only possible at home. Requested by the product owner on 2026-12-30.

## What it does

- Analyses the sound already in the video, entirely on the phone. No uploads and no running costs.
- Estimates the music's beats and tempo and shows them next to the conducting tempo.
- Shows where the two drift apart, and how quickly one follows the other after a tempo change.
- Shows whether the gesture is ahead of or behind the sound, and how that changes over time.
- Lets the user tap any of those moments to play the video from there.

## Ask first: what is the sound?

| Order | Sound | Who follows whom | What the comparison means |
|---|---|---|---|
| 1 | Metronome | Conductor follows a known pulse | Accuracy. Also checks the existing beat and tempo detection. |
| 2 | Recorded music | Conductor follows the music | How closely and how quickly the conductor follows. |
| 3 | Live ensemble | Ensemble follows the conductor | How the ensemble responds. A delay is expected. |

Build and test in this order. The owner chose to start recorded music before early and late were confirmed with the metronome.

## Rules for honest results

- A small, steady gap between gesture and sound is normal with a live band. Report **changes** in the gap; never present the
  gap itself as an error.
- Check for half and double tempo. When the music and gesture tempos differ by about two times, treat it as a likely counting
  difference and say so, not as a disagreement.
- If the beat is unclear (slow, lyrical, rubato or quiet sound), say so and show no estimate. Do this for each stretch of the
  video, so one unclear passage does not hide the clear ones.
- Show an observation, not a score, until it has been tested on real recordings.

## Limits on timing to allow for

- Sound takes about 3 milliseconds to travel each metre, so a source 5 m from the phone is heard about 15 ms late. The app
  cannot measure that distance.
- A frame lasts 33 ms at 30 fps and 17 ms at 60 fps.
- Beats are taken from the low point of the wrist, which may not be where the conductor or the players feel the beat.

Small gaps are therefore uncertain. Measure the real error in the metronome stage and show nothing finer than that.

## How the metronome stage works

1. `SoundEnvelope` reads the audio track and measures sudden rises in sound.
2. `ClickDetector` links those into evenly spaced runs. A run needs at least 12 clicks and must be far steadier than chance.
   Anything else is left out, so ordinary music should give "No clear metronome heard".
3. `SoundComparison` pairs clicks with the beats found in the gesture. It removes the regular early or late low point of each
   beat in the bar, averages over about eight beats, and reports changes of 50 ms or more from the usual gap.
4. Half, double, triple and quadruple counting is named as a counting difference. Pulses that don't line up are not compared.

Only click times are saved (`sound.json`), never extra audio.

**Simulated results:** clicks were placed within about 3 ms in moderate noise. Quiet clicks in loud noise were not reported.
Before the minimum was raised from 8 to 12 clicks, 4 of 200 minutes of random sounds were wrongly taken for a metronome; all
four had 8 to 10 clicks. Reactions to a tempo change came out within one beat for delays of up to 4 beats; longer delays are
less reliable. Expect worse on real recordings.

## First real recording (2026-12-30)

Plain 4/4 at 80, meant as 20 seconds each with the click, early, then late. 30 fps, landscape.

| Check | Result |
|---|---|
| Metronome tempo | 80.0 ✔. 84 or 85 of 85 clicks heard; the audio decoder varies very slightly between runs |
| Gesture tempo | 79 on the phone, 80.8 on the Mac ✔ within 2% |
| Beats found | 72 to 74 of about 85 ✘ |
| Early and late told apart | ✘ |

- For the first 20 seconds the beats moved mostly sideways. Beats are taken from the wrist's low points, so many were missed.
- The gesture then ran further and further ahead, by about 20 to 40 seconds reaching roughly a whole beat. Half a beat early
  and half a beat late look the same when beats are paired one at a time, so the pairing slipped.
- One- or two-frame tracking glitches near the bottom of the gesture added a few false beats.

### Following the bar (0.8)

Used only when single beats can't be paired reliably. `BarPattern`:

1. describes about three bars of motion around each click as a few waves, sideways and up-and-down
2. learns the typical shape for bars of 4, 3 and 2, and follows how far it is shifted from click to click, in small steps so that
   it cannot slip by a beat
3. trusts the result only if the bars are alike (at least 0.85) and the sideways and up-and-down motion give the same timing
   (within 0.12 of a beat)

| Check | Real recording | 60 simulated minutes of meaningless movement |
|---|---|---|
| Likeness | 0.98 | mostly 0.55 to 0.7 |
| Disagreement, in beats | 0.03 to 0.04 | never below 0.14 |

On the real recording it reports up to 850 ms early from 0:25 to 0:42, then about half a beat away until the end. Whether that is
what was intended has not been confirmed.

Limits: it averages over about three bars, so short slips are smoothed out and changes under 100 ms are not reported. It cannot say
where in the shape the beat is felt. It does not time reactions to a tempo change. It is not used when the clicks mark half or
double the conducted beat.

## How the recorded-music stage works (0.10)

1. `SoundEnvelope` also measures, about 100 times a second, how strongly new sounds start in low, middle and high pitches.
2. `MusicBeatDetector` looks for the most convincing row of beats, from 40 to 208 a minute, whose spacing may drift or step. It
   does this for all pitches together and for each of the three alone.
3. A stretch counts as clear only if at least two of the three agree with the whole (0.9), beat lengths don't jump about (45 ms or
   10%), 70% of beats have a clear new sound on them, and it lasts at least 16 beats.
4. The result goes through the same `SoundComparison` as the metronome. If the music was heard two to four times faster or slower
   than the gesture, it is recounted the conductor's way, taking the beats nearest the gesture. Changes under 80 ms are not
   reported.

**Synthetic band pieces**, played by macOS's sound bank with loose timing, room echo and noise. The settings were chosen on one set;
these figures are from 128 pieces made afterwards:

| Check | Result |
|---|---|
| 80 pieces with a beat (marches, pop, chorales, tempo steps, slowing down) | Beat clear for over 80% of the piece in 77 |
| 48 without one (rubato, long chords, random notes) | 47 silent; one rubato piece called clear for 15% |
| 240 simulated performances, together, 140 ms early or 140 ms late | 226 right, 14 unclear or partly missed, none wrong |
| Reactions to a 20 to 25% tempo change, delayed by 0, 2 or 4 beats | 41 of 48 exact, 3 within two beats, 4 not reported |

The reaction rule was refined on the same tempo-step pieces, so its figure is optimistic.

**Real sound:** 19 songs were played through it for two minutes each. The tempos known beforehand came out right. Two theatre songs
with free timing were left out entirely. Six short speech clips gave no beat.

Limits: which beat of the music counts is a matter of taste, so half a beat early or late can look like together when music is
recounted. A beat felt off the note is not known to Maestra. Small, quick reactions (a few tenths of a second in all) read as "within
about a beat". None of this has met a phone microphone across a room with music and a real conductor.

## Privacy

- Videos only ever show the conductor. Live recordings may still pick up students' voices.
- Audio is analysed and kept on the phone. The app must say this where the user chooses the kind of sound, and must warn for
  live recordings that voices may be included.
- "Share a traced copy" includes the sound, so it needs the same warning.

## How it will be tested

| Stage | Proposed pass mark |
|---|---|
| Metronome | Sound tempo within 1% of the setting and gesture tempo within 2%, at slow, medium and fast tempos. Known tempo changes are found, and deliberately early and late conducting is told apart. |
| Recorded music | Tempo agrees with beats tapped by hand. A rubato passage is reported as unclear. |
| Live ensemble | The conductor agrees with the moments shown. Steady gaps are not flagged. |

Simulated clicks with known timing come first, as with the hand tracking.

## Recordings needed

For every clip: conductor only in shot, phone sideways on a tripod, 60 fps, hands and baton fully in frame, the original file
rather than a traced copy, and a note of the tempo and what happens when. Play sound through a speaker, not headphones, so the
phone can hear it.

| # | Sound | Recording | Length |
|---|---|---|---|
| 1 | Metronome | Plain 4/4 at 60, 100 and 140, one clip each | 40 s each |
| 2 | Metronome | At 80: with the click, then deliberately early, then deliberately late | 20 s of each |
| 3 | Metronome | A change from 80 to 100 part way through | 60 s |
| 4 | Metronome | Smooth, legato gestures at 80 | 40 s |
| 5 | Recorded | A steady piece with a clear beat, such as a march | 1–2 min |
| 6 | Recorded | A piece with an obvious tempo change | 1–2 min |
| 7 | Recorded | Something slow, lyrical or rubato, which should be reported as unclear | 1–2 min |
| 8 | Live | A steady passage | 2–3 min |
| 9 | Live | A passage with a planned tempo change | 2–3 min |
| 10 | Live | A slow or lyrical passage | 1–2 min |

Clips 1 and 2 are enough to start. Check the school's rules on recording students' voices before making clips 8 to 10.

## Later idea

Compare gesture size with how loud the music is.
