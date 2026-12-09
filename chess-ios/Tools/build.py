"""Builds /home/user/Nrw/chess-ios/Data/lessons.json from the lesson definitions below.
Demo/try lines are given in SAN for readability and converted to UCI with python-chess."""
import json
import os
import chess

OUT = "/home/user/Nrw/chess-ios/Data/lessons.json"
START = chess.STARTING_FEN

CM, BC, TA, OT, EG = "Checkmate patterns", "Basic checkmates", "Tactics", "Opening traps", "Endgame essentials"


def fen_after(san_line, fen=START):
    b = chess.Board(fen)
    for s in san_line.split():
        b.push_san(s)
    return b.fen()


def to_uci(fen, san_line):
    b = chess.Board(fen)
    out = []
    for s in san_line.split():
        m = b.parse_san(s)
        out.append(m.uci())
        b.push(m)
    return out


L = []


def lesson(id, cat, title, summary, explain, fen, line, notes, tfen, tline, prompt, theme, arrows=None, marks=None):
    L.append(dict(id=id, cat=cat, title=title, summary=summary, explain=explain, fen=fen,
                  moves=to_uci(fen, line), notes=notes, arrows=arrows or [], marks=marks or [],
                  **{"try": dict(fen=tfen, moves=to_uci(tfen, tline), prompt=prompt)}, theme=theme))


# ---------------------------------------------------------------- Checkmate patterns
lesson("back-rank", CM, "Back-Rank Mate", "A rook or queen mates a king trapped by its own pawns",
       ["When a castled king still has its pawns on f7, g7 and h7, those pawns become a wall. A rook or queen that reaches the back rank can deliver mate because the king has no square to step to.",
        "Watch for it whenever the back rank is guarded by only one piece. Doubling rooks, or trading off the single defender, often breaks through.",
        "To protect yourself, make 'luft': a quiet pawn move such as h3 or g3 gives your king an escape square."],
       "2r3k1/pp3ppp/q7/8/8/8/PP1R1PPP/3R2K1 w - - 0 1", "Rd8+ Rxd8 Rxd8#",
       ["Rd8+! White offers a rook on the back rank. Black's king is walled in by its own pawns.",
        "Rxd8 Black has to capture, or the rook simply mates.",
        "Rxd8# The second rook recaptures with check. The king has no air: checkmate."],
       "4r1k1/pp1q1ppp/8/8/8/8/PP2RPPP/4R1K1 w - - 0 1", "Rxe8+ Qxe8 Rxe8#",
       "White to move — mate in 2", "backRankMate", arrows=[["d2", "d8"], ["d1", "d8"]], marks=["g8"])

lesson("smothered", CM, "Smothered Mate", "A lone knight mates a king boxed in by its own men",
       ["A smothered mate is delivered by a knight against a king that is completely surrounded by its own pieces, so it cannot move away from the check.",
        "The classic way to set it up is Philidor's Legacy: knight checks, double check, then a queen sacrifice on g8 forces a rook onto g8 to smother its own king.",
        "Look for it when the enemy king sits in the corner with pawns on g7 and h7 and a rook nearby."],
       "3qr2k/pp4pp/8/6N1/2Q5/8/PP4PP/5RK1 w - - 0 1", "Nf7+ Kg8 Nh6+ Kh8 Qg8+ Rxg8 Nf7#",
       ["Nf7+ The knight checks. The king can't take it because the queen on c4 guards f7.",
        "Kg8 The only move: g7 and h7 are blocked by Black's own pawns.",
        "Nh6+ Double check! The knight checks, and the queen on c4 now checks along the diagonal too.",
        "Kh8 The king must move. f8 is covered by the rook on f1, so h8 is the only square.",
        "Qg8+!! The famous queen sacrifice. The knight guards g8, so the king can't take.",
        "Rxg8 Black has to capture with the rook, and now the king is walled in by its own pieces.",
        "Nf7# Smothered mate! The king is surrounded by its own rook and pawns."],
       "r4r1k/pp4pp/2n4N/3Q4/8/8/PP3PPP/6K1 w - - 0 1", "Qg8+ Rxg8 Nf7#",
       "White to move — mate in 2", "smotheredMate", arrows=[["g5", "f7"], ["c4", "g8"]], marks=["h8"])

lesson("anastasia", CM, "Anastasia's Mate", "Knight on e7 plus a rook or queen on the h-file",
       ["In Anastasia's mate a knight on e7 controls g8 and g6, while a rook or queen gives check along the h-file. The king is trapped between the board edge and its own g7 pawn.",
        "A typical way in is a knight check on e7 followed by a sacrifice on h7 to drag the king onto the open h-file.",
        "The pattern is named after the 1803 novel 'Anastasia und das Schachspiel'."],
       "5rk1/pp3ppp/8/5N1Q/8/4R3/qP3PPP/6K1 w - - 0 1", "Ne7+ Kh8 Qxh7+ Kxh7 Rh3#",
       ["Ne7+ The knight checks and takes away g8 and g6, the key squares around the corner.",
        "Kh8 Forced: f8 is blocked by Black's own rook.",
        "Qxh7+!! A queen sacrifice to drag the king onto the h-file.",
        "Kxh7 The king has to take.",
        "Rh3# The rook swings over. The knight covers g6 and g8 and the g7 pawn blocks the rest."],
       "5r1k/pp2Nppp/8/8/4Q3/3R4/PPq2PPP/6K1 w - - 0 1", "Qxh7+ Kxh7 Rh3#",
       "White to move — mate in 2", "anastasiaMate", arrows=[["f5", "e7"], ["h5", "h7"]], marks=["h7"])

lesson("arabian", CM, "Arabian Mate", "Rook and knight team up in the corner",
       ["The Arabian mate is one of the oldest known patterns. A rook checks the king in the corner from the next square, and a knight two squares away guards the rook and covers the last escape square.",
        "The most common setup is a knight on f6 with the rook arriving on h7 (or g8 against a king on h8).",
        "When the enemy king is in the corner and your knight reaches f6, ask whether your rook can reach the 7th rank."],
       "r4bk1/1R5p/p7/8/4N3/8/5PPP/6K1 w - - 0 1", "Nf6+ Kh8 Rxh7#",
       ["Nf6+ The knight checks and also guards h7 and g8.",
        "Kh8 The only move: g7 is covered by the rook and f8 is blocked by Black's bishop.",
        "Rxh7# The rook mates in the corner. The knight protects it and covers g8."],
       "r6k/pp1R4/7p/8/6N1/8/5PPP/6K1 w - - 0 1", "Nf6 Rf8 Rh7#",
       "White to move — mate in 2", "arabianMate", arrows=[["e4", "f6"], ["b7", "h7"]], marks=["h8"])

