# Pearl

An offline music player for Android 8 or newer: pure black, white words, one colour borrowed from the cover. It was called yrs. music until build 5, and updates it in place.

It plays the songs saved on your phone. It has no internet permission and keeps nothing anywhere but the phone.

- **Songs.** One list, one header. Search is a word at the top; hold a song for more.
- **The player.** A cover that grows out of the playing strip on a spring, a thin line for time, one sharp button. Swipe the cover to skip, pull it down to close. The file's format and quality sit at the bottom.
- **Up next.** Your own list: Add with search, drag to reorder, swipe to remove. Repeat sends each finished song to the bottom, round and round.
- **Loved.** Tap the heart; the song lands in Loved.
- **Settings.** Only a few, all real: folders, short files, colour from the cover, clean song names (on screen only, files never change).
- **Remembers.** Close it mid-song and it opens at the same moment. A file that can't be played is skipped, not a dead stop.

Download: [yrs-music.apk](https://github.com/jrypzm/yrs/releases/download/music/yrs-music.apk). It installs next to Lotus without replacing it.

On Linux there's [yrs. music for Linux](../music-linux/), a separate app in the same look: [yrs-music-x86_64.AppImage](https://github.com/jrypzm/yrs/releases/download/music-linux/yrs-music-x86_64.AppImage).

## Built on Lotus

Pearl is a modified version of [Lotus](https://github.com/dn0ne/lotus) by dn0ne. The playback engine, library reading and playlists come from Lotus; the interface is new. Changes from Lotus:

- a new interface (`app/src/main/java/com/dn0ne/player/ui`), new icon and name;
- no network code: MusicBrainz lookups are removed, and the internet permission with them;
- lyrics, shuffle and the sleep timer are removed;
- the place in a song is remembered, unplayable files are skipped, and the library is read again only when something changed.

Lotus and Pearl are free software under the GNU General Public License, version 3. See [LICENSE.md](LICENSE.md).

## Build

```
cd music
gradle assembleRelease      # app/build/outputs/apk/release/yrs-music-release.apk
gradle testDebugUnitTest    # renders every screen into app/build/screens
```
