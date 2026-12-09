"""Tiny KPK bitbase (White = K+P, Black = K). win(wk, bk, p, white_to_move) -> True if White wins.
Squares 0..63 (a1=0). Promotion counts as a win unless the new queen can be taken at once or it is stalemate."""
import pickle, os

KM = [[] for _ in range(64)]
for s in range(64):
    f, r = s % 8, s // 8
    for df in (-1, 0, 1):
        for dr in (-1, 0, 1):
            if df or dr:
                ff, rr = f + df, r + dr
                if 0 <= ff < 8 and 0 <= rr < 8:
                    KM[s].append(rr * 8 + ff)
ADJ = [set(x) for x in KM]


def pawn_att(p):
    f, r = p % 8, p // 8
    out = set()
    if r < 7:
        if f > 0: out.add(p + 7)
        if f < 7: out.add(p + 9)
    return out


def queen_att(q, occ):
    out = set()
    for df, dr in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)):
        f, r = q % 8 + df, q // 8 + dr
        while 0 <= f < 8 and 0 <= r < 8:
            s = r * 8 + f
            out.add(s)
            if s in occ:
                break
            f += df; r += dr
    return out


def legal(wk, bk, p, wtm):
    if len({wk, bk, p}) < 3 or bk in ADJ[wk]:
        return False
    if not wtm:
        return True
    # white to move: black king must not be in check
    return bk not in pawn_att(p)


def promo_result(wk, bk, q):
    """Black to move after promotion on q. True if White wins."""
    if q in ADJ[bk] and q not in ADJ[wk]:
        return False
    att = queen_att(q, {wk, bk}) | ADJ[wk]
    moves = [s for s in KM[bk] if s not in att and s != wk]
    incheck = bk in queen_att(q, {wk})
    if not moves and not incheck:
        return False  # stalemate
    return True


def build():
    W = {}
    B = {}
    states = [(wk, bk, p) for wk in range(64) for bk in range(64) for p in range(8, 56)]
    changed = True
    while changed:
        changed = False
        for wk, bk, p in states:
            if legal(wk, bk, p, True) and not W.get((wk, bk, p)):
                win = False
                for s in KM[wk]:
                    if s != p and s not in ADJ[bk] and B.get((s, bk, p)):
                        win = True; break
                if not win:
                    n = p + 8
                    if n not in (wk, bk):
                        if n >= 56:
                            win = promo_result(wk, bk, n)
                        elif B.get((wk, bk, n)):
                            win = True
                        if not win and p // 8 == 1 and n + 8 not in (wk, bk) and B.get((wk, bk, n + 8)):
                            win = True
                if win:
                    W[(wk, bk, p)] = True; changed = True
            if legal(wk, bk, p, False) and not B.get((wk, bk, p)):
                moves = [s for s in KM[bk] if s not in ADJ[wk] and s not in pawn_att(p)]
                if not moves:
                    continue  # stalemate (KPK has no mate with lone pawn check here) -> draw
                if p in moves:
                    continue  # can capture undefended pawn
                if all(W.get((wk, s, p)) for s in moves):
                    B[(wk, bk, p)] = True; changed = True
    return W, B


CACHE = os.path.join(os.path.dirname(__file__), "kpk.pkl")
if os.path.exists(CACHE):
    W, B = pickle.load(open(CACHE, "rb"))
else:
    W, B = build()
    pickle.dump((W, B), open(CACHE, "wb"))


def win(wk, bk, p, wtm):
    return bool((W if wtm else B).get((wk, bk, p)))
