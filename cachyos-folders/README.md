# yrs. folders for CachyOS (KDE Plasma)

The same hundred material folders as the Linux Mint version, for Dolphin, the KDE desktop and KDE
file dialogs. Denim, leather, marble, felt, puffer, wood, see-through plastic, metal and more.
Every folder gets its own design, and folders side by side never share one.

![Dolphin 26.12 on Plasma 6.8 with yrs. folders](dolphin.png)

![The hundred designs](../mint-folders/preview.png)

## Install

Paste this into Konsole (it works in fish, bash and zsh):

```sh
curl -fsSL https://github.com/jrypzm/yrs/releases/download/cachyos-folders/install-yrs-folders.sh | sh
```

Then close and reopen Dolphin once.

## Undo

```sh
curl -fsSL https://github.com/jrypzm/yrs/releases/download/cachyos-folders/install-yrs-folders.sh | sh -s -- --undo
```

Undo takes off every design it put on, deletes only the `.directory` files it created, switches the
"Folders" preview back on, and removes the pictures and the service.

## What it does

- KDE shows a folder's own icon from a small `.directory` file inside it, the same file Dolphin writes
  when you pick an icon in *Properties*. A small background service (`yrs-folders`, a systemd user
  service, Python standard library only) writes that file.
- Your home folder and Desktop get their designs straight away. Any other folder's subfolders get theirs
  the moment you open it, and new, moved and renamed folders get one as they appear. Open windows update
  live, so you don't have to press F5.
- A folder keeps its design. It is remembered in `~/.local/share/yrs-folders/chosen.json`, which works
  the same way as the Mint version, and a renamed folder keeps its look.
- These are left alone: folders where you chose an icon or colour yourself, hidden folders, git
  repositories (so git never sees a new file), `node_modules`, read-only folders, network drives, cloud
  (FUSE) mounts and USB drives.
- Your icon size and view mode stay as they are.
- Dolphin and the desktop normally draw a folder's photos over its icon (the "Folders" preview). That
  would cover the design, so only that one preview is switched off. Every file thumbnail stays.

## Building

`python3 make.py` puts `yrs-folders-kde.py` into `install-yrs-folders.sh`, together with the checksum of
`../mint-folders/yrs-folders-designs.tar.gz`, the same pack the Mint version uses. Run the tests with
`python3 -m unittest -v test_yrs_folders`. A push publishes both files to the `cachyos-folders` release.
