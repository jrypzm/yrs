// A tiny C interface to Stockfish 11 for Swift (imported with -import-objc-header).
// Stockfish runs its normal UCI loop on its own thread; we talk to it with UCI text lines through
// in-memory queues instead of stdin/stdout.
#ifndef YRS_SF_BRIDGE_H
#define YRS_SF_BRIDGE_H

#ifdef __cplusplus
extern "C" {
#endif

/// Start the engine (once; later calls do nothing).
void sf_start(void);
/// Send one UCI command line (without the newline).
void sf_send(const char *line);
/// Wait up to `timeout_ms` for the next line of engine output. Returns 1 and fills `buf` if a line
/// arrived, 0 on timeout.
int sf_read(char *buf, int len, int timeout_ms);

#ifdef __cplusplus
}
#endif
#endif
