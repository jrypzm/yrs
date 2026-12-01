# legato

A quiet, local-first typing desk for Omarchy: fast tests like MonkeyType, a
per-key adaptive trainer, and a real coach that diagnoses your hands, teaches
the technique finger by finger, and always names the next useful drill. The
long game is a 150 WPM personal record — pursued honestly, never promised.

```
time 15 30 60 120   words 10 25 50   text · punct · numbers · symbols · code
```

## What it does

- **Clean timed tests.** 15/30/60/120 second runs or 10/25/50 word runs. The
  clock starts on the first key. A ghost
  pace caret can glide at your target WPM to pull you forward, and blind mode
  hides the live numbers when you want to type by feel. Everything is a command
  away on `Esc`.
- **Choose what you type.** One content switch on the test bar (and in the `Esc`
  menu and Progress settings) picks the material: plain **text**, text with
  **punctuation**, text with **numbers**, text with **symbols**, or a **code**
  drill. It is ordinary prose by default — nothing forces code on you — and the
  choice is remembered.
- **Honest results.** Big WPM, raw WPM, accuracy, consistency, a per-second
  speed chart, and at most three things worth fixing.
- **A real course.** 29 lessons in six stages: posture and home row, every
  reach, real text with Shift and punctuation, rhythm and chunking, then speed
  and endurance. Each lesson explains why it matters and plays an animated demo:
  colour-coded hands where the exact finger lifts and reaches while, on a live
  keyboard above, a dashed guide runs from its home key to the target and the
  key depresses and glows in that finger's colour. The next lesson opens only
  when the accuracy gate is met.
- **A diagnosis, not a quiz.** Four short tests measure the home row, the risky
  reaches, real text and a speed burst. The coach turns every test into per-finger
  speed, accuracy and hesitation data, finds the actual bottleneck, and
  prescribes the lesson or drill that repairs it.
- **It reads how you type.** A "How you type" panel scores your technique and
  says it plainly: which hand lags, whether same-finger pairs stall you, the
  keys you still hunt for, and the shape of your mistakes (same-finger slips,
  neighbour slips or hand mix-ups) — inferred from every keystroke, never a camera.
- **One next action.** The coach reads accuracy, consistency, per-key speed,
  weak-key error rates and your record history, then recommends a drill — not
  a dashboard of choices.
- **Per-key training with mastery.** Every test updates an exponential moving
  average per key; keys earn a 0–5 mastery as they become fast and clean, and
  the progress screen counts how many of the 26 you own. Drills pull real words
  around your slowest keys; chunk drills train common bigrams and trigrams; and
  keys that were fast once but have slipped resurface for a short spaced review.
- **A road to 150.** The course builds accuracy first, then rhythm, then holds
  you to 80 / 100 / 150 WPM at the pressure, endurance and record lessons. The
  progress screen shows the trend, practice calendar, keyboard heatmap, weak
  keys, PB book and recent runs.
- **Extra ways to practice (all opt-in, all on `Esc`).** Type your own pasted
  text, a random quote, or a Zen run with no timer or fail state (end it whenever
  you like with `Enter`); after any run, "Retry misses" builds a drill from
  exactly the keys you fumbled. Optional constraints — stop-on-error (the cursor waits until
  you hit the right key), confidence mode (no Backspace), a live on-screen
  keyboard that lights the next key, and gentle break reminders — none of which
  change the normal test unless you turn them on.
- **Local by design.** SQLite only, no accounts, no network. Export everything
  to JSON whenever you want.
- **Native and quiet.** Qt 6 / QML, one binary, 100% keyboard-first, follows
  the Omarchy accent and Hyprland window rounding live. Finger colours use the
  colour-blind-safe Okabe–Ito palette with a number on every fingertip, and a
  reduce-motion switch (in the `Esc` menu) stills the animation for anyone who
  wants it calm.

## Screens

| Screen | What is there |
| --- | --- |
| Test | Mode pills, the three-line typing surface, live WPM/accuracy, one recommended drill |
| Results | WPM hero, raw/accuracy/consistency, per-second chart, three fix cards, next drill |
| Coach | Plan and Diagnosis tabs: the 29-lesson course, animated finger demonstrations, pass gates, per-finger profile, ranked diagnoses, one prescription |
| Progress | Road to 150, metrics, 60-day trend, weak keys, keyboard heatmap, calendar, recent runs, settings |