lesson("boden", CM, "Boden's Mate", "Two bishops on criss-crossing diagonals",
       ["In Boden's mate two bishops attack along crossing diagonals and mate a king that has castled queenside. The king's own pieces on d7, d8 or d1, d2 block its escape.",
        "The usual trigger is a sacrifice on c6 or c3 that opens the b-pawn's diagonal. Samuel Boden first showed it in Schulder–Boden, London 1853.",
        "If your opponent castles long, keep an eye on a6 and the long diagonals."],
       fen_after("e4 e5 Nf3 d6 c3 f5 Bc4 Nf6 d4 fxe4 dxe5 exf3 exf6 Qxf6 gxf3 Nc6 f4 Bd7 Be3 O-O-O Nd2 Re8 Qf3 Bf5 O-O-O d5"),
       "Bxd5 Qxc3+ bxc3 Ba3#",
       ["Bxd5? White grabs a pawn and misses the danger around the king. (Schulder–Boden, London 1853.)",
        "Qxc3+!! Black throws the queen onto c3 to rip open White's pawn cover.",
        "bxc3 Forced, and now the a3–c1 diagonal is open.",
        "Ba3# The f5 bishop covers b1 and c2, own pieces block d1 and d2: Boden's mate."],
       "2kr3r/pp1n1ppp/2n5/8/5B1q/3B1Q2/PPP2PPP/5RK1 w - - 0 1", "Qxc6+ bxc6 Ba6#",
       "White to move — mate in 2", "bodenMate", arrows=[["f6", "c3"], ["f8", "a3"]], marks=["c1"])

lesson("epaulette", CM, "Epaulette Mate", "The king's own rooks sit on its shoulders",
       ["In the epaulette mate the king stands between two of its own pieces on the back rank, like the shoulder pads (epaulettes) on a uniform. A queen two squares in front gives check and covers the three squares ahead.",
        "It often appears when a king has walked to g8 with rooks on f8 and h8, or stays on e8 between d8 and f8.",
        "Spot it by asking: are both side squares of the king blocked by its own pieces?"],
       "5rkr/ppp5/1q2p3/8/8/8/PPP2PPP/3Q2K1 w - - 0 1", "Qd3 Qe3 Qg6#",
       ["Qd3 The queen eyes g6. Black's king is squeezed between its own rooks on f8 and h8.",
        "Qe3? Black counterattacks f2 but ignores the threat.",
        "Qg6# The queen checks from g6 and covers f7, g7 and h7. The rooks block f8 and h8."],
       "5rkr/pp5p/1Q2R1p1/8/5B2/8/PP3PPP/6K1 w - - 0 1", "Rxg6+ hxg6 Qxg6#",
       "White to move — mate in 2", "epauletteMate", arrows=[["d3", "g6"]], marks=["g8", "f8", "h8"])

lesson("dovetail", CM, "Dovetail Mate", "Queen mates diagonally, the king's men block its retreat",
       ["In the dovetail (or Cozio's) mate the queen checks from a square diagonally next to the king and is protected. The two squares behind the king are blocked by its own pieces, so the shape looks like a dovetail joint.",
        "Carlo Cozio published the classic example in 1766: 1.Qh6+ Kg3 2.Qh2#.",
        "Look for it when the enemy king has wandered up the board and its own pieces sit right behind it."],
       "8/8/1Q6/8/6pk/5q2/8/6K1 w - - 0 1", "Qh6+ Kg3 Qh2#",
       ["Qh6+ The queen checks along the h-file and also covers g5.",
        "Kg3 The king's only square.",
        "Qh2# The queen is next to the king, guarded by White's king. Black's queen and pawn block f3 and g4."],
       "4r3/pp2kp2/4p3/1Q6/3R4/8/PP3PPP/2B3K1 w - - 0 1", "Qc5+ Kf6 Qg5#",
       "White to move — mate in 2", "dovetailMate", arrows=[["b6", "h6"]], marks=["g3"])

lesson("hook", CM, "Hook Mate", "Rook, knight and pawn link up like a chain",
       ["In the hook mate a rook checks the king from the next square. The rook is protected by a knight, and the knight is protected by a pawn, so the three pieces form a hook.",
        "One of the king's own pawns usually blocks the last escape square.",
        "It is a handy pattern in the middlegame when you have a strong pawn deep in the enemy position supporting a knight."],
       "1R6/pp2kp2/8/3PP3/6N1/8/5PPP/6K1 w - - 0 1", "Nf6 a6 Re8#",
       ["Nf6 The knight lands on f6, protected by e5, covering d7 and e8. The king has no moves left.",
        "a6 Black has no defence and can only push a pawn.",
        "Re8# The rook checks next to the king, guarded by the knight, which is guarded by the pawn."],
       "4k3/pR1r1ppp/2N4b/3P4/8/p1Q5/P4PPP/6K1 w - - 0 1", "Rb8+ Rd8 Rxd8#",
       "White to move — mate in 2", "hookMate", arrows=[["g4", "f6"], ["b8", "e8"]], marks=["e7"])

lesson("kill-box", CM, "Kill-Box Mate", "Rook next to the king, queen guarding it diagonally",
       ["In the kill-box mate a rook checks from the square next to the king and is protected by the queen from a diagonal. Rook and queen together seal a 3x3 box around the king.",
        "A common version is a queen on h6 and a rook landing on f8 against a king on g8 with no g7 pawn.",
        "Whenever your queen reaches h6 near a weakened king, see if a rook can land on the back rank next to it."],
       "r4rk1/pp5p/6pQ/8/8/8/PP3RPP/5RK1 w - - 0 1", "Rxf8+ Rxf8 Rxf8#",
       ["Rxf8+ White trades on f8. The queen on h6 is watching f8 through g7.",
        "Rxf8 Black recaptures. The king can't, because f8 is guarded.",
        "Rxf8# The rook checks next to the king and the queen guards it: no square in the box is free."],
       "4kr2/pp6/8/p7/1pQ5/8/P1Rb1PPP/6K1 w - - 0 1", "Qe6+ Kd8 Rc8#",
       "White to move — mate in 2", "killBoxMate", arrows=[["h6", "f8"]], marks=["g8"])

lesson("vukovic", CM, "Vuković's Mate", "Rook mates on the edge, knight guards the side squares",
       ["In Vuković's mate a rook checks the king on the edge from the next square. A third piece (often the king or a pawn) protects the rook, and a knight covers the remaining escape squares.",
        "It is named after Vladimir Vuković, who wrote a famous book on attacking the king.",
        "It shows up a lot in endgames where your king helps the rook."],
       "4k3/R7/5K2/6N1/7p/8/8/8 w - - 0 1", "Ne6 h3 Re7#",
       ["Ne6 The knight takes d8 and f8 away. Black's king is stuck on e8.",
        "h3 Black can only push the pawn.",
        "Re7# The rook checks next to the king, protected by White's king. The knight covers d8 and f8."],
       "6kr/p6R/p5P1/4p2N/8/8/P4PPP/6K1 w - - 0 1", "Nf6+ Kf8 Rf7#",
       "White to move — mate in 2", "vukovicMate", arrows=[["g5", "e6"], ["a7", "e7"]], marks=["e8"])

