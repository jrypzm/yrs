# yrs. folders for CachyOS (KDE Plasma) — plan

Research only. Nothing below is built until you say "build".

## 1. What we have (from the repo and its history)

`mint-folders/` is **yrs. folders for Linux Mint**:

- **100 material folder designs** (denim, leather, marble with gold veins, felt with sleepy faces, puffer, wood, see-through plastic, brushed metal, corduroy, canvas, cork, terrazzo, carbon, velvet, scribbled paper, foil, concrete, tartan, camo, glitter). They are drawn as SVG in `designs/draw.js`, rendered in Chromium, and saved as 256×256 transparent PNGs in `designs/png/001–100.png`.
- They are packed into `yrs-folders-designs.tar.gz` (4.4 MB, sha256 `c41532c2…`), which is published on the `mint-folders` release.
- **A different design for every folder.** Folders that sit together never share a design until a place holds more than 100. The choice is fixed per folder (a SHA-1 order of path + design) and kept in `~/.local/share/yrs-folders/chosen.json`, so a folder keeps its look.
- Folders you gave your own icon are left alone. Undo clears only the icons it set, using the list in `tagged`.
- It needs no root, and makes no network use after install.
- Install is one line: `curl -fsSL …/install-yrs-folders.sh | sh`, with `--undo` to remove it.

What you asked for over the five versions, and the problems fixed along the way (git history, 18 Nov 2026):

| Version | What changed | Lesson for KDE |
|---|---|---|
| ca5798c | Black glass folders with each folder's name and item count on the front | — |
| ae49f58 | Bigger, name alone in large type, **installer set Nemo to large icons** | — |
| 2dd88b8 | Replaced with the **100 material designs, a different one per folder** | This is the design to port, exactly |
| df0b5b8 | **Stop changing your icon size**, and put back the size the earlier version changed | Never change your view or zoom settings |
| 92282d9 | **Desktop folders didn't get designs** until the desktop program restarted; added "press F5" hint | Desktop and open windows must update live, with no restart and no F5 |

The previous chat about Mint isn't in this session's transcript. The table above comes from the commits.

## 2. How KDE does per-folder icons (December 2026)

CachyOS currently ships Plasma 6.8.4, Dolphin 26.12.0 and KIO/KF 6.33. Its default shell is fish.

- **The only mechanism is a `.directory` file inside the folder**: `[Desktop Entry]` / `Icon=/absolute/path.png`. This was read in KIO master (`KFileItem::iconFromDirectoryFile`).
  - Dolphin, the Plasma desktop and KDE file dialogs all honour it, absolute PNG paths included.
  - There is no xattr icon support. Dolphin 24.12+ moved only *view settings* to xattrs and keeps `[Desktop Entry]` in `.directory`.
  - KDE's own "folder color" menu writes `Icon=folder-red` and so on the same way.
- **There is no Python plugin API in Dolphin**, so there's nothing like the Nemo plugin. The KDE version has to be a small background service.
- **Live refresh:** this is exactly what Dolphin's own "Set folder icon" does. Write `.directory` atomically, which changes the folder's mtime, then emit the D-Bus signal `org.kde.KDirNotify.FilesChanged(as)` on `/` with the folder's `file://` URL.
  - Open Dolphin windows and the desktop then update at once. This fixes the Mint "restart the desktop / press F5" problem.
- **Folder previews cover custom icons.**
  - Dolphin and the desktop draw up to 4 thumbnails of a folder's pictures *on top of* its custom icon. This is the "Folders" preview plugin, `directorythumbnail`, and it is on by default.
  - Folders with no pictures inside are unaffected.
  - There is no per-folder switch (bug 505148, open).
- Other known bugs:
  - 528115: Dolphin hang when the icon file is unreadable. Fix: keep designs on the local disk, check each is readable, and undo the icons *before* deleting the pictures.
  - 172759: Dolphin caches a picture by its path. Fix: never overwrite a design in place.
  - 526709: Qt aspect bug. Only affects non-square pictures; ours are square.
- `.directory` would show up as an untracked file in git repos, so the service skips folders inside git repos.
  - Baloo ignores it, Nextcloud already excludes it, and read-only or root-owned folders are skipped.

## 3. What gets built (on "build")

`cachyos-folders/` in the repo, plus a `cachyos-folders` release and its CI workflow, same as Mint.

1. **The exact same 100 designs.** The same pack file and checksum, so the look is identical.
2. **`yrs-folders-kde.py`**: one Python file, standard library only, run as a `systemd --user` service.
   - It uses the **same choosing logic** as the Nemo plugin, ported line for line: neighbours differ, the choice is fixed per folder, and `chosen.json` stays the same.
   - **When a folder is opened (listed), its subfolders get their designs**, like Nemo did for the folders it showed. This uses raw inotify through ctypes: no extra packages, no root.
     - Home and Desktop are done right away.
     - New, moved-in and renamed folders get one too.
   - It writes `Icon=` without touching anything else in an existing `.directory`.
   - It skips:
     - folders where you set your own icon or colour
     - hidden folders, git repos, `node_modules`
     - read-only folders and network mounts
     - USB drives (off by default)
   - Then it sends `FilesChanged`, so Dolphin and the desktop update live.
3. **One copy-paste installer**: `curl -fsSL https://github.com/jrypzm/yrs/releases/download/cachyos-folders/install-yrs-folders.sh | sh`. It works the same from fish, bash or zsh.
   - It downloads and checks the pack, installs the service and starts it.
   - It never changes your icon size or view mode.
   - It says what to install if something is missing, e.g. `sudo pacman -S python`.
4. **Undo with the same line plus `-s -- --undo`.** It stops the service, removes only the icons it set (and `.directory` files it created), refreshes the windows, then deletes the pictures.
5. **Checks before release:**
   - Unit tests for the choosing and `.directory` editing.
   - `sh -n` and shellcheck on the installer.
   - A real run in an **Arch container with the current Dolphin and Plasma desktop** (Docker is available here), with screenshots of Dolphin and the desktop like the Mint preview.

## 4. One decision for you

Folder previews draw pictures *over* the designs, but only on folders that hold photos. The Mint lesson was "don't change my settings", so the choice is yours:

- **A (recommended):** the installer turns off just the "Folders" preview in Dolphin and on the desktop. File thumbnails stay. Undo turns it back on exactly as it was.
- **B:** change nothing. Folders with photos show photo tiles over the design.

Unless you say otherwise, I'll build A.