## Keys

| Key | Action |
| --- | --- |
| any printable key | type (starts the clock) |
| Space | next word |
| Backspace | correct the current word, then the previous one |
| Tab | restart the current test |
| Esc | command palette (pauses a run; paused runs cannot set a PB) |
| F1 | help and metric definitions |
| Enter | next drill on results, back to the test on progress, start the selected lesson on the coach |
| ↑ / ↓ | previous / next lesson while the coach is open |
| ← / → | previous / next stage while the coach is open |
| D | run the diagnostic from the coach |
| Ctrl+Q | quit |
| Ctrl+E | export history |

Plain `q` and `?` stay available to the test; quitting is only `Ctrl+Q`.

## Build, run, test

Requirements: Qt 6 (`qt6-base`, `qt6-declarative`, `qt6-wayland`), `qmake6`,
`g++`, `make`. JetBrains Mono (the typing grid) is bundled into the binary, so
nothing else needs installing — the app renders the same on a machine that has
never seen the font.

```sh
./bin/build
./bin/run
./bin/test
```

`./bin/build` produces `build/legato`. `./bin/test` builds and runs the Qt Test
suite offscreen against the real metrics, engine, word list, trainer, coach,
SQLite store, theme watcher and translator.

### Cross-platform build (CMake)

The same sources build on Linux, Windows and macOS with CMake:

```sh
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build
```

The Omarchy accent and Hyprland rounding are followed live on Linux only;
elsewhere the app uses its built-in accent, so it looks and runs the same.

## Install for the desktop launcher

```sh
./bin/install
```

This builds the app and installs it under `~/.local`: the binary in
`~/.local/bin`, the desktop entry in `~/.local/share/applications` and the SVG
icon in `~/.local/share/icons`. No password is needed, and `legato` appears in
the Omarchy launcher immediately.

For a system-wide Arch package (needs an administrator), use the PKGBUILD:

```sh
LEGATO_SYSTEM_INSTALL=1 ./bin/install
```

## Windows

legato runs natively on Windows (Qt 6, no WSL, no translation layer).