lesson("greco", CM, "Greco's Mate", "Bishop seals g8, queen or rook mates on the h-file",
       ["In Greco's mate a bishop on the a2–g8 diagonal takes away g8, the king's own g7 pawn blocks another square, and a queen or rook delivers mate on the h-file.",
        "It often follows a sacrifice on h7 that opens the h-file. Gioachino Greco recorded such attacks in the 1600s.",
        "If your bishop points at g8 and the h-file can be opened, look for this mate."],
       "5r1k/ppp1q1pp/8/8/2B5/8/PPP1Q3/2K4R w - - 0 1", "Rxh7+ Kxh7 Qh5#",
       ["Rxh7+! The rook rips open the h-file. g8 is covered by the c4 bishop, so the king must take.",
        "Kxh7 Forced.",
        "Qh5# The queen mates on the h-file. The bishop guards g8 and Black's g7 pawn blocks g7."],
       "7k/pp4p1/4B3/3Rn3/2p3r1/6Q1/P4PPP/6K1 w - - 0 1", "Qh3+ Rh4 Qxh4#",
       "White to move — mate in 2", "", arrows=[["c4", "g8"], ["h1", "h7"]], marks=["h7"])

lesson("opera", CM, "Opera Mate", "Morphy's famous finish: rook mates, bishop protects",
       ["In the Opera mate a rook checks the king on the back rank and is protected by a bishop from far away. An enemy pawn (usually f7) blocks the last escape square.",
        "It is named after Paul Morphy's game against the Duke of Brunswick and Count Isouard, played in a box at the Paris Opera in 1858.",
        "Morphy won by developing fast and using pins to tear open the uncastled king."],
       fen_after("e4 e5 Nf3 d6 d4 Bg4 dxe5 Bxf3 Qxf3 dxe5 Bc4 Nf6 Qb3 Qe7 Nc3 c6 Bg5 b5 Nxb5 cxb5 Bxb5+ Nbd7 O-O-O Rd8"),
       "Rxd7 Rxd7 Rd1 Qe6 Bxd7+ Nxd7 Qb8+ Nxb8 Rd8#",
       ["Rxd7! Morphy gives up a rook to keep the pinned pieces under fire. (Paris Opera, 1858.)",
        "Rxd7 Black takes back.",
        "Rd1 The other rook joins, piling up on the pinned rook on d7.",
        "Qe6 Black unpins by offering a queen trade.",
        "Bxd7+ White removes a defender with check.",
        "Nxd7 Forced.",
        "Qb8+!! The queen sacrifice drags the knight away from guarding d8.",
        "Nxb8 The only move.",
        "Rd8# The rook mates, protected by the g5 bishop. The f7 pawn blocks the king."],
       "2r1k3/pp3p2/8/2n1p3/7B/3Q4/P2R1PPP/6K1 w - - 0 1", "Qd8+ Rxd8 Rxd8#",
       "White to move — mate in 2", "", arrows=[["d1", "d7"]], marks=["e8"])

lesson("double-bishop", CM, "Double Bishop Mate", "Two bishops on neighbouring diagonals",
       ["Two bishops standing on neighbouring diagonals can mate a king in the corner: one gives check, the other covers the escape square next to it.",
        "Often the long diagonal is blocked by a knight or pawn, so a sacrifice is needed to open it, as in the demo.",
        "A bishop pair aimed at a castled king is a serious attacking weapon."],
       "4r2k/pp4pp/5n2/q7/2BQ4/8/PB3PPP/6K1 w - - 0 1", "Qxf6 gxf6 Bxf6#",
       ["Qxf6!! The queen takes the knight that blocks the long diagonal.",
        "gxf6 Black grabs the queen, but this opens g7.",
        "Bxf6# The b2 bishop checks along the diagonal and the c4 bishop covers g8. h7 is blocked."],
       "4n2k/p2Q3p/8/6B1/4r3/pB6/P4PPP/6K1 w - - 0 1", "Qxe8+ Rxe8 Bf6#",
       "White to move — mate in 2", "doubleBishopMate", arrows=[["b2", "h8"], ["c4", "g8"]], marks=["h8"])

lesson("damiano", CM, "Damiano's Mate", "Queen mates on h7, supported by a pawn on g6",
       ["In Damiano's mate a pawn on g6 supports the queen on h7 and also covers f7. The king's own pieces block the rest.",
        "Pedro Damiano published the idea in 1512: sacrifice on h8 to open the h-file, then bring the queen to h7.",
        "A pawn deep on g6 near a castled king is often a sign that a mate like this is close."],
       "4qrk1/ppp3p1/6P1/8/8/3Q4/PPP5/1K5R w - - 0 1", "Rh8+ Kxh8 Qh3+ Kg8 Qh7#",
       ["Rh8+! The rook sacrifices itself to clear the h-file with tempo.",
        "Kxh8 Forced: f7 is covered by the g6 pawn.",
        "Qh3+ The queen takes over the open h-file with check.",
        "Kg8 The king runs back. h7 is guarded by the pawn.",
        "Qh7# The queen mates on h7, protected by the g6 pawn, which also covers f7."],
       "6k1/pp4p1/6PQ/1nbR4/7p/7r/P4PPP/6K1 w - - 0 1", "Rd8+ Bf8 Qh7#",
       "White to move — mate in 2", "", arrows=[["h1", "h8"], ["d3", "h3"]], marks=["g8"])

lesson("lolli", CM, "Lolli's Mate", "Queen and pawn break into a fianchetto",
       ["Lolli's mate attacks a king behind a fianchetto (pawns on f7, g6, h7). A pawn on f6 guards g7, and the queen mates on g7.",
        "The queen usually gets there via h6. Once pawn and queen are in place there is often no defence.",
        "Giambattista Lolli described the pattern in 1763. If you can get a pawn to f6 against a fianchetto, look for it."],
       "5rk1/pp3p1p/5Pp1/8/8/q7/PP1Q1PPP/6K1 w - - 0 1", "Qh6 Qxb2 Qg7#",
       ["Qh6! The queen slips next to the weak dark squares. The f6 pawn already guards g7.",
        "Qxb2 Black grabs a pawn. There is no good defence to Qg7 anyway.",
        "Qg7# The queen mates on g7, protected by the f6 pawn."],
       "6k1/pp1b1p1p/2p2Pp1/8/7Q/3r4/P1n2PPP/5RK1 w - - 0 1", "Qh6 Be8 Qg7#",
       "White to move — mate in 2", "", arrows=[["d2", "h6"], ["f6", "g7"]], marks=["g8"])

