import importlib.util
import sys
import unittest
from pathlib import Path, PurePosixPath, PureWindowsPath

HOST = Path(__file__).resolve().parents[2] / "packages/TelegramHost"
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("telegram_host_build", HOST / "build.py")
build = importlib.util.module_from_spec(spec)
spec.loader.exec_module(build)

WINDOWS_COMMAND = 32767
TARGETS = 300


class ScratchPathTests(unittest.TestCase):
    def folder(self, root):
        return build.scratch_path("Windows", PureWindowsPath(root), PureWindowsPath("C:/Users/Administrator"))

    def test_the_link_command_fits_from_any_checkout(self):
        for root in ("C:/tg", "C:/Users/Administrator/Documents/GitHub/telegram-macos", "D:/" + "long folder/" * 15 + "telegram-macos"):
            response = self.folder(root) / "out/Products/Release-windows-x86_64/FourteenLetter.objlib/args.resp"
            self.assertLess(TARGETS * len(f"@{response} "), WINDOWS_COMMAND, root)

    def test_every_checkout_has_its_own_folder(self):
        self.assertEqual(len({self.folder(root) for root in ("C:/tg", "C:/tg2", "D:/tg")}), 3)
        self.assertEqual(self.folder("C:/TG"), self.folder("c:/tg"))

    def test_linux_builds_in_the_package(self):
        self.assertEqual(build.scratch_path("Linux", PurePosixPath("/work/telegram")), PurePosixPath("/work/telegram/packages/TelegramHost/.build"))


if __name__ == "__main__":
    unittest.main()
