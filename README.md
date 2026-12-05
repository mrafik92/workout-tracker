<p align="center">
  <img src="assets/branding/icon-rounded-256.png" width="112" height="112" alt="Overload app icon">
</p>

<h1 align="center">Overload</h1>

<p align="center">
  A training log for progressive overload. Plan the program, log every set, and see the numbers go up.
</p>

<p align="center">
  <a href="https://github.com/mrafik92/workout-tracker/releases/latest">Download for Android</a>
</p>

---

Overload is a strength-training app built around one idea: lift a little more than last time. You write
the program once, and in the gym the app shows what you did last session, suggests the next target,
and runs the rest timer between sets. Everything stays on your phone. There's no account, no server
and no ads.

## Features

**Programs**
- Programs split into phases (hypertrophy, strength, deload, …), each with its own workouts and week count
- Per-exercise targets: sets, rep range, rest time, and effort as reps in reserve (RIR)
- Flash workouts for one-off sessions outside the program, with optional weekly reminders

**In the gym**
- Set-by-set logging with the last session's weight and reps next to each set
- A suggested next weight and rep target based on your recent sets
- Rest timer with sound and a notification, and a live notification for the workout in progress
- Weighted, bodyweight and timed exercises, plus supersets and circuits done in rounds
- Reorder, swap or add exercises mid-workout. An unfinished workout resumes where you left off

**Progress**
- Personal records flagged as you log them: a heavier top set, more reps at your top weight, or a longer hold
- Weekly training volume per muscle group, checked against recommended volume ranges
- Charts for every exercise (top set, estimated 1RM and volume), with an optional goal
- Challenges: set a target weight, rep count or hold time on one exercise and log attempts toward it
- Bodyweight tracking with a goal weight and a weigh-in reminder

**Daily habits**
- Daily tasks and supplements with reminders and a completion streak

**Exercise library**
- About 180 built-in exercises, each tagged with the muscles it works and its common variations
- Your own exercises alongside them. Exercises with logged history are archived, never deleted

## Install

Overload is Android-only for now. Download the APK from the
[latest release](https://github.com/mrafik92/workout-tracker/releases/latest) and open it on your phone.
You may need to allow installs from your browser or file manager first.

Each release installs as an update over the previous one and keeps your data.

## Your data

All data lives in a local database on the device. The app works fully offline and never sends your
data anywhere.

## Development

[`CLAUDE.md`](CLAUDE.md) covers the toolchain, architecture, schema-migration rules and conventions.
Design specs and implementation plans are in [`docs/`](docs/).