# ---------------------------------------------------------------- Basic checkmates
KQ = "Qd3 Ke6 Qd4 Kf5 Qe3 Kg4 Qf2 Kg5 Qf3 Kg6 Qf4 Kg7 Qf5 Kh6 Qg4 Kh7 Qg5 Kh8 Kf2 Kh7 Kf3 Kh8 Kf4 Kh7 Kf5 Kh8 Kf6 Kh7 Qg7#"
lesson("kq-k", BC, "King and Queen vs King", "Shrink the box, then bring your king",
       ["With king and queen you can always force mate. Keep the queen a knight's jump from the enemy king: this shrinks its box every move without giving check.",
        "Once the king is stuck on the edge with two squares left, stop moving the queen and walk your king over to help.",
        "Beware stalemate! Always check that the enemy king still has a legal move after your queen move."],
       "8/8/8/4k3/8/8/8/3QK3 w - - 0 1", KQ,
       ["Qd3 The queen sits a knight's jump from the king. Black is boxed in on the e–h files.",
        "Ke6 Black stays as central as it can.",
        "Qd4 Another knight's jump. Ranks 1–4 and the d-file are now off-limits.",
        "Kf5 Black heads for the side.",
        "Qe3 Shadow the king again: the e-file is closed.",
        "Kg4 The king keeps running.",
        "Qf2 The f-file is cut. Black is trapped on the g- and h-files.",
        "Kg5 Black climbs back up.",
        "Qf3 Push the box up a rank.",
        "Kg6 Black tries to stay off the edge.",
        "Qf4 The box is now just the g- and h-files, ranks 5–8.",
        "Kg7 The king is running out of room.",
        "Qf5 Only a few squares remain.",
        "Kh6 Black is pushed to the edge.",
        "Qg4 The king is stuck on the h-file.",
        "Kh7 Only the h-file squares are left.",
        "Qg5 Two squares left: h7 and h8. Stop here — the queen can't mate alone.",
        "Kh8 Black has just h7 and h8.",
        "Kf2 Now march the king up. Careful: Qg6 now would be stalemate!",
        "Kh7 Black can only shuffle between h7 and h8.",
        "Kf3 The king keeps coming.",
        "Kh8 Back and forth.",
        "Kf4 Keep coming: the target square is f6.",
        "Kh7 Black can only wait.",
        "Kf5 One more step.",
        "Kh8 Still shuffling.",
        "Kf6 The king arrives and guards g7.",
        "Kh7 The only move.",
        "Qg7# The queen mates on g7, protected by the king."],
       "3k4/8/5K2/8/2Q5/8/8/8 w - - 0 1", "Ke6 Ke8 Qc8#",
       "White to move — mate in 2 (don't stalemate!)", "", arrows=[["d1", "d3"]], marks=["h7"])

lesson("kr-k", BC, "King and Rook vs King", "The box method: rook cuts, king pushes",
       ["A rook can't mate alone, so the king must help. Use the rook to cut the enemy king off on one side of a line, then bring your king closer.",
        "When the two kings face each other with one square between them (opposition), give a rook check: the enemy king must step back a rank.",
        "If the kings aren't facing each other, make a waiting rook move along its line and try again. Never leave your rook where the king can take it."],
       "8/8/8/4k3/7R/2K5/8/8 w - - 0 1", "Kd3 Kd5 Rh5+ Ke6 Kd4 Kd6 Rh6+ Ke7 Kd5 Kd7 Rh7+ Ke8 Kd6 Kd8 Rh8#",
       ["Kd3 The rook keeps Black above the 4th rank. White's king steps closer.",
        "Kd5 Black blocks the way: the kings now face each other.",
        "Rh5+ With the kings in opposition, a rook check pushes the king back a rank.",
        "Ke6 Black stays as close to the centre as it can.",
        "Kd4 White's king follows.",
        "Kd6 Again the kings face each other.",
        "Rh6+ Check, and the box shrinks again.",
        "Ke7 The king is pushed back.",
        "Kd5 Follow with the king.",
        "Kd7 Opposition once more.",
        "Rh7+ The king is pushed to the back rank.",
        "Ke8 Black reaches the back rank.",
        "Kd6 Close in.",
        "Kd8 Black faces the king again.",
        "Rh8# Rook check on the edge with the kings in opposition: checkmate."],
       "7k/R7/5K2/8/8/8/8/8 w - - 0 1", "Kg6 Kg8 Ra8#",
       "White to move — mate in 2", "", arrows=[["h4", "a4"]], marks=["d8"])

lesson("two-rooks", BC, "Two Rooks Ladder", "Rooks take turns checking up the board",
       ["Two rooks (or queen and rook) mate without help from the king. One rook cuts the king off along a rank, the other checks one rank further. Then they swap jobs, climbing like a ladder.",
        "If the enemy king comes close to one of your rooks, move that rook to the far side of the board, staying on the same rank.",
        "Keep the rooks on different files so they never get in each other's way."],
       "8/8/8/8/6k1/8/1R6/R3K3 w - - 0 1", "Ra4+ Kf5 Rb5+ Ke6 Ra6+ Kd7 Rb7+ Kc8 Rh7 Kd8 Ra8#",
       ["Ra4+ The first rook checks and cuts the king off from the bottom of the board.",
        "Kf5 The king must go up.",
        "Rb5+ The second rook checks one rank higher; the first rook still guards the 4th rank.",
        "Ke6 The king climbs again.",
        "Ra6+ The rooks take turns: up another rank.",
        "Kd7 The king heads toward the b7 square to bother the rooks.",
        "Rb7+ Check on the 7th rank.",
        "Kc8 Now the king attacks the rook on b7.",
        "Rh7 Move the rook to the far side but keep it on the 7th rank.",
        "Kd8 The king steps away from the rook.",
        "Ra8# The other rook mates on the back rank."],
       "8/3k4/R7/2K5/8/4R3/8/8 w - - 0 1", "Ra8 Kc7 Re7#",
       "White to move — mate in 2", "", arrows=[["a1", "a4"], ["b2", "b5"]], marks=["d8"])

