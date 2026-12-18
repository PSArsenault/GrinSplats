"""Offline release checks. Only mutate disposable copies of the public addon."""
from pathlib import Path
import shutil
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch
from zipfile import ZipFile

import release


class ReleaseIsolation(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        root = Path(temp.name)
        self.addon = root / "GrinHits"
        self.dist = root / "dist"
        shutil.copytree(release.ADDON, self.addon, copy_function=shutil.copyfile)
        (root / "beta").mkdir()
        shutil.copyfile(release.ROOT / "beta" / "Support.lua", root / "beta" / "Support.lua")
        for name in ("CHANGELOG.md", "LICENSE.txt"):
            shutil.copyfile(release.ROOT / name, root / name)
        self.toc = self.addon / "GrinHits.toc"
        self.manifest = self.toc.read_text(encoding="utf-8")
        self.base = self.manifest.split("## Version: ", 1)[1].splitlines()[0]
        paths = patch.multiple(release, ROOT=root, ADDON=self.addon)
        paths.start()
        self.addCleanup(paths.stop)
        # The temporary copy has no Git repository. Supply a fixed runtime count.
        git = patch.object(release.subprocess, "check_output", return_value="17\n")
        git.start()
        self.addCleanup(git.stop)

    def assert_rejected(self, message):
        with patch.object(release, "ZipFile") as writer:
            with self.assertRaisesRegex(ValueError, message):
                release.build("beta")
            writer.assert_not_called()
        self.assertFalse(self.dist.exists())

    def test_public_package(self):
        for ref in ("beta", "alpha", "main", "v" + self.base):
            with self.subTest(ref=ref):
                path, version, channel = release.build(ref)
                suffix = "-" + ref + ".17" if ref in ("beta", "alpha") else ""
                self.assertEqual(version, self.base + suffix)
                self.assertEqual(channel, ref if suffix else "release")
                with ZipFile(path) as archive:
                    self.assertIsNone(archive.testzip())
                    expected = ["GrinHits/" + p.name for p in self.addon.iterdir()]
                    if ref == "beta":
                        expected.append("GrinHits/Support.lua")
                    self.assertCountEqual(archive.namelist(), expected + ["GrinHits/LICENSE.txt"])
                    expected_toc = self.manifest.replace("## Version: " + self.base, "## Version: " + version)
                    if ref == "beta":
                        expected_toc = expected_toc.replace("\nGrinHits.lua", "\nSupport.lua\nGrinHits.lua")
                    for filename in archive.namelist():
                        contents = archive.read(filename)
                        self.assertNotRegex(contents, release.LOCAL_ONLY)
                        if ref != "beta":
                            self.assertNotRegex(contents, release.BETA_ONLY)
                    self.assertEqual(archive.read("GrinHits/GrinHits.toc"), expected_toc.encode())

    def test_beta_cannot_auto_log(self):
        support = release.ROOT / "beta" / "Support.lua"
        original = support.read_bytes()
        for marker in (b"LoggingCombat(true)", b"C_ChatInfo.IsLoggingCombat()", b"advancedCombatLogging",
                       b"H.InitMonitor()", b"frame:RegisterEvent('PLAYER_ENTERING_WORLD')", b"GrinHitsTraceDB={}"):
            with self.subTest(marker=marker):
                support.write_bytes(original + b"\n" + marker)
                self.assert_rejected("Support.lua")

    def test_beta_only_release_notes(self):
        notes = release.ROOT / "CHANGELOG.md"
        notes.write_text("# News\n## Beta\n/grinsplats debug on\n## Public\nFonts\n", encoding="utf-8")
        self.assertIn("/grinsplats debug", release.release_notes("beta"))
        for channel in ("main", "alpha", "release"):
            self.assertEqual(release.release_notes(channel), "Fonts")

    def test_unapproved_scripts_even_if_present_and_listed(self):
        for name in ("Diagnostics.lua", "Extra.lua", "Extra.xml"):
            with self.subTest(name=name):
                extra = self.addon / name
                extra.touch(exist_ok=False)
                self.toc.write_text(self.manifest + "\n" + name + "\n", encoding="utf-8")
                self.assert_rejected("script list")
                extra.unlink()

    def test_duplicate_or_reordered_scripts(self):
        for scripts in ("Logic.lua\nPain.lua\nPain.lua", "Pain.lua\nLogic.lua"):
            with self.subTest(scripts=scripts):
                self.toc.write_text(self.manifest.replace("Logic.lua\nPain.lua", scripts), encoding="utf-8")
                self.assert_rejected("script list")

    def test_unlisted_file(self):
        (self.addon / "WoWCombatLog.txt").touch()
        self.assert_rejected("Unexpected or missing")

    def test_strict_declarations(self):
        for original, replacement in (
            ("GrinHitsDB", "GrinHitsDB, ExtraDB"),
            ("GrinHitsCharDB", "OtherCharDB"),
            ("## SavedVariables: GrinHitsDB", ""),
            ("GrinHitsDB", "GrinHitsDB\n## SavedVariables: GrinHitsDB"),
            ("GrinHitsCharDB", "GrinHitsCharDB\n##savedvariablespercharacter: OtherDB"),
        ):
            with self.subTest(replacement=replacement):
                self.toc.write_text(self.manifest.replace(original, replacement), encoding="utf-8")
                self.assert_rejected("SavedVariables")

    def test_private_or_duplicate_version(self):
        for suffix in ("-dev.27", "\n## Version: 1.2.3"):
            with self.subTest(suffix=suffix):
                self.toc.write_text(self.manifest.replace(self.base, self.base + suffix), encoding="utf-8")
                self.assert_rejected("version")

    def test_local_markers_in_public_files(self):
        script = self.addon / "Settings.lua"
        original = script.read_bytes()
        for marker in (
            "H.MonitorContext()", "H.InitMonitor()", "H.MonitorLogging()", "H.Trace()",
            "H.StopTrace()", "H.ArmDungeonTrace()", "H.ArmTraceOnCombat()", "trace(event)",
            "GrinHitsTraceDB={}", "GrinHitsMonitorDB={}", "pcall(LoggingCombat,true)",
            "C_ChatInfo.IsLoggingCombat()", "C_CVar.SetCVar('advancedCombatLogging','1')",
            "C_Log.LogMessage(text)", "C_Log['LogMessage']", "GRINSPLATS_MON_READY1",
            "GRINSPLATS_MON1", "cmd=='debug'", 'cmd=="monitor"', "/grinsplats debug on",
            "/combatlog", "ensureLogging(entry)", "logMarker(record.marker)",
        ):
            with self.subTest(marker=marker):
                script.write_bytes(original + b"\n" + marker.encode())
                self.assert_rejected("Settings.lua")
        script.write_bytes(original)
        self.toc.write_text(self.manifest + "\n# diagnostics.lua\n", encoding="utf-8")
        self.assert_rejected("GrinHits.toc")

    def test_failed_rebuild_preserves_previous_zip(self):
        path, _, _ = release.build("beta")
        before = path.read_bytes()
        (self.addon / "Periodic.lua").write_bytes(b"H.MonitorTick(dot)")
        with self.assertRaisesRegex(ValueError, "Periodic.lua"):
            release.build("beta")
        self.assertEqual(path.read_bytes(), before)
        self.assertEqual(list(self.dist.iterdir()), [path])


if __name__ == "__main__":
    unittest.main()
