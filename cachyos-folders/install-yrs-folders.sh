#!/bin/sh
# yrs. folders for CachyOS (KDE Plasma): a hundred material folders for Dolphin and the desktop,
# a different one for every folder.
#   install:  curl -fsSL https://github.com/jrypzm/yrs/releases/download/cachyos-folders/install-yrs-folders.sh | sh
#   undo:     curl -fsSL https://github.com/jrypzm/yrs/releases/download/cachyos-folders/install-yrs-folders.sh | sh -s -- --undo
# Works the same from fish, bash or zsh. No root. Nothing reaches the internet after the install.
set -eu

PACK_URL=${YRS_FOLDERS_PACK:-https://github.com/jrypzm/yrs/releases/download/cachyos-folders/yrs-folders-designs.tar.gz}
PACK_SHA=c41532c2d645d8aaf34666aebedf265cb4157717f8d81fa1d1ce1bf5543ae830
DATA=${XDG_DATA_HOME:-$HOME/.local/share}
CONF=${XDG_CONFIG_HOME:-$HOME/.config}
KEEP=$DATA/yrs-folders
APP=$KEEP/yrs-folders-kde.py
UNIT_DIR=$CONF/systemd/user
UNIT=$UNIT_DIR/yrs-folders.service
SHORT=$(printf '%s' "$PACK_SHA" | cut -c1-12)
DESIGNS=$KEEP/designs-$SHORT

say() { printf '%s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

# ---- folder previews: Dolphin and the desktop draw a folder's photos over its icon ("Folders" preview).
# Only that one preview is switched off; every file thumbnail stays. Undo puts it back as it was.

thumb_plugins() {   # every preview Dolphin knows, by id (what it uses when you never changed the list)
  {
    for d in /usr/lib/qt6/plugins/kf6/thumbcreator /usr/lib64/qt6/plugins/kf6/thumbcreator /usr/local/lib/qt6/plugins/kf6/thumbcreator; do
      for f in "$d"/*.so; do [ -e "$f" ] && basename "$f" .so; done
    done
    old_ifs=$IFS; IFS=:
    for d in "$DATA" ${XDG_DATA_DIRS:-/usr/local/share:/usr/share}; do
      for f in "$d"/thumbnailers/*.thumbnailer; do
        [ -e "$f" ] && grep -q '^Exec=' "$f" && grep -q '^MimeType=' "$f" && basename "$f" .thumbnailer
      done
    done
    IFS=$old_ifs
  } 2>/dev/null | awk 'NF && !seen[$0]++' || true
}
without_folders() { printf '%s' "$1" | tr ',' '\n' | grep -vx directorythumbnail | paste -sd, - || true; }

plasma_js() {
  have dbus-send || return 1
  dbus-send --session --print-reply=literal --dest=org.kde.plasmashell /PlasmaShell \
    org.kde.PlasmaShell.evaluateScript string:"$1" 2>/dev/null | sed 's/^ *//'
}

folder_previews_off() {
  defaults=$(thumb_plugins | grep -vx textthumbnail | paste -sd, - || true)
  if have kreadconfig6 && have kwriteconfig6; then
    cur=$(kreadconfig6 --file dolphinrc --group PreviewSettings --key Plugins --default __unset__)
    if [ "$cur" = __unset__ ]; then list=$defaults; else list=$cur; fi
    case ",$list," in
      *,directorythumbnail,*)
        new=$(without_folders "$list")
        [ -f "$KEEP/previews-dolphin" ] || printf '%s\n%s\n' "$cur" "$new" > "$KEEP/previews-dolphin"
        kwriteconfig6 --file dolphinrc --group PreviewSettings --key Plugins "$new" ;;
    esac
  fi
  [ -f "$KEEP/previews-desktop" ] && return 0
  saved=$(plasma_js "var def = '$defaults'.split(','); var saved = [];
desktops().forEach(function (d) {
  d.currentConfigGroup = ['General'];
  var cur = String(d.readConfig('previewPlugins', ''));
  var list = cur ? cur.split(',') : def.slice();
  if (list.indexOf('directorythumbnail') < 0) return;
  saved.push(d.id + '=' + cur);
  d.writeConfig('previewPlugins', list.filter(function (x) { return x != 'directorythumbnail'; }));
  d.reloadConfig();
});
print(saved.join(';'));") || saved=""
  [ -n "$saved" ] && printf '%s\n' "$saved" > "$KEEP/previews-desktop"
  return 0
}

folder_previews_back() {
  if [ -f "$KEEP/previews-dolphin" ] && have kreadconfig6 && have kwriteconfig6; then
    was=$(sed -n 1p "$KEEP/previews-dolphin"); wrote=$(sed -n 2p "$KEEP/previews-dolphin")
    cur=$(kreadconfig6 --file dolphinrc --group PreviewSettings --key Plugins --default __unset__)
    if [ "$cur" = "$wrote" ]; then
      if [ "$was" = __unset__ ]; then
        kwriteconfig6 --file dolphinrc --group PreviewSettings --key Plugins --delete
      else
        kwriteconfig6 --file dolphinrc --group PreviewSettings --key Plugins "$was"
      fi
    elif [ "$cur" != __unset__ ]; then   # you changed the list since: only switch "Folders" back on
      case ",$cur," in *,directorythumbnail,*) ;; *) kwriteconfig6 --file dolphinrc --group PreviewSettings --key Plugins "$cur,directorythumbnail" ;; esac
    fi
  fi
  if [ -f "$KEEP/previews-desktop" ]; then
    plasma_js "var saved = '$(cat "$KEEP/previews-desktop")'.split(';');
desktops().forEach(function (d) {
  saved.forEach(function (s) {
    var i = s.indexOf('='); if (i < 0 || s.slice(0, i) != String(d.id)) return;
    var v = s.slice(i + 1);
    d.currentConfigGroup = ['General'];
    d.writeConfig('previewPlugins', v ? v.split(',') : []);
    d.reloadConfig();
  });
});" >/dev/null || true
  fi
}

stop_service() {
  if have systemctl; then
    systemctl --user disable --now yrs-folders.service >/dev/null 2>&1 || true
  fi
}

# ---------------------------------------------------------------- undo

if [ "${1:-}" = "--undo" ]; then
  stop_service
  rm -f "$UNIT"
  have systemctl && systemctl --user daemon-reload >/dev/null 2>&1 || true
  # the icons come off first, while the pictures they point at still exist
  if [ -f "$APP" ] && have python3; then
    python3 "$APP" undo || true
  fi
  folder_previews_back
  rm -rf "$KEEP"
  say "Your folders are back to your theme's icons."
  say "Close and reopen Dolphin once to get folder previews back."
  exit 0
fi

# ---------------------------------------------------------------- install

if ! have python3; then
  say "This needs Python. Install it, then run this again:" >&2
  say "  sudo pacman -S python" >&2
  exit 1
fi
if ! have systemctl || ! systemctl --user show-environment >/dev/null 2>&1; then
  say "Run this from your desktop session (Konsole), not over ssh or a TTY." >&2
  exit 1
fi
for tool in curl sha256sum tar; do
  have "$tool" || { say "This needs $tool: sudo pacman -S $tool" >&2; exit 1; }
done
have dolphin || say "(Dolphin isn't installed; the designs will still show on the desktop and in file dialogs.)"

mkdir -p "$KEEP" "$UNIT_DIR"
if [ ! -d "$DESIGNS" ]; then
  say "Fetching the hundred folders..."
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  curl -fsSL "$PACK_URL" -o "$tmp/pack.tar.gz"
  got=$(sha256sum "$tmp/pack.tar.gz" | cut -d' ' -f1)
  if [ "$got" != "$PACK_SHA" ]; then
    say "The download didn't match what was published. Nothing was changed; try again in a minute." >&2
    exit 1
  fi
  mkdir -p "$tmp/designs"
  tar -xzf "$tmp/pack.tar.gz" -C "$tmp/designs"
  [ "$(find "$tmp/designs" -name "*.png" | wc -l)" -eq 100 ] || { say "The download was incomplete. Nothing was changed; try again." >&2; exit 1; }
  chmod 755 "$tmp/designs"; chmod 644 "$tmp/designs"/*.png
  mv "$tmp/designs" "$DESIGNS"
fi

stop_service
cat > "$APP" <<'PY'
#!/usr/bin/env python3
# yrs. folders for KDE Plasma: one hundred material folders for Dolphin and the
# desktop. Denim, leather, marble, felt, puffer, wood, see-through plastic,
# metal and more. Every folder gets its own, and folders side by side never
# share one.
#
# KDE shows a folder's own icon when the folder holds a ".directory" file with
# "Icon=" under "[Desktop Entry]" (the same thing Dolphin's "Properties > icon"
# writes). When a folder is opened, this gives each folder inside it a design
# and writes that line; new folders get one as they appear. Folders that
# already have an icon or colour you chose yourself are left alone, and so are
# hidden folders, git repositories and network drives.
#
#   yrs-folders-kde.py run      the background service (started by systemd)
#   yrs-folders-kde.py undo     take every design off again
#   yrs-folders-kde.py repoint  move icons onto the current pictures folder

import ctypes
import ctypes.util
import errno
import hashlib
import json
import os
import re
import select
import shutil
import signal
import stat
import struct
import subprocess
import sys
import time
import urllib.parse

HOME = os.path.realpath(os.path.expanduser("~"))
DATA = os.environ.get("XDG_DATA_HOME") or os.path.join(HOME, ".local", "share")
KEEP = os.path.join(DATA, "yrs-folders")
ROOT = HOME                                    # where folders get designs
DESIGNS = os.path.join(KEEP, "designs")        # set from --designs by the service
TAGGED = os.path.join(KEEP, "tagged")
CHOSEN = os.path.join(KEEP, "chosen.json")

DOTDIR = ".directory"
SKIP_NAMES = {"node_modules", "__pycache__", "lost+found"}
REMOTE = {"nfs", "nfs4", "cifs", "smb3", "smbfs", "9p", "afs", "ceph", "glusterfs", "davfs", "sshfs", "autofs"}
WAIT_NEW = 2.0      # a new folder waits this long, so "git clone" has made its .git before we look
AGAIN = 3.0         # the same folder opened again within this many seconds is not looked at twice


def configure(root=None, keep=None, designs=None):
    global ROOT, KEEP, DESIGNS, TAGGED, CHOSEN
    if root:
        ROOT = os.path.realpath(root)
    if keep:
        KEEP = keep
        DESIGNS = os.path.join(keep, "designs")
    if designs:
        DESIGNS = designs
    TAGGED = os.path.join(KEEP, "tagged")
    CHOSEN = os.path.join(KEEP, "chosen.json")


def log(*a):
    print("yrs-folders:", *a, file=sys.stderr, flush=True)


def ours(icon):
    return "/yrs-folders/" in icon


# ---------------------------------------------------------------- which design each folder has

class Book:
    """Which design each folder has, grouped by the folder it sits in (the same file the Nemo version keeps)."""

    def __init__(self):
        try:
            self.designs = sorted(f for f in os.listdir(DESIGNS) if f.endswith(".png"))
        except OSError:
            self.designs = []
        try:
            with open(CHOSEN, encoding="utf-8") as f:
                self.by_parent = json.load(f)
            if not isinstance(self.by_parent, dict):
                self.by_parent = {}
        except (OSError, ValueError):
            self.by_parent = {}
        self.dirty = False
        self._alive = {}

    def alive(self, parent):
        """Names of the folders in parent right now (looked up at most every two seconds)."""
        t, names = self._alive.get(parent, (0.0, None))
        if names is None or time.monotonic() - t > 2:
            try:
                names = set(os.listdir(parent))
            except OSError:
                names = set()
            self._alive[parent] = (time.monotonic(), names)
        return names

    def pick(self, path, current=None):
        parent, name = os.path.split(path.rstrip("/"))
        here = self.by_parent.setdefault(parent, {})
        have = here.get(name)
        if have in self.designs:
            return have
        # designs held by the folder's neighbours (folders since deleted or renamed give theirs back)
        alive = self.alive(parent)
        if name not in alive:            # a folder newer than our last look: look again
            self._alive.pop(parent, None)
            alive = self.alive(parent)
        taken = {d for n, d in here.items() if n != name and n in alive}
        if current in self.designs and current not in taken:
            choice = current          # a folder that was moved or renamed keeps its look
        else:
            # a fixed order for this folder, so the choice does not depend on luck
            order = sorted(self.designs, key=lambda d: hashlib.sha1(f"{path}\0{d}".encode()).digest())
            choice = next((d for d in order if d not in taken), order[0])
        here[name] = choice
        self.dirty = True
        return choice

    def save(self):
        if not self.dirty:
            return
        self.dirty = False
        try:
            os.makedirs(KEEP, exist_ok=True)
            tmp = CHOSEN + ".tmp"
            with open(tmp, "w", encoding="utf-8") as f:
                json.dump(self.by_parent, f)
            os.replace(tmp, CHOSEN)
        except OSError:
            pass


def remember(path):
    try:
        os.makedirs(KEEP, exist_ok=True)
        with open(TAGGED, "a", encoding="utf-8", errors="surrogateescape") as f:
            f.write(path + "\n")
    except OSError:
        pass


# ---------------------------------------------------------------- the .directory file

def _is_icon_key(key):
    key = key.strip()
    return key == "Icon" or key.startswith("Icon[$")      # not the translated Icon[de] and so on


def _unescape(v):
    out, i = [], 0
    while i < len(v):
        c = v[i]
        if c == "\\" and i + 1 < len(v):
            n = v[i + 1]
            out.append({"s": " ", "t": "\t", "n": "\n", "r": "\r", "\\": "\\"}.get(n, "\\" + n))
            i += 2
        else:
            out.append(c)
            i += 1
    return "".join(out)


def _escape(v):
    v = v.replace("\\", "\\\\").replace("\n", "\\n").replace("\t", "\\t")
    return "\\s" + v[1:] if v.startswith(" ") else v


def read_icon(text):
    """The folder's icon from a .directory text, or None."""
    group = None
    for line in text.splitlines():
        s = line.strip()
        if s.startswith("["):
            group = s
            continue
        if group == "[Desktop Entry]" and "=" in s and not s.startswith("#"):
            k, v = s.split("=", 1)
            if _is_icon_key(k):
                return _unescape(v.strip())
    return None


def set_icon(text, icon):
    """The .directory text with Icon= set, everything else kept as it was."""
    lines = text.splitlines()
    entry = "Icon=" + _escape(icon)
    group, start = None, None
    for i, line in enumerate(lines):
        s = line.strip()
        if s.startswith("["):
            group = s
            if s == "[Desktop Entry]" and start is None:
                start = i
            continue
        if group == "[Desktop Entry]" and "=" in s and not s.startswith("#") and _is_icon_key(s.split("=", 1)[0]):
            lines[i] = entry
            return "\n".join(lines) + "\n"
    if start is not None:
        lines.insert(start + 1, entry)
    else:
        if lines and lines[-1].strip():
            lines.append("")
        lines += ["[Desktop Entry]", entry]
    return "\n".join(lines) + "\n"


def remove_icon(text):
    """The .directory text without our Icon= line; "" when nothing else is left in it."""
    lines, group, out = text.splitlines(), None, []
    for line in lines:
        s = line.strip()
        if s.startswith("["):
            group = s
        elif group == "[Desktop Entry]" and "=" in s and not s.startswith("#") and _is_icon_key(s.split("=", 1)[0]) \
                and ours(_unescape(s.split("=", 1)[1].strip())):
            continue
        out.append(line)
    # drop a [Desktop Entry] header that has nothing under it any more
    tidy = []
    for i, line in enumerate(out):
        if line.strip() == "[Desktop Entry]":
            rest = out[i + 1:]
            nxt = next((r for r in rest if r.strip()), None)
            if nxt is None or nxt.strip().startswith("["):
                continue
        tidy.append(line)
    while tidy and not tidy[-1].strip():
        tidy.pop()
    while tidy and not tidy[0].strip():
        tidy.pop(0)
    return "\n".join(tidy) + "\n" if tidy else ""


def read_dotdir(path):
    """(text, mode) of the folder's .directory, (None, None) if it has none, or False if it can't be used."""
    f = os.path.join(path, DOTDIR)
    try:
        st = os.lstat(f)
    except FileNotFoundError:
        return None, None
    except OSError:
        return False, None
    if not stat.S_ISREG(st.st_mode) or st.st_size > 256 * 1024:
        return False, None
    try:
        with open(f, encoding="utf-8", errors="surrogateescape") as h:
            return h.read(), stat.S_IMODE(st.st_mode)
    except OSError:
        return False, None


def write_dotdir(path, text, mode):
    """Replace the folder's .directory in one step (which also tells KDE the folder changed)."""
    f = os.path.join(path, DOTDIR)
    if not text:
        try:
            os.unlink(f)
            return True
        except FileNotFoundError:
            return True
        except OSError:
            return False
    tmp = os.path.join(path, f"{DOTDIR}.yrs-{os.getpid()}")
    try:
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_CLOEXEC, mode or 0o644)
        with os.fdopen(fd, "w", encoding="utf-8", errors="surrogateescape") as h:
            h.write(text)
        os.chmod(tmp, mode or 0o644)
        os.replace(tmp, f)
        return True
    except OSError:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        return False


# ---------------------------------------------------------------- which folders take part

_mounts = {"at": 0.0, "types": {}}


def _mount_type(path):
    if time.monotonic() - _mounts["at"] > 5:
        types = {}
        try:
            with open("/proc/self/mountinfo", encoding="utf-8", errors="replace") as f:
                for line in f:
                    left, _, right = line.partition(" - ")
                    point = re.sub(r"\\([0-7]{3})", lambda m: chr(int(m.group(1), 8)), left.split()[4])
                    types[point] = right.split()[0]
        except (OSError, IndexError):
            pass
        _mounts.update(at=time.monotonic(), types=types)
    return _mounts["types"].get(path, "")


def remote(path):
    """A network drive or a FUSE mount (cloud drives, sshfs, rclone): never touched."""
    if not os.path.ismount(path):
        return False
    t = _mount_type(path)          # "" for a btrfs subvolume, which is just part of your disk
    return t in REMOTE or t.startswith("fuse")


def repo(path):
    return os.path.lexists(os.path.join(path, ".git"))


def skipped_name(name):
    return name.startswith(".") or name in SKIP_NAMES


def takes_part(path):
    """Whether a folder may get a design."""
    if path == ROOT or not path.startswith(ROOT + os.sep):
        return False
    if skipped_name(os.path.basename(path)) or os.path.islink(path) or not os.path.isdir(path):
        return False
    if repo(path) or remote(path):
        return False
    return os.access(path, os.W_OK | os.X_OK)


def walk(top, limit=None):
    """Every folder under top that takes part (top included), never going into hidden folders,
    git repositories or network drives."""
    out, stack = [], [top]
    while stack:
        d = stack.pop()
        out.append(d)
        if limit is not None and len(out) >= limit:
            break
        try:
            with os.scandir(d) as it:
                kids = [e.path for e in it if not skipped_name(e.name) and e.is_dir(follow_symlinks=False)]
        except OSError:
            continue
        for k in sorted(kids, reverse=True):
            if not repo(k) and not remote(k):
                stack.append(k)
    return out


def subfolders(path):
    try:
        with os.scandir(path) as it:
            return sorted(e.path for e in it if not skipped_name(e.name) and e.is_dir(follow_symlinks=False))
    except OSError:
        return []


def desktop_dir():
    conf = os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config")
    try:
        with open(os.path.join(conf, "user-dirs.dirs"), encoding="utf-8") as f:
            for line in f:
                if line.startswith("XDG_DESKTOP_DIR="):
                    v = line.split("=", 1)[1].strip().strip('"')
                    return os.path.realpath(v.replace("$HOME", HOME))
    except OSError:
        pass
    return os.path.join(HOME, "Desktop")


# ---------------------------------------------------------------- dressing and undressing

def dress(path, book):
    """Give one folder its design. True when its icon changed."""
    if not takes_part(path):
        return False
    text, mode = read_dotdir(path)
    if text is False:
        return False
    current = read_icon(text) if text else None
    if current and not ours(current):
        return False                       # an icon or colour you chose yourself
    design = book.pick(path, os.path.basename(current) if current else None)
    want = os.path.join(DESIGNS, design)
    if current == want:
        return False
    if not os.access(want, os.R_OK):       # never point KDE at a picture it can't read
        return False
    if not write_dotdir(path, set_icon(text or "", want), mode):
        return False
    if not current:
        remember(path)
    return True


def undress(path):
    """Take our design off one folder. True when its icon changed."""
    text, mode = read_dotdir(path)
    if not text:
        return False
    current = read_icon(text)
    if not current or not ours(current):
        return False
    return write_dotdir(path, remove_icon(text), mode)


def repoint(path):
    """Point a folder's design at the current pictures folder, keeping the same design."""
    text, mode = read_dotdir(path)
    if not text:
        return False
    current = read_icon(text)
    if not current or not ours(current):
        return False
    want = os.path.join(DESIGNS, os.path.basename(current))
    if current == want or not os.access(want, os.R_OK):
        return False
    return write_dotdir(path, set_icon(text, want), mode)


def to_url(path):
    # the way KDE writes a folder's address: only characters that would break a URL are encoded
    return "file://" + "".join(c if c not in "%#?" and 31 < ord(c) != 127 else urllib.parse.quote(c) for c in path)


def refresh(paths):
    """Tell Dolphin, the desktop and file dialogs that these folders changed (the same signal
    Dolphin sends after "Properties > icon"), so open windows update at once."""
    paths = list(dict.fromkeys(paths))
    for i in range(0, len(paths), 200):
        urls = [to_url(p) for p in paths[i:i + 200]]
        if shutil.which("gdbus"):
            arg = "[" + ", ".join("'" + u.replace("\\", "\\\\").replace("'", "\\'") + "'" for u in urls) + "]"
            cmd = ["gdbus", "emit", "--session", "--object-path", "/", "--signal", "org.kde.KDirNotify.FilesChanged", arg]
        elif shutil.which("dbus-send"):
            cmd = ["dbus-send", "--session", "--type=signal", "/", "org.kde.KDirNotify.FilesChanged",
                   "array:string:" + ",".join(u.replace(",", "%2C") for u in urls)]
        else:
            return
        try:
            subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=10, check=False)
        except (OSError, subprocess.SubprocessError):
            pass


def everywhere():
    """Folders that may hold one of our icons: the ones we noted, and every folder we'd ever visit."""
    seen = []
    try:
        with open(TAGGED, encoding="utf-8", errors="surrogateescape") as f:
            seen += [line.rstrip("\n") for line in f if line.strip()]
    except OSError:
        pass
    seen += walk(ROOT)
    return [p for p in dict.fromkeys(seen) if os.path.isdir(p)]


def undo_all():
    changed = [p for p in everywhere() if undress(p)]
    refresh(changed)
    return changed


def repoint_all():
    changed = [p for p in everywhere() if repoint(p)]
    refresh(changed)
    return changed


# ---------------------------------------------------------------- watching folders (inotify)

IN_OPEN, IN_MOVED_FROM, IN_MOVED_TO, IN_CREATE = 0x20, 0x40, 0x80, 0x100
IN_DELETE_SELF, IN_Q_OVERFLOW, IN_IGNORED, IN_ISDIR = 0x400, 0x4000, 0x8000, 0x40000000
IN_ONLYDIR, IN_DONT_FOLLOW, IN_EXCL_UNLINK = 0x01000000, 0x02000000, 0x04000000
IN_NONBLOCK, IN_CLOEXEC = 0o4000, 0o2000000
MASK = IN_OPEN | IN_CREATE | IN_MOVED_FROM | IN_MOVED_TO | IN_DELETE_SELF | IN_ONLYDIR | IN_DONT_FOLLOW | IN_EXCL_UNLINK
EVENT = struct.Struct("iIII")


class Watcher:
    def __init__(self):
        self.libc = ctypes.CDLL(ctypes.util.find_library("c") or "libc.so.6", use_errno=True)
        self.fd = self.libc.inotify_init1(IN_NONBLOCK | IN_CLOEXEC)
        if self.fd < 0:
            raise OSError(ctypes.get_errno(), "inotify_init1")
        self.paths, self.wds = {}, {}       # wd -> path, path -> wd
        try:
            with open("/proc/sys/fs/inotify/max_user_watches") as f:
                limit = int(f.read())
        except (OSError, ValueError):
            limit = 8192
        self.budget = max(1000, min(limit // 2, 250000))   # leave room for Dolphin, Baloo and the rest
        self.full = False

    def add(self, path):
        if path in self.wds or len(self.wds) >= self.budget:
            return
        wd = self.libc.inotify_add_watch(self.fd, os.fsencode(path), MASK)
        if wd < 0:
            if ctypes.get_errno() == errno.ENOSPC and not self.full:
                self.full = True
                log("the system's folder-watch limit is reached; deeper folders get designs when opened from a watched one")
            return
        self.paths[wd] = path
        self.wds[path] = wd

    def add_tree(self, top):
        for d in walk(top, limit=max(0, self.budget - len(self.wds))):
            self.add(d)

    def drop_tree(self, top):
        pre = top + os.sep
        for p in [p for p in self.wds if p == top or p.startswith(pre)]:
            wd = self.wds.pop(p)
            self.paths.pop(wd, None)
            self.libc.inotify_rm_watch(self.fd, wd)

    def events(self, timeout):
        r, _, _ = select.select([self.fd], [], [], timeout)
        if not r:
            return []
        try:
            buf = os.read(self.fd, 256 * 1024)
        except BlockingIOError:
            return []
        out, i = [], 0
        while i + EVENT.size <= len(buf):
            wd, mask, _cookie, n = EVENT.unpack_from(buf, i)
            name = buf[i + EVENT.size:i + EVENT.size + n].rstrip(b"\0")
            i += EVENT.size + n
            out.append((wd, mask, os.fsdecode(name)))
        return out


class Service:
    def __init__(self):
        self.book = Book()
        self.watch = Watcher()
        self.looked = {}     # folder -> when its subfolders were last looked at
        self.waiting = {}    # new folder -> when to give it a design
        self.stop = False

    def dress_inside(self, folder):
        now = time.monotonic()
        if now - self.looked.get(folder, -AGAIN) < AGAIN:
            return
        self.looked[folder] = now
        if folder != ROOT and not takes_part(folder):
            return
        changed = [k for k in subfolders(folder) if dress(k, self.book)]
        if changed:
            refresh(changed)
            self.book.save()

    def handle(self, wd, mask, name):
        base = self.watch.paths.get(wd)
        if mask & IN_Q_OVERFLOW:
            self.watch.add_tree(ROOT)
            return
        if mask & IN_IGNORED:
            if base:
                self.watch.paths.pop(wd, None)
                self.watch.wds.pop(base, None)
            return
        if base is None:
            return
        target = os.path.join(base, name) if name else base
        if name == ".git" and mask & (IN_CREATE | IN_MOVED_TO):
            # this folder just became a git repository: take our design off, so git doesn't see a new file
            if undress(base):
                refresh([base])
            self.watch.drop_tree(base)
            return
        if not mask & IN_ISDIR and name:
            return
        if mask & IN_OPEN:
            self.dress_inside(target)          # a folder was opened: dress what's in it
        elif mask & IN_MOVED_FROM:
            self.watch.drop_tree(target)
        elif mask & (IN_CREATE | IN_MOVED_TO):
            self.waiting[target] = time.monotonic() + WAIT_NEW

    def due(self):
        now = time.monotonic()
        ready = [p for p, t in self.waiting.items() if t <= now]
        changed = []
        for p in ready:
            del self.waiting[p]
            if takes_part(p):
                if dress(p, self.book):
                    changed.append(p)
                self.watch.add_tree(p)
        if changed:
            refresh(changed)
            self.book.save()

    def run(self):
        if not self.book.designs:
            log("no designs in", DESIGNS)
            return 1
        signal.signal(signal.SIGTERM, lambda *_: setattr(self, "stop", True))
        signal.signal(signal.SIGINT, lambda *_: setattr(self, "stop", True))
        # the places you see first, straight away
        self.dress_inside(ROOT)
        desk = desktop_dir()
        if desk.startswith(ROOT + os.sep) and os.path.isdir(desk):
            self.dress_inside(desk)
        self.watch.add_tree(ROOT)
        log(f"watching {len(self.watch.wds)} folders with {len(self.book.designs)} designs")
        while not self.stop:
            try:
                for wd, mask, name in self.watch.events(1.0):
                    try:
                        self.handle(wd, mask, name)
                    except Exception as e:   # one odd folder must never stop the service
                        log("skipped an event:", e)
                self.due()
            except InterruptedError:
                pass
        self.book.save()
        return 0


def main(argv):
    args = argv[1:]
    designs = None
    if "--designs" in args:
        i = args.index("--designs")
        designs = args[i + 1]
        del args[i:i + 2]
    if "--root" in args:
        i = args.index("--root")
        configure(root=args[i + 1])
        del args[i:i + 2]
    configure(designs=designs)
    cmd = args[0] if args else "run"
    if cmd == "run":
        return Service().run()
    if cmd == "undo":
        print(f"{len(undo_all())} folders back to your theme's icons")
        return 0
    if cmd == "repoint":
        repoint_all()
        return 0
    print(__doc__ or "usage: yrs-folders-kde.py run|undo|repoint", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
PY
chmod 755 "$APP"

# pictures from an earlier version: move every icon onto the new ones first, then remove the old
for old in "$KEEP"/designs "$KEEP"/designs-*; do
  [ -d "$old" ] && [ "$old" != "$DESIGNS" ] || continue
  python3 "$APP" repoint --designs "$DESIGNS" || true
  rm -rf "$old"
done

PY3=$(command -v python3)
cat > "$UNIT" <<EOF
[Unit]
Description=yrs. folders: a different material folder for every folder in Dolphin

[Service]
ExecStart="$PY3" "$APP" run --designs "$DESIGNS"
Restart=on-failure
RestartSec=5
Nice=10
IOSchedulingClass=idle

[Install]
WantedBy=default.target
EOF
systemctl --user daemon-reload
systemctl --user enable --now yrs-folders.service >/dev/null 2>&1
systemctl --user restart yrs-folders.service

folder_previews_off

sleep 2
if systemctl --user is-active --quiet yrs-folders.service; then
  say "Done. Open Dolphin: every folder has its own design, and new folders get one as you make them."
else
  say "Installed, but the service didn't start. See: journalctl --user -u yrs-folders" >&2
fi
say "Your icon size and view stay as they are. Close and reopen Dolphin once so photo folders show their design too."
say "To undo: curl -fsSL https://github.com/jrypzm/yrs/releases/download/cachyos-folders/install-yrs-folders.sh | sh -s -- --undo"
