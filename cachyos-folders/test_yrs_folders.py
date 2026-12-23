"""Tests for yrs-folders-kde.py:  python3 -m unittest -v test_yrs_folders"""
import importlib.util
import os
import shutil
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("yf", HERE / "yrs-folders-kde.py")
yf = importlib.util.module_from_spec(spec)
spec.loader.exec_module(yf)


class Tree(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.home = os.path.join(self.tmp, "home")
        self.keep = os.path.join(self.tmp, "keep", "yrs-folders")
        self.designs = os.path.join(self.keep, "designs")
        os.makedirs(self.designs)
        for i in range(1, 101):
            Path(self.designs, f"{i:03}.png").write_bytes(b"png")
        os.makedirs(self.home)
        yf.configure(root=self.home, keep=self.keep, designs=self.designs)
        yf.refresh = lambda paths: self.refreshed.extend(paths)
        self.refreshed = []

    def tearDown(self):
        shutil.rmtree(self.tmp)

    def mk(self, *names):
        for n in names:
            os.makedirs(os.path.join(self.home, n), exist_ok=True)

    def icon(self, name):
        f = Path(self.home, name, ".directory")
        return yf.read_icon(f.read_text()) if f.exists() else None


class DirectoryFile(unittest.TestCase):
    def test_new_file(self):
        self.assertEqual(yf.set_icon("", "/x/yrs-folders/designs/001.png"), "[Desktop Entry]\nIcon=/x/yrs-folders/designs/001.png\n")

    def test_keeps_other_groups_and_keys(self):
        old = "[Dolphin]\nViewMode=1\n\n[Desktop Entry]\nName=Mine\n"
        new = yf.set_icon(old, "/a/yrs-folders/d/002.png")
        self.assertIn("[Dolphin]\nViewMode=1", new)
        self.assertIn("Name=Mine", new)
        self.assertEqual(yf.read_icon(new), "/a/yrs-folders/d/002.png")

    def test_replaces_icon(self):
        new = yf.set_icon("[Desktop Entry]\nIcon=/a/yrs-folders/d/001.png\n", "/a/yrs-folders/d/007.png")
        self.assertEqual(new.count("Icon="), 1)
        self.assertEqual(yf.read_icon(new), "/a/yrs-folders/d/007.png")

    def test_other_group_icon_is_not_ours(self):
        self.assertIsNone(yf.read_icon("[Other]\nIcon=folder-red\n"))
        self.assertEqual(yf.read_icon("[Desktop Entry]\nIcon[de]=x\nIcon=folder-red\n"), "folder-red")

    def test_remove_leaves_nothing_when_only_ours(self):
        self.assertEqual(yf.remove_icon("[Desktop Entry]\nIcon=/a/yrs-folders/d/001.png\n"), "")

    def test_remove_keeps_the_rest(self):
        out = yf.remove_icon("[Dolphin]\nViewMode=1\n\n[Desktop Entry]\nIcon=/a/yrs-folders/d/001.png\n")
        self.assertEqual(out, "[Dolphin]\nViewMode=1\n")
        out = yf.remove_icon("[Desktop Entry]\nName=x\nIcon=/a/yrs-folders/d/001.png\n")
        self.assertEqual(out, "[Desktop Entry]\nName=x\n")

    def test_remove_never_touches_your_icon(self):
        self.assertEqual(yf.remove_icon("[Desktop Entry]\nIcon=folder-blue\n"), "[Desktop Entry]\nIcon=folder-blue\n")

    def test_escaping_round_trip(self):
        p = " /odd\\path/yrs-folders/001.png"
        self.assertEqual(yf.read_icon(yf.set_icon("", p)), p)

    def test_url(self):
        self.assertEqual(yf.to_url("/home/u/My Folder,1#x"), "file:///home/u/My Folder,1%23x")
        self.assertEqual(yf.to_url("/home/u/café"), "file:///home/u/café")


class Dressing(Tree):
    def test_every_neighbour_differs_and_choice_is_stable(self):
        names = [f"f{i}" for i in range(60)]
        self.mk(*names)
        book = yf.Book()
        for n in names:
            self.assertTrue(yf.dress(os.path.join(self.home, n), book))
        icons = [self.icon(n) for n in names]
        self.assertEqual(len(set(icons)), 60)
        book.save()
        again = yf.Book()
        for n in names:
            self.assertFalse(yf.dress(os.path.join(self.home, n), again))

    def test_same_choice_as_the_mint_plugin(self):
        # the Nemo plugin's order: sha1 of "path\0design", first not taken
        import hashlib
        self.mk("Music")
        p = os.path.join(self.home, "Music")
        designs = sorted(os.listdir(self.designs))
        want = sorted(designs, key=lambda d: hashlib.sha1(f"{p}\0{d}".encode()).digest())[0]
        self.assertEqual(yf.Book().pick(p), want)

    def test_your_own_icon_is_left_alone(self):
        self.mk("Red")
        Path(self.home, "Red", ".directory").write_text("[Desktop Entry]\nIcon=folder-red\n")
        self.assertFalse(yf.dress(os.path.join(self.home, "Red"), yf.Book()))
        self.assertEqual(self.icon("Red"), "folder-red")

    def test_skips_hidden_git_node_modules_and_read_only(self):
        self.mk(".hidden", "repo", "node_modules", "ro")
        os.makedirs(os.path.join(self.home, "repo", ".git"))
        os.chmod(os.path.join(self.home, "ro"), 0o555)
        book = yf.Book()
        names = (".hidden", "repo", "node_modules") + (() if os.geteuid() == 0 else ("ro",))   # root may write anywhere
        for n in names:
            self.assertFalse(yf.dress(os.path.join(self.home, n), book), n)
        os.chmod(os.path.join(self.home, "ro"), 0o755)

    def test_walk_never_enters_repos_or_hidden(self):
        self.mk("a/b", "repo/src", ".cache/x")
        os.makedirs(os.path.join(self.home, "repo", ".git"))
        got = {os.path.relpath(p, self.home) for p in yf.walk(self.home)}
        self.assertEqual(got, {".", "a", "a/b"})

    def test_renamed_folder_keeps_its_design(self):
        self.mk("Old")
        book = yf.Book()
        yf.dress(os.path.join(self.home, "Old"), book)
        before = self.icon("Old")
        os.rename(os.path.join(self.home, "Old"), os.path.join(self.home, "New"))
        book._alive.clear()
        yf.dress(os.path.join(self.home, "New"), book)
        self.assertEqual(self.icon("New"), before)

    def test_undo_restores_exactly(self):
        self.mk("A", "B", "C")
        Path(self.home, "B", ".directory").write_text("[Dolphin]\nViewMode=1\n")
        Path(self.home, "C", ".directory").write_text("[Desktop Entry]\nIcon=folder-green\n")
        book = yf.Book()
        for n in "ABC":
            yf.dress(os.path.join(self.home, n), book)
        changed = yf.undo_all()
        self.assertEqual(sorted(os.path.basename(p) for p in changed), ["A", "B"])
        self.assertFalse(Path(self.home, "A", ".directory").exists())
        self.assertEqual(Path(self.home, "B", ".directory").read_text(), "[Dolphin]\nViewMode=1\n")
        self.assertEqual(Path(self.home, "C", ".directory").read_text(), "[Desktop Entry]\nIcon=folder-green\n")

    def test_repoint_moves_to_new_pictures_folder(self):
        self.mk("A")
        yf.dress(os.path.join(self.home, "A"), yf.Book())
        old = self.icon("A")
        new = self.designs + "-2"
        shutil.copytree(self.designs, new)
        yf.configure(designs=new)
        yf.repoint_all()
        self.assertEqual(self.icon("A"), os.path.join(new, os.path.basename(old)))


class Service(Tree):
    def test_opened_folder_dresses_its_children_and_new_folders_follow(self):
        self.mk("Docs/one", "Docs/two")
        svc = yf.Service()
        svc.dress_inside(self.home)
        self.assertIsNotNone(self.icon("Docs"))
        svc.watch.add_tree(self.home)
        os.listdir(os.path.join(self.home, "Docs"))          # like Dolphin opening it
        self.pump(svc)
        self.assertIsNotNone(self.icon("Docs/one"))
        self.assertNotEqual(self.icon("Docs/one"), self.icon("Docs/two"))
        os.mkdir(os.path.join(self.home, "Docs", "three"))
        yf.WAIT_NEW = 0.1
        self.pump(svc, 0.5)
        self.assertIsNotNone(self.icon("Docs/three"))
        # git init: the design comes off
        os.mkdir(os.path.join(self.home, "Docs", "three", ".git"))
        self.pump(svc)
        self.assertIsNone(self.icon("Docs/three"))

    def pump(self, svc, secs=0.3):
        end = time.monotonic() + secs
        while time.monotonic() < end:
            for ev in svc.watch.events(0.05):
                svc.handle(*ev)
            svc.due()


class Installer(unittest.TestCase):
    def test_shell_syntax(self):
        subprocess.run(["sh", "-n", str(HERE / "install-yrs-folders.sh")], check=True)


if __name__ == "__main__":
    unittest.main()
