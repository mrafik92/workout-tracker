# Active session design sources

The approved screens for `docs/specs/2026-12-04-active-session-phone-stays-down.md`, exported from the
design canvas (<https://claude.ai/artifact/Mucq7sVKaY6Dc1ZRByMWjj>, private to the repo owner).

Each file is one 390 × 844 screen written as HTML with inline styles. **Read them as the measured
design**: every size, weight, colour, gap and string is in the markup. They do not open correctly in
a browser on their own (the canvas runtime `support.js` and the `/_blob/…` figure images are not in
the repo).

| File | Screen | Spec section |
|---|---|---|
| `lift.html` | Lift, a weighted set | §4 Lift |
| `rest.html` | Rest between sets, with the RIR row | §4 Rest |
| `rest-new-best.html` | Rest after a new best | §4 Rest, new best |
| `rest-next-exercise.html` | Rest before a different exercise | §4 Rest before the next exercise |
| `set-up.html` | Set up for the next exercise | §4 Set up |
| `hold.html` | Timed hold in progress | §4 Hold |
| `circuit.html` | Circuit round, bodyweight | §4 Circuit |
| `plan.html` | The plan sheet | §4 The plan |
| `finish.html` | Workout summary | §4 Finish |
| `notification.html` | Rest notification | §4 Notification |
| `prototype.html` | Working lift → rest → set up → finish loop | §3, §7 |

`prototype.html` is the reference for two behaviours: the stage rules (its `done()`, `startNext()`
and `ready()` methods) and the text flip (the rest and set-up views are drawn twice, and the second
copy is clipped to the level).

Sizes are logical pixels and map one to one to Flutter. Numerals are Barlow Condensed 700; all other
text is Inter. Colours are the tokens in spec §6.
