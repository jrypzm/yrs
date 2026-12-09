"""Small brute-force mate solver used to verify lesson puzzles."""
import chess
from functools import lru_cache


def _key(b):
    return b.fen()


_cache = {}


def can_mate(board, n):
    """True if side to move can force checkmate within n of its own moves."""
    if n <= 0:
        return False
    k = (board.fen(), n)
    if k in _cache:
        return _cache[k]
    res = False
    for m in list(board.legal_moves):
        board.push(m)
        if board.is_checkmate():
            board.pop()
            res = True
            break
        if n > 1 and not board.is_game_over() and all_replies_lose(board, n - 1):
            board.pop()
            res = True
            break
        board.pop()
    _cache[k] = res
    return res


def all_replies_lose(board, n):
    """Side to move (defender) is mated within n attacker moves whatever it plays."""
    replies = list(board.legal_moves)
    if not replies:
        return board.is_checkmate()
    for r in replies:
        board.push(r)
        ok = can_mate(board, n)
        board.pop()
        if not ok:
            return False
    return True


def winning_moves(board, n):
    """All moves for side to move that force mate within n moves."""
    out = []
    for m in list(board.legal_moves):
        board.push(m)
        if board.is_checkmate():
            out.append(m)
        elif n > 1 and not board.is_game_over() and all_replies_lose(board, n - 1):
            out.append(m)
        board.pop()
    return out


def check_unique_line(fen, moves):
    """Learner plays even indices. Returns (ok, message)."""
    b = chess.Board(fen)
    learner_moves = (len(moves) + 1) // 2
    for i, u in enumerate(moves):
        m = chess.Move.from_uci(u)
        if m not in b.legal_moves:
            return False, f"illegal {u} at {i}"
        if i % 2 == 0:
            remaining = learner_moves - i // 2
            w = winning_moves(b, remaining)
            if [x.uci() for x in w] != [u]:
                return False, f"ply {i}: winning moves {[x.uci() for x in w]} (expected only {u})"
        b.push(m)
    if not b.is_checkmate():
        return False, "line does not end in mate"
    return True, "ok"