lesson("two-bishops", BC, "Two Bishops Mate", "Drive the king to a corner, then mate",
       ["Two bishops can force mate, but only in a corner. The bishops work side by side on neighbouring diagonals to build a wall, while your king takes away squares from the front.",
        "In the final phase the king stands a knight's move or a diagonal step from the corner. One bishop covers the escape square, the other gives the mating check.",
        "Watch out for stalemate: the cornered king often has just one or two squares left."],
       "k7/8/2K1B3/8/8/8/5B2/8 w - - 0 1", "Kb6 Kb8 Bg3+ Ka8 Bd5#",
       ["Kb6 The king takes a7 and b7 away.",
        "Kb8 Black shuffles between a8 and b8.",
        "Bg3+ The dark-squared bishop checks and forces the king into the corner.",
        "Ka8 The only square.",
        "Bd5# The light-squared bishop gives the final check along the long diagonal."],
       "5B1k/8/6K1/8/8/5B2/8/8 w - - 0 1", "Bg7+ Kg8 Bd5#",
       "White to move — mate in 2", "", arrows=[["f2", "g3"], ["e6", "d5"]], marks=["a8"])

lesson("bishop-knight", BC, "Bishop and Knight Mate", "Advanced: mate in the bishop's corner",
       ["This is an advanced ending. With bishop and knight you can only force mate in a corner of the same colour as your bishop, and it can take up to 33 moves.",
        "Here we only show the final phase: the king is already in the right corner and the pieces work together for the last checks.",
        "Learn the basic mates first, then study the 'W manoeuvre' that drives the king from the wrong corner to the right one."],
       "k2N4/8/1K6/1B6/8/8/8/8 w - - 0 1", "Ba6 Kb8 Nc6+ Ka8 Bb7#",
       ["Ba6 A quiet move: the bishop takes away b7 and c8.",
        "Kb8 The king's only move.",
        "Nc6+ The knight checks and drives the king back into the corner.",
        "Ka8 Forced.",
        "Bb7# The bishop mates, protected by the king. The knight covers b8."],
       "8/6B1/8/5N2/8/7K/8/7k w - - 0 1", "Ng3+ Kg1 Bd4#",
       "White to move — mate in 2", "", arrows=[["b5", "a6"]], marks=["a8"])

# ---------------------------------------------------------------- Tactics
lesson("fork", TA, "The Fork", "One piece attacks two targets at once",
       ["A fork is a single move that attacks two (or more) enemy pieces at the same time. Your opponent can usually save only one of them.",
        "Knights are famous forkers because their jumps are hard to see coming, but pawns, bishops, rooks, queens and even kings can fork too.",
        "The strongest forks include a check, so the opponent has no time to save the other piece."],
       "r3k2r/pp3ppp/8/1N6/8/8/PPP2PPP/4K2R w Kk - 0 1", "Nc7+ Ke7 Nxa8",
       ["Nc7+ The knight checks the king and attacks the rook on a8 at the same time.",
        "Ke7 Black must deal with the check first.",
        "Nxa8 White collects the rook."],
       "2q3k1/pp3ppp/8/3N4/8/8/PPP2PPP/6K1 w - - 0 1", "Ne7+ Kh8 Nxc8",
       "White to move — win the queen", "fork", arrows=[["c7", "e8"], ["c7", "a8"]], marks=["a8"])

lesson("pin", TA, "The Pin", "Absolute vs relative pins",
       ["A pin attacks a piece that can't move without exposing something more valuable behind it. Bishops, rooks and queens make pins.",
        "In an absolute pin the piece behind is the king, so moving the pinned piece is illegal. In a relative pin the piece behind is, say, the queen: moving is legal but costs material.",
        "Pile up on a pinned piece, or attack it with a pawn: it can't run away."],
       "4k3/ppp1b2p/8/5P2/8/8/PPP3PP/4R1K1 w - - 0 1", "f6 Kf7 fxe7",
       ["f6! The e7 bishop is pinned to the king by the e1 rook, so it can't legally move. Now a pawn attacks it.",
        "Kf7 Black steps off the e-file, but the bishop is still attacked.",
        "fxe7 The pawn wins the bishop, and the rook stops the king taking back."],
       "r2q1rk1/ppp2ppp/5n2/6B1/4P3/2N5/PPP1QPPP/R3R1K1 w - - 0 1", "e5 Nd5 Bxd8",
       "White to move — the knight is pinned to the queen. Attack it and win material", "pin",
       arrows=[["e1", "e8"]], marks=["e7"])

lesson("skewer", TA, "The Skewer", "Attack a big piece, win the one behind it",
       ["A skewer is a pin in reverse: a valuable piece is attacked, and when it moves out of the way, the piece behind it is captured.",
        "The most common skewer is a check along a line: the king must move and the queen or rook behind it is lost.",
        "Kings and queens on the same line as your rook or bishop are an invitation to skewer."],
       "8/p4ppp/2k4q/8/8/8/5PPP/R5K1 w - - 0 1", "Ra6+ Kb5 Rxh6",
       ["Ra6+ The rook checks along the 6th rank. Behind the king sits the queen on h6.",
        "Kb5 The king must step off the rank.",
        "Rxh6 The rook takes the queen. Even after gxh6, White has won queen for rook."],
       "7r/8/8/4k3/8/8/5PPP/2B3K1 w - - 0 1", "Bb2+ Ke6 Bxh8",
       "White to move — win the rook", "skewer", arrows=[["a1", "a6"], ["a6", "h6"]], marks=["h6"])

lesson("discovered", TA, "Discovered Attack", "Move one piece, unleash another",
       ["A discovered attack happens when one piece moves out of the way and uncovers an attack by the piece behind it. Now two pieces threaten something at once.",
        "It is strongest when the uncovered piece gives check (a discovered check): the moving piece is then free to grab anything it attacks.",
        "Look for your bishops, rooks and queen lined up behind your own pieces."],
       "r2q3k/pp3p1p/8/4N3/8/8/PB3PPP/6K1 w - - 0 1", "Nc6+ Kg8 Nxd8 Rxd8",
       ["Nc6+! The knight jumps away with a discovered check from b2, and now attacks the queen.",
        "Kg8 Black must answer the check and has no time to save the queen.",
        "Nxd8 White wins the queen.",
        "Rxd8 Black only gets a knight back."],
       "5rk1/pp2qppp/8/8/4B3/8/PP3PPP/4R1K1 w - - 0 1", "Bxh7+ Kxh7 Rxe7",
       "White to move — win the queen", "discoveredAttack", arrows=[["b2", "h8"], ["e5", "c6"]], marks=["d8"])

