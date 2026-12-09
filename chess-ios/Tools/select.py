import sys, chess, collections, random
cand_path, outp = sys.argv[1], sys.argv[2]
TOTAL = int(sys.argv[3]) if len(sys.argv) > 3 else 4000
REQ = "mateIn1 mateIn2 mateIn3 backRankMate smotheredMate anastasiaMate arabianMate bodenMate doubleBishopMate dovetailMate hookMate killBoxMate vukovicMate epauletteMate fork pin skewer discoveredAttack doubleCheck deflection attraction interference intermezzo xRayAttack hangingPiece trappedPiece sacrifice promotion endgame rookEndgame pawnEndgame queenEndgame opening middlegame short long".split()
rows = []
for ln in open(cand_path, encoding='utf-8'):
    pid, fen, moves, rating, pop, plays, themes = ln.rstrip('\n').split('\t')
    rows.append((pid, fen, moves, int(rating), int(pop), int(plays), themes))
print('candidates', len(rows), file=sys.stderr)
def key(r): return (-r[4], -r[5])  # popularity, then plays
valid_cache = {}
def valid(r):
    if r[0] in valid_cache: return valid_cache[r[0]]
    ok = True
    try:
        b = chess.Board(r[1])
        if not b.is_valid(): ok = False
        else:
            for u in r[2].split():
                m = chess.Move.from_uci(u)
                if m not in b.legal_moves: ok = False; break
                b.push(m)
    except Exception: ok = False
    valid_cache[r[0]] = ok
    return ok
inrange = [r for r in rows if 500 <= r[3] < 2600]
band = lambda r: r[3] // 100
selected = {}; theme_count = collections.Counter(); band_count = collections.Counter()
def take(r):
    selected[r[0]] = r; band_count[band(r)] += 1
    for t in r[6].split(): theme_count[t] += 1
# 1. guarantees: round-robin across bands, most popular first
by_theme = collections.defaultdict(list)
for r in inrange:
    for t in r[6].split(): by_theme[t].append(r)
for t in sorted(REQ, key=lambda t: len(by_theme[t])):  # rarest first
    if theme_count[t] >= 25: continue
    pool = by_theme[t]
    if len(pool) < 25:  # widen to all ratings
        pool = [r for r in rows if t in r[6].split()]
    bands = collections.defaultdict(list)
    for r in sorted(pool, key=key): bands[band(r)].append(r)
    its = [iter(v) for _, v in sorted(bands.items())]
    while theme_count[t] < 25 and its:
        nxt = []
        for it in its:
            if theme_count[t] >= 25: break
            for r in it:
                if r[0] not in selected and valid(r):
                    take(r); nxt.append(it); break
        its = nxt
print('after guarantees', len(selected), file=sys.stderr)
# 2. band quotas
W = {b: (1.5 if 8 <= b <= 18 else 1.0) for b in range(5, 26)}
unit = TOTAL / sum(W.values())
quota = {b: round(unit * w) for b, w in W.items()}
bandpool = collections.defaultdict(list)
for r in inrange: bandpool[band(r)].append(r)
for b in sorted(quota):
    pool = sorted([r for r in bandpool[b] if r[0] not in selected], key=key)[:4000]
    maxpop = max((r[4] for r in pool), default=100)
    while band_count[b] < quota[b] and pool:
        best = None; bs = -1
        for r in pool:
            ts = r[6].split()
            nov = sum(1.0 / (1 + theme_count[t]) ** 0.7 for t in ts)
            s = nov * 10 + r[4] / 100.0 + min(r[5], 20000) / 200000.0
            if s > bs: bs = s; best = r
        pool.remove(best)
        if valid(best): take(best)
out = sorted(selected.values(), key=lambda r: (r[3], r[0]))
with open(outp, 'w', encoding='utf-8', newline='\n') as f:
    for r in out:
        assert valid(r)
        f.write('\t'.join([r[0], r[1], r[2], str(r[3]), r[6]]) + '\n')
print('selected', len(out), 'invalid seen', sum(1 for v in valid_cache.values() if not v), file=sys.stderr)
print('THEMES'); 
for t in REQ: print(f'{t} {theme_count[t]} (avail in range {len(by_theme[t])})')
hist = collections.Counter(r[3] // 100 * 100 for r in out)
print('HIST', ' '.join(f'{k}:{v}' for k, v in sorted(hist.items())))
print('distinct themes', len(theme_count))
