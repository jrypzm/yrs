// Runs Stockfish 11's own UCI loop on a dedicated thread (8 MB stack, like Stockfish's search threads),
// with std::cin and std::cout redirected to thread-safe in-memory line queues. Nothing touches the real
// stdin/stdout. This replaces Stockfish's main.cpp; the initialisation is the same.

#include <condition_variable>
#include <chrono>
#include <cstring>
#include <deque>
#include <iostream>
#include <mutex>
#include <pthread.h>
#include <streambuf>
#include <string>

#include "bridge.h"
#include "src/bitboard.h"
#include "src/endgame.h"
#include "src/position.h"
#include "src/search.h"
#include "src/thread.h"
#include "src/tt.h"
#include "src/uci.h"
#include "src/syzygy/tbprobe.h"

namespace PSQT { void init(); }

namespace {

std::mutex inMutex, outMutex;
std::condition_variable inCond, outCond;
std::deque<std::string> inLines, outLines;

/// std::cin reads from here: blocks until a command line is queued.
class InBuf : public std::streambuf {
    std::string cur;
protected:
    int_type underflow() override {
        if (gptr() < egptr()) return traits_type::to_int_type(*gptr());
        std::unique_lock<std::mutex> lk(inMutex);
        inCond.wait(lk, [] { return !inLines.empty(); });
        cur = inLines.front() + "\n";
        inLines.pop_front();
        setg(&cur[0], &cur[0], &cur[0] + cur.size());
        return traits_type::to_int_type(*gptr());
    }
};

/// std::cout writes here: complete lines are queued for Swift to read.
class OutBuf : public std::streambuf {
    std::string line;
protected:
    int_type overflow(int_type c) override {
        if (c == traits_type::eof()) return traits_type::not_eof(c);
        if (c == '\n') {
            std::lock_guard<std::mutex> lk(outMutex);
            outLines.push_back(line);
            if (outLines.size() > 4000) outLines.pop_front();
            line.clear();
            outCond.notify_one();
        } else {
            line.push_back(char(c));
        }
        return c;
    }
};

InBuf inBuf;
OutBuf outBuf;
std::once_flag started;

void* engineMain(void*) {
    UCI::init(Options);
    PSQT::init();
    Bitboards::init();
    Position::init();
    Bitbases::init();
    Endgames::init();
    Threads.set(Options["Threads"]);
    Search::clear();
    char name[] = "stockfish";
    char* argv[] = { name, nullptr };
    UCI::loop(1, argv);
    return nullptr;
}

} // namespace

extern "C" void sf_start(void) {
    std::call_once(started, [] {
        std::cin.rdbuf(&inBuf);
        std::cout.rdbuf(&outBuf);
        pthread_attr_t attr;
        pthread_attr_init(&attr);
        pthread_attr_setstacksize(&attr, 8 * 1024 * 1024);
        pthread_t t;
        pthread_create(&t, &attr, engineMain, nullptr);
        pthread_detach(t);
    });
}

extern "C" void sf_send(const char* line) {
    std::lock_guard<std::mutex> lk(inMutex);
    inLines.emplace_back(line);
    inCond.notify_one();
}

extern "C" int sf_read(char* buf, int len, int timeout_ms) {
    std::unique_lock<std::mutex> lk(outMutex);
    if (!outCond.wait_for(lk, std::chrono::milliseconds(timeout_ms), [] { return !outLines.empty(); })) return 0;
    std::string s = outLines.front();
    outLines.pop_front();
    if (len <= 0) return 1;
    std::strncpy(buf, s.c_str(), size_t(len - 1));
    buf[len - 1] = 0;
    return 1;
}