lesson("double-check", TA, "Double Check", "Two checks at once: only the king can move",
       ["A double check is a discovered check where the moving piece also gives check. The defender can't block or capture both checking pieces, so the king must move.",
        "If the king has no safe square, a double check is mate, even when one of the checking pieces is hanging.",
        "Réti–Tartakower (Vienna 1910) is the famous example: a queen sacrifice followed by a double check and mate."],
       fen_after("e4 c6 d4 d5 Nc3 dxe4 Nxe4 Nf6 Qd3 e5 dxe5 Qa5+ Bd2 Qxe5 O-O-O Nxe4"),
       "Qd8+ Kxd8 Bg5+ Kc7 Bd8#",
       ["Qd8+!! Réti sacrifices the queen; the d1 rook supports it. (Réti–Tartakower, Vienna 1910.)",
        "Kxd8 Forced.",
        "Bg5+ Double check: the bishop checks and the rook on d1 checks too. Only a king move helps.",
        "Kc7 Black's best try (Ke8 allows Rd8#).",
        "Bd8# The bishop mates, protected by the rook."],
       "4k3/pp1p1pb1/2prN3/8/2R4B/8/Pn2QPPP/6K1 w - - 0 1", "Nc7+ Kf8 Qe8#",
       "White to move — mate in 2", "doubleCheck", arrows=[["d3", "d8"]], marks=["c7"])

lesson("deflection", TA, "Deflection", "Lure a defender away from its job",
       ["Deflection forces or tempts a defending piece away from the square or piece it is guarding. Once it leaves, the thing it protected falls.",
        "The classic case is a single piece guarding your opponent's back rank. Attack it, or offer it something to take, and the mate comes through.",
        "Ask of every enemy defender: what is it guarding, and can I make it move?"],
       "6k1/pp1q1ppp/8/8/8/3B4/PPr2PPP/4R1K1 w - - 0 1", "Bf5 Qxf5 Re8#",
       ["Bf5! The bishop attacks the queen, which is the only guard of e8.",
        "Qxf5 Black takes the bait, and the queen leaves the back rank.",
        "Re8# The defender was deflected, so the rook mates on e8."],
       "5qkr/pp3ppp/8/3B4/8/1Q6/P4PPP/2R3K1 w - - 0 1", "Bxf7+ Qxf7 Rc8#",
       "White to move — mate in 2", "deflection", arrows=[["d3", "f5"], ["e1", "e8"]], marks=["g8"])

lesson("attraction", TA, "Decoy (Attraction)", "Lure a piece onto a fatal square",
       ["A decoy (also called attraction) uses a sacrifice to drag an enemy piece, often the king, onto a particular square where it can be forked, mated or skewered.",
        "It is the opposite of deflection: instead of pulling a piece away from somewhere, you pull it to somewhere.",
        "Typical signs: a fork or mate that would work if only the king stood one square over."],
       "6k1/pp3pp1/3q4/4N3/8/8/PP3PP1/1K5R w - - 0 1", "Rh8+ Kxh8 Nxf7+ Kg8 Nxd6",
       ["Rh8+! The rook sacrifice lures the king to h8.",
        "Kxh8 Forced: f8 and h7 are covered by the rook.",
        "Nxf7+ Now the king on h8 and the queen on d6 are forked.",
        "Kg8 Black must move the king.",
        "Nxd6 White wins the queen. Rook for queen and pawn is a great deal."],
       "6kr/pp3pp1/2B5/4R1nN/1Q6/8/P4PPP/6K1 w - - 0 1", "Qf8+ Kxf8 Re8#",
       "White to move — mate in 2", "attraction", arrows=[["h1", "h8"], ["e5", "f7"]], marks=["d6"])

lesson("overloading", TA, "Overloading", "One defender, two jobs: too much work",
       ["A piece is overloaded when it has to guard two things at once. Make it deal with one job and the other one falls.",
        "Count the defenders: if a single piece is the only guard of two squares or pieces, attack one of them.",
        "Captures with check are the best way to exploit an overloaded piece, because the opponent has no time to fix things."],
       "2r3k1/pp1q1ppp/8/8/2Q5/8/PP3PPP/4R1K1 w - - 0 1", "Qxc8+ Qxc8 Re8#",
       ["Qxc8+! The black queen guards both the c8 rook and the e8 square. It can't do both.",
        "Qxc8 Black recaptures, and e8 is left unguarded.",
        "Re8# The overloaded queen gave up its other job: back-rank mate."],
       "3qr1k1/pp3ppp/8/8/3b4/8/PP3QPP/4R1K1 w - - 0 1", "Rxe8+ Qxe8 Qxd4",
       "White to move — the queen guards e8 and d4. Win a piece", "", arrows=[["c4", "c8"], ["d7", "e8"]], marks=["e8"])

lesson("zwischenzug", TA, "Zwischenzug (In-Between Move)", "Don't recapture on autopilot",
       ["A zwischenzug (German for 'in-between move') is a surprise move played before the expected one, usually before taking back a piece.",
        "Checks and big threats make the best in-between moves, because your opponent has to respond and the recapture is still there next move.",
        "Before you automatically recapture, always ask: is there a check or capture I can play first?"],
       "r2qr1k1/ppp2ppp/8/8/2B5/8/PPP2PPP/3Q1RK1 b - - 0 1", "Qxd1 Bxf7+ Kxf7 Rxd1",
       ["Qxd1 Black offers to trade queens. The 'obvious' reply is to take back at once.",
        "Bxf7+! An in-between move: first grab a pawn with check.",
        "Kxf7 Black must answer the check, and the queen on d1 is still hanging.",
        "Rxd1 Now White takes back the queen, a clean pawn up with Black's king exposed."],
       "4r1k1/ppp2pp1/7p/8/8/7P/PPP2PPK/R2qR3 w - - 0 1", "Rxe8+ Kh7 Rxd1",
       "Black just traded queens with ...Qxd1. White to move — find the in-between move", "intermezzo",
       arrows=[["c4", "f7"]], marks=["f7"])

lesson("x-ray", TA, "X-Ray", "Attacking or defending through a piece",
       ["An x-ray is an attack or defence that goes through another piece. A rook behind an enemy rook on the same file still 'sees' the square beyond it.",
        "When the piece in between moves away or is exchanged, the hidden attack comes to life.",
        "X-rays are common in rook and queen battles on open files and on the long diagonals."],
       "3r2k1/5ppp/8/Q2r4/8/8/1q3PPP/3R2K1 w - - 0 1", "Qxd8+ Rxd8 Rxd8#",
       ["Qxd8+! The d1 rook 'sees' through the black rook on d5 and backs up the queen.",
        "Rxd8 Black recaptures with the d5 rook, which clears the d-file.",
        "Rxd8# The d1 rook takes on d8 with back-rank mate."],
       "5nk1/pp3pb1/6p1/8/7Q/8/PB3P2/1K5R w - - 0 1", "Qh8+ Bxh8 Rxh8#",
       "White to move — mate in 2", "xRayAttack", arrows=[["d1", "d8"], ["a5", "d8"]], marks=["g8"])

