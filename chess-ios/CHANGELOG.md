# yrs. chess — changelog

## Overnight summary (rounds 1–5)

**Build**: every gate green on the last code commit, 1a62c12 (perft incl. 7 Chess960 positions, `-demo coachtest`
fact-engine test, Stockfish self-check, build + 20 screenshots); its .ipa is on the `chess-ios` release.
**.ipa 1.1 MB** (1112 KB at 1a62c12; budget 60 MB). **Engine: Stockfish 11** for Hard/Extreme/coach/review, plus
the app's own Swift engine for Easy/Medium. Stockfish 18 (NNUE) was ported and measured and **not
shipped** (see Round 4 ▸ Stockfish).

**Memory per screen** (simulator, CI run for 1a62c12, MB): menu 60 · game 60 · mid 61 · clock 61 · narrow 61 ·
setup 59 · learn 63 · lesson 61 · puzzles 61 · puzzle 60 · me 59 · settings 63 · coach picker 63 · review 62 ·
review key moments 62 · explore 56 · rush 57 · chess960 62 · opening 55 · vision 56. Budget 120. Empty-app
floor 11 MB. Idle CPU 0–0.2 % (the highest, 0.2 %, while the Rush clock runs).

| Round | Done | Not done / smaller than asked |
|---|---|---|
| 1 Solid | layout fixes on every screen, clock, consistent grading, Stockfish watchdog, launch work off the main thread | — |
| 2 Engine & review | human-like Easy/Medium (Medium never drops a queen in one), Hard = Stockfish at 1800, Extreme full; human think times; fact engine + coachtest gate (20 positions); Miss grade; key moments; phase accuracy; Quick/Deep review; Explore with live eval; PGN export/import; Analysis Board | NNUE Stockfish measured, not shipped (no strength gain from the small net, 109 MB big net breaks the budget) |
| 3 Coaches | Hype, Sage, Grandpa; 49 situations × 8 lines × 3 coaches; facts-only lines, no repeats; Why? in 3 arrow steps; on-device voice (off by default); talking bots (15 lines each); pep talk | — |
| 4 Training | Puzzle Rush 3/5 min, Survival; Chess960 (bots + pass & play, perft-gated); Coordinates, find-all-checks/captures; Opening Trainer with SRS; bot-ladder crowns | 16 repertoire lines (no custom-repertoire editor); drills keep a best score only |
| 5 Look & feel | monochrome palette, type scale, hairlines, radii 12/20, ≤ 0.3 s motion, press scale, Ink & Paper themes, original sounds (141 KB), new screenshot demos, About/credits | polish judged from simulator screenshots, not on a 6s |

