"""Verify /home/user/Nrw/chess-ios/Data/lessons.json: schema, legality, mates, try uniqueness."""
import json
import re
import sys
import chess
from solver import check_unique_line, winning_moves

PATH = "/home/user/Nrw/chess-ios/Data/lessons.json"
CATS = ["Checkmate patterns", "Basic checkmates", "Tactics", "Opening traps", "Endgame essentials"]
VALUES = {chess.PAWN: 1, chess.KNIGHT: 3, chess.BISHOP: 3, chess.ROOK: 5, chess.QUEEN: 9, chess.KING: 0}

data = json.load(open(PATH))
errors = []


def err(lid, msg):
    errors.append(f"{lid}: {msg}")


def material(b, color):
    return sum(VALUES[p.piece_type] for p in b.piece_map().values() if p.color == color)


def strip(s):
    return re.sub(r"[!?+#]", "", s)


ids = set()
rows = []
last_cat = -1
for L in data:
    lid = L.get("id", "?")
    keys = {"id", "cat", "title", "summary", "explain", "fen", "moves", "notes", "arrows", "marks", "try", "theme"}
    if set(L) != keys:
        err(lid, f"keys {set(L) ^ keys}")
    if not re.fullmatch(r"[a-z0-9]+(-[a-z0-9]+)*", lid) or lid in ids:
        err(lid, "bad/duplicate id")
    ids.add(lid)
    if L["cat"] not in CATS:
        err(lid, "bad cat")
    ci = CATS.index(L["cat"])
    if ci < last_cat:
        err(lid, "category order")
    last_cat = ci
    if len(L["summary"]) > 60:
        err(lid, f"summary {len(L['summary'])} chars")
    if not 2 <= len(L["explain"]) <= 3:
        err(lid, "explain count")
    for p in L["explain"]:
        if len(p) > 280:
            err(lid, f"explain para {len(p)} chars")
    for n in L["notes"]:
        if len(n) > 140:
            err(lid, f"note {len(n)} chars: {n[:40]}")
    if len(L["notes"]) != len(L["moves"]):
        err(lid, "notes/moves length")
    maxp = 30 if L["cat"] == "Basic checkmates" else 14
    if not 1 <= len(L["moves"]) <= maxp:
        err(lid, f"demo plies {len(L['moves'])}")
    b = chess.Board(L["fen"])
    if not b.is_valid():
        err(lid, "invalid fen")
    for a in L["arrows"]:
        if len(a) != 2 or any(s not in chess.SQUARE_NAMES for s in a):
            err(lid, f"bad arrow {a}")
    for s in L["marks"]:
        if s not in chess.SQUARE_NAMES:
            err(lid, f"bad mark {s}")
    for i, u in enumerate(L["moves"]):
        m = chess.Move.from_uci(u)
        if m not in b.legal_moves:
            err(lid, f"illegal demo move {u} at {i}")
            break
        san = b.san(m)
        if not strip(L["notes"][i]).startswith(strip(san)):
            err(lid, f"note {i} doesn't start with {san}: {L['notes'][i][:30]}")
        b.push(m)
    demo_mate = b.is_checkmate()
    if L["cat"] in ("Checkmate patterns", "Basic checkmates") and not demo_mate:
        err(lid, "demo does not end in mate")
    # try
    T = L["try"]
    if set(T) != {"fen", "moves", "prompt"}:
        err(lid, "try keys")
    if T["fen"] == L["fen"]:
        err(lid, "try fen equals demo fen")
    tb = chess.Board(T["fen"])
    if not tb.is_valid():
        err(lid, "invalid try fen")
    learner = tb.turn
    start_bal = material(tb, learner) - material(tb, not learner)
    ok_legal = True
    for i, u in enumerate(T["moves"]):
        m = chess.Move.from_uci(u)
        if m not in tb.legal_moves:
            err(lid, f"illegal try move {u} at {i}")
            ok_legal = False
            break
        tb.push(m)
    if len(T["moves"]) % 2 == 0:
        err(lid, "try should end on a learner move")
    status = "?"
    mm = re.search(r"mate in (\d)", T["prompt"])
    if ok_legal and mm:
        n = int(mm.group(1))
        if (len(T["moves"]) + 1) // 2 != n:
            err(lid, "mate-in-N does not match line length")
        ok, msg = check_unique_line(T["fen"], T["moves"])
        status = "unique mate" if ok else "FAIL " + msg
        if not ok:
            err(lid, "try: " + msg)
        # also ensure not shorter mate exists
        if n > 1 and winning_moves(chess.Board(T["fen"]), n - 1):
            err(lid, f"try has a shorter mate than {n}")
    elif ok_legal:
        end_bal = material(tb, learner) - material(tb, not learner)
        promo = any(chess.Move.from_uci(u).promotion for u in T["moves"])
        status = f"material {start_bal:+d}->{end_bal:+d}" + (" promo" if promo else "")
    rows.append((lid, L["cat"], len(L["moves"]), "mate" if demo_mate else "-", status, L["theme"]))

print(f"{'id':22} {'cat':20} {'plies':5} {'demo':5} {'try':34} theme")
for r in rows:
    print(f"{r[0]:22} {r[1]:20} {r[2]:<5} {r[3]:5} {r[4][:34]:34} {r[5]}")
print(len(data), "lessons")
if errors:
    print("ERRORS:")
    for e in errors:
        print(" ", e)
    sys.exit(1)
print("ALL OK")
