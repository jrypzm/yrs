import sys, io, chess, chess.pgn
d = sys.argv[1]; outp = sys.argv[2]
best = {}; order = []; rows = 0; bad = 0
for x in 'abcde':
    lines = open(f'{d}/{x}.tsv', encoding='utf-8').read().splitlines()
    for ln in lines[1:]:
        if not ln.strip(): continue
        eco, name, pgn = ln.split('\t')
        rows += 1
        g = chess.pgn.read_game(io.StringIO(pgn))
        if g is None or g.errors: bad += 1; print('bad', ln, g and g.errors, file=sys.stderr); continue
        b = g.end().board(); plies = len(b.move_stack)
        key = ' '.join(b.fen().split()[:3])
        if key not in best: order.append(key); best[key] = (plies, eco, name)
        elif plies < best[key][0]: best[key] = (plies, eco, name)
with open(outp, 'w', encoding='utf-8', newline='\n') as f:
    for k in order:
        p, eco, name = best[k]
        assert '\t' not in name
        f.write(f'{k}\t{eco}\t{name}\n')
print('rows', rows, 'bad', bad, 'unique', len(order))
