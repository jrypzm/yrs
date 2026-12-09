# Data credits

## puzzles.tsv — Lichess puzzle database
- Source: https://database.lichess.org/ (file `lichess_db_puzzle.csv.zst`)
- License: CC0 (public domain dedication).
- Downloaded: 2026-12-09. Source page stated 6,217,718 puzzles, "last updated on 2026-12-02".
- 3,848 puzzles selected (popularity >= 80, plays >= 500, rating deviation <= 90, 2–8 moves),
  ratings 500–2599. Moves and themes are unchanged from the source.
- Puzzle ids are kept, so each puzzle can be found at `https://lichess.org/training/<id>`.

## openings.tsv — lichess-org/chess-openings
- Source: https://github.com/lichess-org/chess-openings (`a.tsv` … `e.tsv`, master branch)
- License: CC0 (public domain dedication).
- Downloaded: 2026-12-09.
- Each line is keyed by the first three FEN fields (placement, side to move, castling)
  of the position reached by the opening's PGN; ECO code and name are unchanged.
