import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
PAGE = ROOT / "packages/ChatUI/Sources/ChatUI/Loom/chat.activity.black-hole.loom"
PRELUDE = ROOT / "packages/LoomTelegram/Sources/LoomTelegram/Resources/prelude.loom"
BUILDS = ROOT / "packages/Loom/Devkit/desktop/.build"
CONFIGURED = os.environ.get("LOOM_DESKTOP_BIN")
PLACES = [CONFIGURED] if CONFIGURED else [BUILDS / "release/LoomDesktop", BUILDS / "debug/LoomDesktop", "LoomDesktop"]
RUNNER = next((found for place in PLACES if (found := shutil.which(str(place)))), None)
SHADER = re.compile(r'^shader blackHoleDust """\n.*?^"""\n', re.M | re.S)


@unittest.skipUnless(RUNNER, "set LOOM_DESKTOP_BIN or build LoomDesktop")
class BlackHoleBurstTests(unittest.TestCase):
    def picture(self, source, milliseconds):
        with tempfile.TemporaryDirectory() as folder:
            page, mock, shot = (Path(folder) / name for name in ("page.loom", "page.mock.json", "page.png"))
            case = json.loads(PAGE.with_suffix(".mock.json").read_text(encoding="utf-8"))
            running, _, done, _ = case["scenarios"]["bang"]["actions"]
            case["scenarios"] = {"burst": {"actions": [running, {"advance": 1000}, done, {"advance": milliseconds}]}}
            page.write_text(source, encoding="utf-8")
            mock.write_text(json.dumps(case), encoding="utf-8")
            result = subprocess.run([RUNNER, page, "--mock", mock, "--scenario", "burst", "--prelude", PRELUDE, "--fixture", "--scale", "1", "--shot", shot],
                                    stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace", timeout=300)
            self.assertEqual(result.returncode, 0, result.stdout[-800:])
            return shot.read_bytes()

    def test_the_shader_of_the_page_draws_sparks_debris_and_text(self):
        source = PAGE.read_text(encoding="utf-8")
        for part, milliseconds in (("sparks", 1700), ("debris", 2250), ("text", 2650)):
            with self.subTest(part):
                self.assertTrue(self.picture(source, milliseconds) != self.picture(SHADER.sub("", source), milliseconds), "the page looks the same without its shader")


if __name__ == "__main__":
    unittest.main()
