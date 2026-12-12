# yrs. chess — changelog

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

## Round 2 — engine, human bots, coach facts, review  (commits 0fd7ef5 → b959a33 → e4c882b → …)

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

## Round 3 — coaches with a voice  (b959a33, e4c882b)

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

## Round 4 — more ways to train  (…)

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
