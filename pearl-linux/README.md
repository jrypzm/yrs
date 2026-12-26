# Pearl for Linux

The songs on this computer, played beautifully. The same Pearl as on the phone, for KDE and any other desktop.

- **The player on the left, the songs on the right.** Up next opens beside it, so the player never goes away.
- **Up next** is your own list: add with search, drag, take out. *Repeat this list* sends each finished song to the bottom, round and round.
- **One window, every size.** Narrow it becomes the phone app, tiny it is a mini player (Ctrl M), and F11 fills the screen.
- **One colour from each song's own cover.** No gap between songs. Nothing is drawn while paused.
- **Your desktop's controls:** media keys and KDE's media player, over MPRIS.
- Files are only read, never changed. It never goes online.

## Install on CachyOS or Arch

    cd pearl-linux
    makepkg -si

## Keys

| Key | Does |
|---|---|
| Space | Play or pause |
| ← → | Two seconds back or on |
| Ctrl ← → | Previous or next song |
| ↑ ↓ | Volume |
| Just type, / or Ctrl F | Search |
| Ctrl U | Up next |
| Ctrl L, or just L in full screen | Love |
| Ctrl M, F11 | Mini player, full screen (no mouse there; Esc leaves) |
| Right click | Song details |
| F5 | Look for new music |

## Inside

C++ and Qt Quick, [mpv](https://mpv.io) for the sound, [TagLib](https://taglib.org) for tags and covers. Settings, Loved and the queue live in `~/.local/share/pearl`.

Tests: `cmake -B build -DPEARL_TESTS=ON && cmake --build build && ./build/tests` (needs ffmpeg).

GPL-3.0-or-later. Inter by Rasmus Andersson (OFL).
