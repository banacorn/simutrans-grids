"""Tests for the pakset downloads of the Makefile, run on small fake paksets in a temporary folder."""

import hashlib
import shutil
import subprocess
import tempfile
import unittest
import zipfile
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent


class DownloadsTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name).resolve()
        shutil.copy(REPO / "Makefile", self.folder)
        # with the source there, make does not clone it
        (self.folder / "build/simutrans-src/simutrans").mkdir(parents=True)

    def make(self, target, *variables):
        return subprocess.run(["make", target, *variables], cwd=self.folder, capture_output=True).returncode

    def test_checksums(self):
        for target, name, file, unpacked in (
            ("build/game", "PAKSET", "pak192.comic/ground.Outside.pak", "pak192.comic/ground.Outside.pak"),
            ("build/serverset", "SERVERSET", "pak192.comic-serverset/ground.Outside.pak", "ground.Outside.pak"),
        ):
            with self.subTest(target):
                pakset = self.folder / f"{name}.zip"
                with zipfile.ZipFile(pakset, "w") as archive:
                    archive.writestr(file, "ground")
                url = f"{name}_URL={pakset.as_uri()}"
                out = self.folder / target

                # not the pakset that the Makefile has the checksum of
                self.assertEqual((self.make(target, url), out.exists()), (2, False))

                checksum = hashlib.sha256(pakset.read_bytes()).hexdigest()
                self.assertEqual(self.make(target, url, f"{name}_SHA256={checksum}"), 0)
                files = {str(path.relative_to(out)): path.read_text() for path in out.rglob("*") if path.is_file()}
                self.assertEqual(files, {unpacked: "ground"})


if __name__ == "__main__":
    unittest.main()