# ---------------------------------------------------------------- Opening traps
lesson("scholars-mate", OT, "Scholar's Mate", "The four-move mate on f7, and how to stop it",
       ["Scholar's mate aims the queen and the c4 bishop at f7, the weakest square in Black's camp because only the king guards it.",
        "It is easy to stop: block with ...g6, or guard f7 with ...Qe7 or ...Qf6, and keep developing. An early queen can then be chased with tempo.",
        "If it works against you once, you will never forget to watch f7 (and f2) again."],
       START, "e4 e5 Bc4 Nc6 Qh5 Nf6 Qxf7#",
       ["e4 Opens lines for the queen and the bishop.",
        "e5 A normal reply.",
        "Bc4 The bishop aims at f7.",
        "Nc6 Natural, but Black isn't watching f7.",
        "Qh5 Now two attackers hit f7, which only the king defends.",
        "Nf6?? Black attacks the queen and misses the threat. ...g6 or ...Qe7 was needed.",
        "Qxf7# Queen takes on f7, protected by the bishop: Scholar's mate."],
       fen_after("e4 e5 Qh5 Nc6 Bc4"), "g6 Qf3 Nf6",
       "Black to move — block the mate threat with a pawn that hits the queen, then guard f7 again", "",
       arrows=[["c4", "f7"], ["h5", "f7"]], marks=["e8"])

lesson("fools-mate", OT, "Fool's Mate", "The fastest checkmate in chess",
       ["Fool's mate is the shortest possible game: Black mates on move two after White weakens the e1–h4 diagonal by moving the f- and g-pawns.",
        "It almost never happens in real games, but it teaches a key lesson: pawns in front of your king are its shelter. Moving them early opens diagonals and files to your king.",
        "In the opening, move the centre pawns and develop pieces first."],
       START, "f3 e5 g4 Qh4#",
       ["f3? This weakens the king and blocks the knight's best square.",
        "e5 Black opens the d8–h4 diagonal for the queen.",
        "g4?? A second pawn moves away from the king. The diagonal is now wide open.",
        "Qh4# The queen checks along e1–h4 and nothing can block or capture it."],
       fen_after("f4 e5 g4"), "Qh4#",
       "Black to move — mate in 1", "", arrows=[["d8", "h4"]], marks=["e1"])

lesson("legals-mate", OT, "Légal's Mate", "Give up the queen, mate with minor pieces",
       ["In Légal's trap White ignores a pin on the f3 knight and gives up the queen. If Black grabs it, the minor pieces deliver mate.",
        "The trap works because Black's development is behind and the king is stuck in the centre. Named after the 18th-century master Kermur Sire de Légal.",
        "Lesson: a pin is only real if the piece behind it is more valuable than what you can win by breaking it."],
       START, "e4 e5 Nf3 d6 Bc4 Bg4 Nc3 g6 Nxe5 Bxd1 Bxf7+ Ke7 Nd5#",
       ["e4 Centre pawn.",
        "e5 Black answers in the centre.",
        "Nf3 Develop and attack e5.",
        "d6 Philidor's Defence: solid but passive.",
        "Bc4 The bishop aims at f7.",
        "Bg4 Black pins the f3 knight to the queen.",
        "Nc3 White keeps developing.",
        "g6? A slow move: Black falls behind in development.",
        "Nxe5! White breaks the pin and offers the queen.",
        "Bxd1?? Black grabs the queen. (...dxe5 was necessary.)",
        "Bxf7+ The bishop checks and takes away e6.",
        "Ke7 Forced.",
        "Nd5# Three minor pieces cover every square: Légal's mate."],
       fen_after("e4 e5 Nf3 Nc6 Bc4 d6 Nc3 Bg4 h3 Bh5 Nxe5 Bxd1"), "Bxf7+ Ke7 Nd5#",
       "Black just took the queen. White to move — mate in 2", "", arrows=[["f3", "e5"]], marks=["e7"])

lesson("fishing-pole", OT, "Fishing Pole Trap", "A knight on g4 as bait for the h-file",
       ["In the Fishing Pole, Black puts a knight on g4 against White's castled king and supports it with ...h5. If White takes the knight with h3xg4, the h-file opens for Black's rook and queen.",
        "The bait only works if White grabs it. White should just ignore the knight and keep developing.",
        "Before you take a 'free' piece near your king, check which lines the capture opens."],
       fen_after("e4 e5 Nf3 Nc6 Bb5 Nf6 O-O Ng4"), "h3 h5 hxg4 hxg4 Ne1 Qh4 f3 g3 d4 Qh2#",
       ["h3 White attacks the knight.",
        "h5! Black leaves it there as bait.",
        "hxg4? Taking opens the h-file.",
        "hxg4 Now the h8 rook sees all the way down the file.",
        "Ne1 The knight retreats, but this blocks f1.",
        "Qh4 The queen joins the h-file. The threat is Qh2 or Qh1 mate.",
        "f3 White tries to make room.",
        "g3! The pawn takes away f2 and supports h2.",
        "d4 White has no defence.",
        "Qh2# Mate on the h-file, protected by the g3 pawn."],
       fen_after("e4 e5 Nf3 Nc6 Bb5 Nf6 O-O Ng4 h3 h5 hxg4 hxg4 Nxe5 Qh4 f3"), "g3 Ng4 Qh1#",
       "Black to move — mate in 2", "", arrows=[["h8", "h1"]], marks=["g1"])

lesson("opening-principles", OT, "Opening Principles", "Centre, develop, castle",
       ["Good openings follow three simple rules: fight for the centre with pawns and pieces, develop your knights and bishops quickly, and castle to make your king safe.",
        "Try not to move the same piece twice or bring the queen out early. Every move should help a new piece join the game.",
        "The Italian Game shown here follows all three rules for both sides."],
       START, "e4 e5 Nf3 Nc6 Bc4 Bc5 c3 Nf6 d3 d6 O-O O-O",
       ["e4 Grab the centre and open lines for the bishop and queen.",
        "e5 Black claims its share of the centre.",
        "Nf3 Develop a knight toward the centre with an attack on e5.",
        "Nc6 Black develops and defends e5.",
        "Bc4 The bishop aims at f7, Black's weak spot.",
        "Bc5 Black mirrors, eyeing f2.",
        "c3 Prepares d4 to build a big centre.",
        "Nf6 Develops and attacks e4.",
        "d3 Defends e4 and opens the c1 bishop.",
        "d6 Black does the same.",
        "O-O Castle: the king is safe and the rook joins the game.",
        "O-O Both sides have finished the basics."],
       fen_after("e4 e5"), "Nf3 Nc6 Bc4 Bc5 O-O",
       "White to move — develop a knight with tempo, then a bishop, then castle", "opening",
       arrows=[["e2", "e4"], ["g1", "f3"], ["f1", "c4"]], marks=["d4", "e4", "d5", "e5"])

