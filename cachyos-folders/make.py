"""Builds yrs. folders for CachyOS (KDE Plasma).

  python3 make.py   writes install-yrs-folders.sh: the service inside it, and the checksum of the
                    picture pack, which is the very same pack as the Linux Mint version
                    (../mint-folders/yrs-folders-designs.tar.gz, drawn by ../mint-folders/make.py).
"""
import hashlib
import tarfile
from pathlib import Path

here = Path(__file__).resolve().parent
pack = here.parent / "mint-folders" / "yrs-folders-designs.tar.gz"
with tarfile.open(pack) as t:
    names = t.getnames()
assert len(names) == 100 and all(n.endswith(".png") for n in names), len(names)
sha = hashlib.sha256(pack.read_bytes()).hexdigest()

service = (here / "yrs-folders-kde.py").read_text(encoding="utf-8").rstrip("\n")
assert "\nPY\n" not in "\n" + service + "\n"
out = (here / "install.sh.in").read_text(encoding="utf-8").replace("@PLUGIN@", service).replace("@SHA256@", sha)
target = here / "install-yrs-folders.sh"
target.write_text(out, encoding="utf-8")
target.chmod(0o755)
print(f"{len(names)} designs, pack {pack.stat().st_size // 1024} KB, sha256 {sha[:12]}")
