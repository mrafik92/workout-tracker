# Session Ready design sources

The approved screens for `docs/specs/2026-12-05-session-ready-and-motion.md`, exported from the
design canvas (<https://claude.ai/artifact/Mucq7sVKaY6Dc1ZRByMWjj>, the owner's).

| File | Screen | Spec section |
|---|---|---|
| `ready.html` | Ready, a workout that has not started | §3 |
| `ready-resume.html` | Ready, a paused workout | §3 "Resuming" |

Each file is one 390 × 844 screen written as HTML with inline styles. Read them as the measured
design: every size, weight, colour, gap and string is in the markup. They do not open correctly in a
browser on their own (the canvas runtime and the `/_blob/…` figure images are not in the repo).
Colours are the session tokens of `docs/specs/2026-12-04-active-session-phone-stays-down.md` §6; the
red of "Discard workout" is the session theme's `danger`.

There is no design file for the motion. It is specified in spec §4 and §5 and tuned on a device in
ticket R8.