# ---------------------------------------------------------------- Endgame essentials
lesson("opposition", EG, "The Opposition", "Win the king battle in pawn endgames",
       ["Two kings are in opposition when they stand on the same file (or rank) with one square between them. The side NOT to move 'has the opposition' because the other king must give way.",
        "In king and pawn endgames, put your king in front of your pawn and take the opposition. The enemy king steps aside and yours walks forward.",
        "A king on the 6th rank in front of its pawn wins no matter who moves (except with a rook's pawn)."],
       "8/4k3/8/8/4PK2/8/8/8 w - - 0 1", "Ke5 Kd7 Kf6 Ke8 e5 Kf8 e6 Ke8 e7 Kd7 Kf7 Kd6 e8=Q",
       ["Ke5! The king goes in front of the pawn and takes the opposition. Black must give way.",
        "Kd7 Black steps aside.",
        "Kf6 White's king walks forward to the 6th rank. Now the win is certain.",
        "Ke8 Black waits on the back rank.",
        "e5 Only now does the pawn move.",
        "Kf8 Black takes the opposition, but it's too late.",
        "e6 The pawn advances, shielded by the king.",
        "Ke8 Black blocks the pawn.",
        "e7 The king on f6 guards the pawn's path.",
        "Kd7 The king must step aside.",
        "Kf7 The king controls e8.",
        "Kd6 Nothing can stop the pawn.",
        "e8=Q A new queen. White wins."],
       "8/8/4k3/8/8/3KP3/8/8 w - - 0 1", "Ke4 Kd6 Kf5 Ke7 Ke5",
       "White to move — take the opposition (Ke4), outflank (Kf5), then take it again", "pawnEndgame",
       arrows=[["f4", "e5"]], marks=["e5", "e7"])

lesson("square", EG, "Rule of the Square", "Can the king catch the passed pawn?",
       ["To see if a king can catch a passed pawn, draw a square from the pawn to its promotion rank. If the king can step into that square on its move, it catches the pawn.",
        "If the pawn moves first, count the square from where the pawn will be after it moves. Remember a pawn on its starting rank can jump two squares.",
        "This quick count saves you from calculating long king races."],
       "8/8/8/4k3/P7/8/8/7K w - - 0 1", "a5 Kd6 a6 Kc7 a7 Kb7 a8=Q+ Kxa8",
       ["a5 The pawn runs. Its square is now a5–d5–d8–a8.",
        "Kd6 The king steps into the square, so it will catch the pawn.",
        "a6 The pawn keeps running.",
        "Kc7 Still inside the shrinking square.",
        "a7 One step from queening.",
        "Kb7 The king reaches the corner zone.",
        "a8=Q+ The pawn promotes...",
        "Kxa8 ...but the king takes it. Draw."],
       "8/8/8/6k1/1P6/8/8/7K w - - 0 1", "b5 Kf6 b6 Ke7 b7 Kd8 b8=Q+",
       "White to move — Black's king can't step into the square. Race the pawn home", "pawnEndgame",
       arrows=[["a4", "a8"]], marks=["a5", "d5", "d8", "a8"])

lesson("lucena", EG, "Lucena Position: Building a Bridge", "Win rook endgames with a rook 'bridge'",
       ["In the Lucena position the attacking king stands on the queening square in front of its pawn on the 7th, and the defending king is cut off. The problem: the king can't get out without endless checks.",
        "The winning method is 'building a bridge': first check the enemy king one file further away, then put your rook on the 4th rank. Later the rook blocks the checks.",
        "It's one of the most important rook endgames to know by heart."],
       "1K1k4/1P6/8/8/8/8/r7/2R5 w - - 0 1", "Rd1+ Ke7 Rd4 Ra1 Kc7 Rc1+ Kb6 Rb1+ Kc6 Rc1+ Kb5 Rb1+ Rb4",
       ["Rd1+ First drive the black king one more file away.",
        "Ke7 The king is now two files from the pawn.",
        "Rd4! The key move: the rook goes to the 4th rank to build the bridge.",
        "Ra1 Black waits.",
        "Kc7 The king steps out from in front of the pawn.",
        "Rc1+ Black starts checking.",
        "Kb6 The king walks toward the rook.",
        "Rb1+ Another check.",
        "Kc6 The king keeps zig-zagging toward the rook.",
        "Rc1+ Black runs out of useful checks.",
        "Kb5 Now the king is next to the 4th rank.",
        "Rb1+ One last check...",
        "Rb4 ...and the rook blocks it: the bridge is built. The pawn will queen."],
       "4k1K1/6P1/8/8/8/8/7r/5R2 w - - 0 1", "Re1+ Kd7 Re4 Rh1 Kf7 Rf1+ Kg6 Rg1+ Kf6 Rf1+ Kg5 Rg1+ Rg4",
       "White to move — cut the king off with a check, then build a bridge on the 4th rank", "rookEndgame",
       arrows=[["c1", "d1"], ["d1", "d4"]], marks=["b4"])

lesson("philidor", EG, "Philidor Position: Third-Rank Defence", "Hold a rook endgame a pawn down",
       ["When you defend against rook and pawn with your king in front of the pawn, keep your rook on your 3rd rank. This stops the enemy king from coming forward.",
        "As soon as the pawn steps onto your 3rd rank, the enemy king has no shelter left: swing your rook to the far end and check from behind.",
        "François-André Danican Philidor showed this drawing method in 1777."],
       "8/8/8/8/4pk2/R7/7r/4K3 b - - 0 1", "Rb2 Rc3 Ra2 Rb3 e3 Rb8 Kf3 Rf8+ Ke4 Re8+ Kf4 Rf8+ Ke5 Re8+",
       ["Rb2 Black tries to make progress.",
        "Rc3 White's rook stays on the 3rd rank so Black's king can't come forward.",
        "Ra2 Black keeps waiting.",
        "Rb3 Still waiting on the 3rd rank.",
        "e3 To make progress Black must push the pawn, but now it no longer shelters the king.",
        "Rb8! At once the rook goes to the far end to check from behind.",
        "Kf3 Black threatens mate.",
        "Rf8+ The checks begin.",
        "Ke4 The king tries to escape the checks.",
        "Re8+ The rook keeps checking from behind.",
        "Kf4 Back again.",
        "Rf8+ Check from behind once more.",
        "Ke5 The king walks away from its pawn.",
        "Re8+ The black king can't hide. Draw."],
       "4k3/7R/r3P3/5K2/8/8/8/8 b - - 0 1", "Ra1 Kf6 Rf1+ Ke5 Re1+ Kd6 Rd1+",
       "Black to move — the pawn has reached the 6th. Swing the rook to the back and check from behind", "rookEndgame",
       arrows=[["a3", "b3"]], marks=["e1"])

if __name__ == "__main__":
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w") as f:
        json.dump(L, f, ensure_ascii=False, indent=1)
    print("wrote", OUT, len(L), "lessons")
