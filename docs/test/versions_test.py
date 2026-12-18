"""Exercise the Pages layout without publishing a tag or running Julia."""

import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from versions import assemble


class VersionsTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.build = Path(tmp.name) / "build"
        self.site = Path(tmp.name) / "site"
        (self.build / "organ-library").mkdir(parents=True)
        (self.build / "organ-library/index.html").write_text("library")

    def publish(self, version):
        for page in ("index.html", "gallery.html"):
            (self.build / page).write_text(
                f'<div class="VPVersion"><script src="../versions.js"></script>{version}</div>'
            )
        assemble(self.build, self.site, version)

    def test_release_history(self):
        self.publish("dev")
        self.assertIn('["dev"]', (self.site / "versions.js").read_text())
        self.assertIn('"dev/gallery.html" + location.search + location.hash',
                      (self.site / "gallery.html").read_text())
        self.publish("v0.1.0")
        self.assertIn('["stable", "v0.1.0", "dev"]', (self.site / "versions.js").read_text())
        self.assertIn('v0.1.0/gallery.html', (self.site / "gallery.html").read_text())
        self.assertIn('../../v0.1.0/organ-library/index.html',
                      (self.site / "stable/organ-library/index.html").read_text())
        self.publish("v0.10.0")
        self.publish("v0.2.0")
        (self.build / "new.html").write_text("dev only")
        self.publish("dev")
        self.assertIn('["stable", "v0.10.0", "v0.2.0", "v0.1.0", "dev"]',
                      (self.site / "versions.js").read_text())
        self.assertIn('v0.10.0/index.html', (self.site / "stable/index.html").read_text())
        self.assertIn('dev/new.html', (self.site / "new.html").read_text())
        self.assertIn('v0.1.0', (self.site / "v0.1.0/index.html").read_text())
        self.assertFalse((self.site / "v0.1.0/new.html").exists())

    def test_invalid_inputs(self):
        for version in ("v1.0.0-rc1", "v1.0", "preview", "../v1.0.0", "v01.0.0"):
            with self.assertRaises(ValueError):
                self.publish(version)
        (self.build / "index.html").write_text("no selector")
        with self.assertRaises(ValueError):
            assemble(self.build, self.site, "dev")


if __name__ == "__main__":
    unittest.main()
