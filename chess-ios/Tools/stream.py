import sys, io, csv, zstandard
out = open(sys.argv[1], 'w')
r = zstandard.ZstdDecompressor().stream_reader(sys.stdin.buffer)
t = io.TextIOWrapper(r, encoding='utf-8', newline='')
rd = csv.reader(t)
hdr = next(rd); print(hdr, file=sys.stderr)
n = k = 0
for row in rd:
    n += 1
    try:
        pid, fen, moves, rating, rd_, pop, plays, themes = row[:8]
        if int(pop) >= 80 and int(plays) >= 500 and int(rd_) <= 90:
            nm = len(moves.split())
            if 2 <= nm <= 8:
                out.write('\t'.join([pid, fen, moves, rating, pop, plays, themes]) + '\n'); k += 1
    except Exception:
        pass
print('rows', n, 'kept', k, file=sys.stderr)