**Download.** Every push builds a portable Windows x64 package in CI. Grab
`legato-windows-x64.zip` from the **legato-windows** release (or from the
Actions run's artifacts), unzip it anywhere, and run `legato.exe` — the Qt
runtime is packaged alongside it, so there is nothing to install. Your data
lives under `%LOCALAPPDATA%\legato`, and **Export data** writes to your
Documents folder.

**Build it yourself.** With Qt 6 for MSVC installed:

```powershell
cmake -S legato -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build --config Release
windeployqt --qmldir legato\src build\Release\legato.exe
```

The CI recipe is `.github/workflows/legato-windows.yml`.

## How the numbers are defined

- **WPM**: correct characters (including correct separating spaces) / 5 /
  minutes. A wrong character never earns speed.
- **Raw WPM**: every printable keystroke / 5 / minutes.
- **Accuracy**: first-attempt correct keystrokes / all keystrokes.
- **Consistency**: the coefficient of variation of per-second WPM passed
  through the same tanh curve MonkeyType uses, so steady hands score near 100.
- **Pause**: a paused run is stored but marked invalid and cannot set a PB.

## The course

The coach is a sequence, not a menu. Stages unlock in order, and a lesson passes
on a measurable gate rather than on time spent:

| Stage | Lessons | What it fixes |
| --- | --- | --- |
| 1. Home row | setup, home, edit keys, G/H, home-row words | posture, anchor, F and J, Space/Backspace, returns |
| 2. Top row | E/I, R/U, T/Y, W/O, Q/P, flow | one-finger reaches without hand drift |
| 3. Bottom row | C/comma, V/N, B/M, X/period, Z/slash, alphabet | the awkward downward reaches |
| 4. Real text | Shift, punctuation, numbers, symbols | capitals and the full keyboard |
| 5. Rhythm | common words, bigrams/trigrams, look-ahead, weak keys | chunking instead of letter-by-letter |
| 6. Speed | bursts, 80 WPM pressure, endurance, the 150 attempt | holding a higher gear cleanly |

Most lessons pass at 97% accuracy; later lessons ask for 98%. Speed is a gate
only at pressure (80 WPM), endurance (100 WPM) and the record attempt (150 WPM).
The `aimWpm` shown on a lesson is a star target, never a lock.

## The diagnosis

Before the course can adapt, it has to see the hands move. The four-step
diagnostic takes about two minutes:

1. **Home row baseline** — 30s, only the anchor keys.
2. **Reach and return** — 30s, forcing T/Y and B/M.
3. **Real text** — 45s, capitals, punctuation and ordinary words.
4. **Speed burst** — 15s, common words at full pace.

Every test, diagnostic or not, feeds the same local model: per-key timing and
misses, per-finger aggregates, the most frequent wrong-key pairs (`expected>typed`),
and slow bigram transitions. The Diagnosis tab shows the finger profile, a ranked
list of what costs you the most, and a prescription linked to the exact lesson
that repairs it. If that lesson is still locked, the coach starts a focused drill
on the same keys instead, so the advice is always actionable.

## How the next drill is chosen

Outside the course, the one-line recommendation on the test and results screens
is deliberately conservative, in this order:

1. No tests yet → take a baseline.
2. Accuracy below 97% → accuracy reset; slow down until clean.
3. A weak-key score above 1.15 → a focused drill on the three slowest keys.
4. Consistency below 75 → chunk drills on common transitions.
5. No personal best in 14 days → speed bursts at 110%, then a 60-second test.
6. Level 120+ → endurance at pace.
7. Otherwise → chase the next gate with a 60-second test.

The daily plan is built from the same recommendation and always fits the chosen
session length (15/25/45/60 minutes). Progress is gated by accuracy, never by
volume alone.

## The 150 WPM contract

150 WPM is roughly the top 0.1% of typists. Nothing here promises it, and no
course can guarantee it: hand anatomy, practice history and the time you can
give it all matter. What the app does promise is the complete best-effort path
and one honest next step at every point — clean input first, then rhythm, then
speed, then endurance, with the record attempt last. If a recommendation is
wrong, the history is yours to inspect and export.

## Storage

The database lives at the standard XDG app-data location (on Omarchy:
`~/.local/share/legato/legato.db`). Settings, tests, per-test key samples and
per-key totals are stored there. **Export data** writes a timestamped JSON file
to `~/Documents/`. **Reset history** clears tests and key totals but keeps
settings.

## Architecture

```
src/
  metrics.*        pure WPM / accuracy / consistency math
  wordlist.*       frequency list, real-word generation, trigram fallback, chunks
  typingengine.*   test state machine, timing, per-key samples, results
  trainer.*        per-key EMA, weakness, unlocking, drill generation
  statsstore.*     SQLite schema, PBs, summary, trend, calendar, settings
  coach.*          level, gate, recommendation and daily session
  curriculum.*     29-lesson course, pass gates, drills, placement, finger hints
  diagnostics.*    per-finger profile, mistake pairs, bigrams, diagnostic flow
  keymap.h         one shared key -> finger -> Shift-hand map
  backend.*        orchestration and the QML-facing API
  typingview.*     QQuickPaintedItem three-line renderer
  theme.*          live Omarchy accent + Hyprland radius
  translator.*     live Omarchy language and plural catalogs
  Main.qml         window, key handling, palette, help
  components/      buttons, cards, charts, keyboard map, overlays
  screens/         test, results, coach, progress
tests/             Qt Test suite
pkgbuild/          PKGBUILD, .desktop, icon
```

## License

MIT. Theme, rounding and language watchers are adapted from Omacut and
Monologue (MIT, David Heinemeier Hansson). The English word list is from
`first20hours/google-10000-english` (Apache-2.0). JetBrains Mono, bundled for
the typing grid, is by JetBrains; its license travels with the font files in
`src/fonts/LICENSE-JetBrainsMono.txt`.