**Judgement calls** (details in each round)
1. Kept Stockfish 11 over Stockfish 18 small-net (≈ equal strength at fast time controls, +4 MB, +13 MB RAM, −10 % nps).
2. Hard is Stockfish at UCI_Elo 1800 (top of the asked 1600–1800 range, since SF11's Elo scale runs low).
3. Medium's guard rails: never more than 7 pawns worse than the best move, always takes a seen mate, never walks into an avoidable mate.
4. Easy/Medium score moves honestly and then "choose like a person" (softmax + rule-bound slips), instead of adding random noise to the search.
5. Coach lines are only shown when the fact engine confirms their situation; a line with an unfillable slot is skipped.
6. Coach voice off by default (ambient audio, stops when you move); talking bots on by default (text only).
7. Chess960 uses Shredder-FEN and king-takes-rook castling (the UCI_Chess960 encoding); rematch keeps the position, New game deals a new one; no opening book in 960.
8. No hints or solutions during Puzzle Rush or Survival.
9. Semantic colours (move grades, gold, danger) survive the monochrome pass; everything decorative went grey.
10. Celebration pops (grade badge, result card) are skipped in Low Power Mode or when the phone is hot, along with shorter searches and no pre-analysis.
11. Tab-bar labels stay at the iOS-standard 10 pt, the one exception to the type scale.
12. "Claim draw" was removed in round 1: threefold repetition and the 50-move rule end the game automatically.

**Phone test checklist (iPhone 6s, TrollStore)**
1. Install the .ipa from the `chess-ios` release; cold launch to the Play tab in under ~1.5 s.
2. Play Pip and Rook a few moves each: replies come in 1–2 s, a thinking indicator shows, and the bot says a line now and then.
3. Play Titan (Extreme): each move arrives within ~2 s; the phone doesn't get hot after 10 moves.
4. Hang a piece with the coach on: the warning appears, then tap **Why?** three times (arrows step by step), then **Take back**.
5. Settings ▸ Your coach: switch to Grandpa and Hype; their lines change in tone. Turn on Coach voice with music playing: speech mixes in and stops when you move.
6. Finish a game, open Game Review: key moments, grade marks in the move list, ⋯ ▸ Deep analysis, Explore, Share PGN.
7. Copy a PGN (e.g. from Notes), Play ▸ Analysis Board ▸ Paste: the game opens in review.
8. Puzzles ▸ Puzzle Rush 3 min: the clock runs, three wrong moves end the run, and the best score is saved.
9. Play ▸ Bot ▸ Chess960 on: an odd back rank appears; castle both ways once (king onto its rook square).
10. Learn ▸ Opening Trainer (one line twice), Coordinates (30 s); then turn on Low Power Mode and check the bot still plays and nothing pops.

---


Newest round at the bottom. Every round is committed, pushed, built on CI (perft gate + screenshots)
and the screenshots are looked at before the round is called done.

---

## Round 1 — make it solid  (commit 4e65fff, CI green)

**What changed**
- Lesson screenshot no longer black. Launch work that ran on the main thread (counting the puzzle bank,
  drawing every lesson thumbnail) moved off it or got spread over several run-loop turns; the lesson demo
  animation now plays twice and stops instead of looping forever. The app writes `firstframe.txt` in demo
  mode and `screens.sh` retries a screenshot that comes back blank (≤ 40 KB).
- A finished game is recorded exactly once (`Game.recorded`, saved with the game). Undo after the end puts
  the normal toolbar back (Undo / Hint / Threat / Flip).
- Coach bubble never grows past the space it's given: the board takes `floor(min(W, maxBoard)/8)*8`, the
  bubble gets the rest (min 78 pt), the text steps down 15 → 12 pt to fit and truncates as a last resort.
  Checked at 375×667 (`mid`, `clock`) and in a 320×568 window (`narrow`).
- Game endings carry the real reason everywhere (checkmate, resignation, flag, flag-vs-insufficient-material
  draw, stalemate, threefold, fifty-move, insufficient material, agreed draw) via one `GameEnd` type.
- Stockfish watchdog: if an answer doesn't arrive within movetime + 2.5 s, it does a full reset handshake
  (stop → drain → ucinewgame → options → isready/readyok within 4 s) and retries the search once. Only if that
  fails does it mark Stockfish unhealthy and fall back to the Swift engine.
- Pass & play: "Agree to a draw" and "<Side> resigns" in the menu, and its own setup screen (time control).
- "New game" keeps the current settings (bot, colour, coach, time control); "Rematch" swaps colours.
- Lessons, puzzles and review retries use the same promotion picker as games (`pickMove`).
- Coach grading: both sides of a move are analysed at the same fixed depth (12, or 9 in Low Power Mode /
  hot phone) in one engine job, so a grade waits for the "before" analysis and doesn't depend on speed.
  Results are cached by position (first five FEN fields).
- Game clock: untimed, 1+0, 3+2, 5+0, 10+0, 15+10, 30+0. The bot spends from its own clock
  (≈ left/30 + 0.7×increment), the low-time warning fires once per side (sound + haptic), running out of time
  ends the game, and a single one-shot timer is rescheduled only for the next visible change (whole seconds
  above 20 s, tenths below) — no timer exists while no clock is running.
- Search caps everywhere: every Swift search has a time cap and a node cap; Stockfish searches send
  `movetime`, `depth` and `nodes` together. Swift transposition table cut from 16 MB to 4 MB.
- Sounds: nine original synthesized `.caf` sounds (137.5 KB total), haptics via system sound IDs (works on 6s).

**Decisions**
- After undoing a finished game, the first result stands in your stats (recorded once, never twice).
- Timed games have no undo and no take-backs (as in real clock games); Hint/Threat stay.
- The clock pauses when the app goes to the background or you leave the game screen.
- "Claim draw" was removed: threefold repetition and the fifty-move rule already end the game automatically
  with the right reason, so the menu item could never do anything.
- A true process restart of Stockfish is impossible (it's linked in, one process), so the watchdog does a
  reset handshake instead — same effect for a stuck search.
- Flag when the opponent can't possibly mate = draw (FIDE rule).
- Bot draw offers: the bot accepts only if it's clearly worse (< −1.5) or it's level after move 40.

**Numbers (CI, iPhone SE 2nd gen simulator, iOS 26.5)**
- .ipa 1008 KB (program 968 KB).
- Memory: menu 56 MB, game 57, mid-game 58, clock game 58, narrow 58, setup 56, learn 59, lesson 57,
  puzzles 59, puzzle 57, me 56, settings 58, review 58. Empty-app floor 11 MB.
- Idle CPU 0 % everywhere except the running clock (0.2 %, it's ticking) and lesson (0.1 %, demo finishing).
- Main thread free 167–358 ms after launch on every screen. Stockfish self-check OK (e7e5, 0.30 s).

**Left / next**
- Bot setup screen: the tab bar covered the time-control chips (seen in `setup.png`) — fixed in Round 2.
- First-frame timing on a real 6s is still unmeasured (the simulator is much faster).

---

## Round 2 — engine, human bots, coach facts, review  (commits 0fd7ef5 → e4c882b; first green build 829ea4c)

**What changed**
- **Coach fact engine** (`Facts.swift`, pure Swift): hanging pieces, the opponent's threat, forks, pins,
  skewers, discovered attacks, mate-in-one threats, material, king safety, what the best move wins and what
  the played move allowed. `-demo coachtest` runs 20 known positions and CI fails unless all pass, like perft.
- **Human-like Easy (Pip) and Medium (Rook)** on the app's own engine. They score every move honestly
  (noise-free search; exact scores within 8 pawns of the best) and then choose like a person: a softmax
  over near-best moves, plus rule-bound mistakes. Easy sometimes grabs the "natural" move (a capture, a
  pawn push) or plays loosely; Medium makes occasional 0.5–1.5-pawn inaccuracies but never drops ~a queen,
  never misses a mate in one and never walks into a mate it could avoid. In a 6-game local match Medium beat
  Easy 6–0 (the first version lost 1–3 because alpha-beta bounds made bad moves look equal — fixed).
- **Think time** depends on the position: recaptures and the first moves are quick, sharp positions slower.
- **Miss** grade: an inaccuracy or mistake where the best move would have won material or mated.
- **Review**: tappable move list with grade icons; 3–5 key moments chosen by the biggest swings in winning
  chances; accuracy per phase (opening / middlegame / endgame); **Deep analysis** (depth 15, 11 when hot or
  in Low Power Mode) from the ⋯ menu; **Explore** from any position with a live evaluation and best-move
  arrow; Share/Copy PGN, Copy FEN, GIF.
- **PGN**: export (seven-tag roster, SAN, wrapped at 80) and forgiving import (comments, variations, NAGs,
  tags on one line, 0-0, e.p.). **Analysis Board** on the Play tab opens a copied PGN (full review) or FEN
  (explore). The clipboard is read only when you tap Paste.

**Decisions**
- Medium's floor is "never lose more than 7 pawns versus the best move": that rules out hanging the queen
  in one without making it a perfect player.
- Key moments are swings in win %, not just blunders, so a quiet game still gets 3 stops.
- The opening phase ends at move 12 or once ~12 points of pieces have been traded; the endgame starts
  when both sides have ≤ 13 points of pieces (or queens off with ≤ 10 each).

## Round 3 — coaches with a voice  (b959a33 → e4c882b; first green build 829ea4c)

**What changed**
- Three original coaches — **Hype** (loud, loyal), **Sage** (calm, one idea at a time), **Grandpa**
  (grumbles, proud anyway). Picked in Settings ▸ Your coach.
- `Data/coach_lines.json`: 49 situations × 8 lines × 3 coaches (1,176 lines) + 15 lines for each bot.
  A line is used only for a situation the fact engine actually found, its {slots} are filled from the
  facts (a line whose slots can't all be filled is skipped), and the same line never repeats back to back.
- **Why?** pill after a mistake: step 1 their reply (red arrow), step 2 what it then attacks, step 3 the
  better move on the board as it was (green arrow).
- **Coach voice** (off by default): on-device AVSpeechSynthesizer, ambient audio session (mixes with music,
  respects the silent switch), SAN read as words ("knight takes e5, check"), stops the moment you move.
- **Talking bots** (on by default, toggle in Settings): greeting, reacting to your strong moves, noticing
  their own blunder (eval drop ≥ 2 pawns), saying when they feel winning or losing, and an after-game line.
  The bubble fades in, stays 2.5 s, fades out (opacity only); at most one line every 4 plies.
- **Pep talk** from your coach on the result card after a bot game.

**Decisions**
- Sage is the default coach (clearest for learners). Lines were written fresh for these characters; none
  imitate a real person's name, catchphrase or voice.
- Bot speech bubbles hang off the bot's player card and fade by themselves; they never block taps.

## Round 4 — more ways to train  (1f1d6e3; green at 829ea4c)

**What changed**
- **Puzzle Rush** (3 or 5 minutes, three strikes, harder after every solve) and **Survival** (no clock,
  three lives). Best scores are kept. No hints or solutions mid-run.
- **Chess960** against every bot and in pass & play. Shredder-FEN castling, king-onto-rook castling
  (the same encoding Stockfish's UCI_Chess960 uses), Stockfish switched into 960 mode, no opening book.
  The board model handles any king/rook files; **seven 960 perft positions** (to depth 3–4) were added to
  the perft gate and pass, along with the hash-consistency walk. Rematch keeps the start position with
  colours swapped; New game deals a fresh one of the 960.
- **Opening Trainer**: 16 repertoire lines (6 as White, 10 as Black, 12–16 plies each, every move checked
  with python-chess and each line ending on a named position in the openings table), learned once with
  arrows, then played from memory on a spaced-repetition schedule (1 → 3 → 7.5 → … days; a slip resets
  to 1 day).
- **Vision drills**: Coordinates (30 s, name-the-square, orientation alternates) and Find All Checks /
  Find All Captures (puzzle positions with 2–8 answers; "Done" shows what you missed).
- **Bot ladder**: a crown on each bot you've beaten, your W–L–D on its card, and "Next" on the Me tab.

**Numbers (CI run for 829ea4c, simulator; all four gates green: perft incl. 960, coachtest, Stockfish self-check, build)**
- .ipa 1108 KB (program 1136 KB). Rounds 2–4 added ~100 KB.
- Memory per screen: menu 60, game 61, mid 61, clock 61, narrow 61, setup 60, learn 63, lesson 62, puzzles 63,
  puzzle 60, me 59, settings 63, review 62, reviewkey 62, explore 59, rush 60, chess960 65, opening 58,
  vision 56 MB (floor for an empty app: 11 MB). All far under the 120 MB budget.
- Idle CPU 0% everywhere except screens with a running clock (clock 0.2%, rush 0.2%) and the lesson
  diagram (0.1%).
- Screenshots checked: chess960 (QNRBBNKR start, "Rook · 960" title), opening trainer (arrow on the first
  book move), find-all-checks, Puzzle Rush (clock and score pill, board flipped for Black), review with key
  moments and grade marks in the move list, Explore (mate shown with best-move arrow), settings (7 themes).
  Two small issues fixed in round 5: Explore read "Eval White mates in 1", and the coach picker had no
  screenshot.

**What's left (Round 4)**
- Opening trainer has 16 lines; more lines and a "build your own repertoire" editor are Next.
- Vision drills don't keep a history or chart yet.

### Stockfish: NNUE evaluated, Stockfish 11 kept

A full port of **Stockfish 18** (the newest release with a small net; Stockfish 19 ships only one 98.5 MB
net) was built and tested on Linux x86 and on aarch64 under emulation: small net embedded (3.5 MB), big net
removed, pawn history cut 8× to save 14 MB, same C bridge API. All bridge tests pass (time and node caps,
stop, mate, no-move positions). Measured against the Stockfish 11 build the app ships:

| | Stockfish 11 | Stockfish 18 (small net) |
|---|---|---|
| nps (`bench`, 1 thread) | 1.85 M | 1.68 M |
| peak memory, 16 MB hash | 42 MB | 55 MB (≈40 MB estimated on iOS) |
| binary, stripped | 0.36 MB | 4.2 MB |
| score vs SF11, 0.1 s/move | — | 54% over 96 games (40% and 46% in smaller runs) |

**Decision: keep Stockfish 11.** The small net alone is trained for lopsided positions and is not a real
upgrade (full SF18 with both nets scores 94% against SF11, but its 109 MB net breaks the 60 MB .ipa budget
and the 2 GB 6s memory budget). Shipping 4 MB and ~13 MB more RAM for no clear strength gain on an A9 is the
wrong trade. The port is kept outside the repo; see Next.

## Round 5 — look and feel  (this commit)

**What changed**
- **Monochrome UI**: true black, greys for every former decorative colour (blue/purple/teal/orange), one
  green accent. Grade colours, gold (crowns, streaks) and danger red stay — they carry meaning.
- **Type scale** snapped to 34 / 20 / 15–17 / 12–13 (large titles 34, card titles 20, body 15–17,
  captions 12–13). Clocks, scores and counters use tabular digits (`sfNum`).
- **Hairlines** (1 physical pixel) for every border and divider; **corner radii** snap to 12 (controls,
  chips) or 20 (cards, panels); 16 pt side margins.
- **Motion**: board moves 0.17–0.30 s by the "Piece glide" setting, grade badge pops on a stiff 0.25 s
  spring, buttons press to 97 % scale, result card 0.3 s; nothing slower than 0.3 s (the lesson board was
  0.42 s). Only transform and opacity animate; nothing that moves has a blur or shadow.
- **Themes**: two new board themes, **Ink** (cool greys) and **Paper** (warm off-white), for 7 in all.
- **Sounds**: already the app's own synthesized CAFs (Tools/make_sounds.py), 9 files, 141 KB in total.
- Explore shows "White mates in 1" instead of "Eval White mates in 1".
- New screenshot demo `coach` (Settings scrolled to the coach picker).
- App.swift header and Settings ▸ About rewritten: engine roles, original coach/bot lines, repertoire and
  sounds credited.

**Decisions**
- The tab bar labels stay at 10 pt (the iOS standard for that bar), the one exception to the type scale.
- Coach voice stays **off** by default and talking bots **on**: speech is opt-in, text bubbles are quiet.

**What's left**
- A screen-by-screen polish pass was done from the screenshots, not on the phone; anything that only shows on
  a real 6s (touch feel, glide speed on A9) is on the checklist above.

**Verified (CI run for 1a62c12)**: perft ALL PASS, COACHTEST ALL PASS, Stockfish self-check OK; 20
screenshots looked at, including the new coach picker (Hype / Sage / Grandpa shown with Sage selected) and Explore
("White mates in 1 · depth 12, Best: Qxf7#"). The .ipa is 1112 KB.
