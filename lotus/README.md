# lotus

A small, beautiful terminal music player.

It plays the audio in a folder — **every file, from every subfolder, newest first** — and nothing else. A quiet list, a player along the bottom, and a timeline you can drag. Mouse or keyboard.

## Install

**Arch Linux — from source, managed by pacman:**

```sh
git clone --depth 1 https://github.com/jrypzm/yrs.git
cd yrs/lotus
makepkg -si
```

**Or the prebuilt binary:**

```sh
curl -fL https://github.com/jrypzm/yrs/releases/download/lotus/lotus -o lotus
chmod +x lotus && sudo install -Dm755 lotus /usr/bin/lotus && rm lotus
```

It needs ALSA at runtime (almost always already there): `sudo pacman -S --needed alsa-lib`.

**Or with cargo:**

```sh
cd yrs/lotus && cargo build --release
sudo install -Dm755 target/release/lotus /usr/bin/lotus
```

## Use

```sh
lotus            # plays your Music folder
lotus ~/songs    # …or any folder you point it at
```

- **Mouse** — hover a song to highlight it, click to play, scroll to move through the list. Click or drag the timeline to seek.
- **Keys** — `space` play/pause · `↑ ↓` / `j k` move · `enter` play · `← →` seek · `n` / `p` next / previous · `g` / `G` top / bottom · `q` quit.

Plays MP3, FLAC, WAV, Ogg Vorbis, M4A/AAC, Opus, AIFF and more.

## Build

Needs Rust and the ALSA headers (`alsa-lib` on Arch, `libasound2-dev` on Debian/Ubuntu).

```sh
cargo build --release
```

## License

MIT.
