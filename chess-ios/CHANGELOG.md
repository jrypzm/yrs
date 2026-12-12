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
