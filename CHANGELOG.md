# Changelog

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
