# Stockfish 11

Unmodified source of Stockfish 11 (tag `sf_11`, commit c3483fa9a7d7c0ffa9fcc32b467ca844cfb63790,
from https://github.com/official-stockfish/Stockfish), minus `main.cpp`, `Makefile` and the tests.
Licensed under the GNU GPL v3 — see `Copying.txt`; authors in `AUTHORS`.

`bridge.cpp` / `bridge.h` replace `main.cpp`: they run Stockfish's normal UCI loop on its own thread and
redirect `std::cin`/`std::cout` to in-memory line queues, so the Swift app can talk UCI to it
(`Sources/Stockfish.swift`). Built by `build.sh` with `clang++ -std=c++11 -O3 -DNDEBUG -DIS_64BIT`.
