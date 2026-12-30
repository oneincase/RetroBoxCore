"""Offline unit tests for RetroBoxCore input locks, snapshot retention, and provenance."""
import json
import io
import tarfile
import android_sources
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zipfile

import core_inputs as inputs
import core_provenance as gate
import core_snapshot as snapshot


class CoreInputs(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)

    def test_source_filter_drops_metadata_and_test_keys(self):
        archive = self.root / "source.tgz"
        with tarfile.open(archive, "w:gz") as t:
            for name in ["test/debug.keystore", "test.p12", "._private", "nested/.git/config", "LICENSE"]:
                info = tarfile.TarInfo(name)
                info.size = 3
                t.addfile(info, io.BytesIO(b"abc"))
        android_sources.clean(archive)
        with tarfile.open(archive) as t:
            self.assertEqual(t.getnames(), ["LICENSE"])
            self.assertEqual(t.extractfile("LICENSE").read(), b"abc")

    def test_transfer_is_offline_and_rejects_tampered_archives(self):
        key = "fixture_libretro.so"
        source = self.root / "cache"
        source.mkdir()
        (source / "extra.zip").write_bytes(b"unrelated")
        target = self.root / "export"
        tmp = self.root / "core.zip"
        with zipfile.ZipFile(tmp, "w") as z:
            z.writestr(key, b"core")
        crc, member = inputs.inspect_zip(tmp, key)
        checksum = inputs.sha(tmp)
        path = source / (checksum + ".zip")
        lock = {key: dict(sha256=checksum, crc32=crc, member_sha256=member)}
        with patch.object(inputs, "load_lock", return_value=lock), patch.object(inputs, "download") as fetch:
            with self.assertRaisesRegex(ValueError, "missing locked"):
                inputs.transfer_locked(source, target)
            tmp.rename(path)
            inputs.transfer_locked(source, target)
            self.assertEqual([p.name for p in target.iterdir()], [path.name])
            path.write_bytes(b"bad")
            with self.assertRaisesRegex(ValueError, "SHA-256 mismatch"):
                inputs.transfer_locked(source, target)
            self.assertEqual(inputs.sha(target / path.name), checksum)
            fetch.assert_not_called()

    def test_snapshot_retains_exact_bytes_for_offline_verification(self):
        name = "fixture_libretro.so"
        path = self.root / "sample.zip"
        with zipfile.ZipFile(path, "w") as z:
            z.writestr(name, b"expected")
        crc, _ = inputs.inspect_zip(path, name)

        def download(url, dest):
            if ".index-extended?review=" in url:
                dest.write_text(f"2026-12-27 {crc} {name}.zip")
            else:
                self.assertEqual(url, f"https://fixture/{name}.zip?retrobox=2026-12-27")
                dest.write_bytes(path.read_bytes())

        with patch.object(snapshot, "sources", return_value=[("https://fixture/", [name])]), \
                patch.object(snapshot, "download", download):
            lock = snapshot.snapshot(self.root)
        with patch.object(inputs, "load_lock", return_value=lock), \
                patch.object(inputs, "download", side_effect=AssertionError):
            inputs.install(name, self.root / "out", self.root)
        self.assertEqual((self.root / "out" / name).read_bytes(), b"expected")

    def test_inventory_is_complete(self):
        self.assertEqual(len(inputs.load_lock()), 61)
        for platform in ("macos", "windows", "linux", "android"):
            self.assertEqual(len(gate.expected(platform)), 26)

    def test_cache_tampering_and_wrong_payload_leave_existing_core_untouched(self):
        name = "fixture_libretro.so"
        out = self.root / "out"
        out.mkdir()
        path = self.root / "sample.zip"
        with zipfile.ZipFile(path, "w") as z:
            z.writestr(name, b"expected")
        crc, member = inputs.inspect_zip(path, name)
        rec = dict(sha256=inputs.sha(path), member_sha256=member, crc32=crc)
        cached = path.rename(self.root / (rec["sha256"] + ".zip"))
        with patch.object(inputs, "load_lock", return_value={name: rec}):
            inputs.install(name, out, self.root)
            rec["member_sha256"] = "0" * 64
            with self.assertRaisesRegex(ValueError, "payload mismatch"):
                inputs.install(name, out, self.root)
            cached.write_bytes(b"changed")
            with self.assertRaisesRegex(ValueError, "SHA-256 mismatch"):
                inputs.install(name, out, self.root)
        self.assertEqual((out / name).read_bytes(), b"expected")

    def test_wrong_member_and_extra_file_rejected(self):
        for names in [("../other",), ("core", "other")]:
            path = self.root / "test.zip"
            with zipfile.ZipFile(path, "w") as z:
                for name in names:
                    z.writestr(name, b"sample")
            with self.assertRaises(ValueError):
                inputs.inspect_zip(path, "core")

    def test_bad_tool_cannot_replace_existing_binary(self):
        target = self.root / "tool"
        target.write_bytes(b"previous")
        with patch.object(inputs, "download", side_effect=lambda url, dest: dest.write_bytes(b"bad")):
            with self.assertRaisesRegex(ValueError, "SHA-256 mismatch"):
                inputs.tool("llvm.sh", target)
        self.assertEqual(target.read_bytes(), b"previous")

    def test_provenance_record_detects_tampering(self):
        stage = self.root / "dist/macos"
        lic = stage / "licenses"
        (lic / "fceumm").mkdir(parents=True)
        for name in gate.expected("macos"):
            (stage / name).write_bytes(name.encode())
        fceumm_sh = (gate.SCRIPTS / "build-fceumm.sh").read_text(encoding="utf-8")
        import re
        sha_expected = re.search(r"^sha=(\w+)", fceumm_sh, re.M)[1]
        (lic / "fceumm/source.tgz").write_bytes(b"source")
        (lic / "fceumm/build.txt").write_text("rev\n")
        (lic / "CORES-PROVENANCE.txt").write_text("prov\n")
        with patch.object(gate, "require") as req, \
                patch.dict(os.environ, {"GITHUB_SHA": "a" * 40, "BUILD_CITRA_VULKAN": "1"}):
            gate.check_record("macos", stage, create=True)
            req.assert_called()
            gate.check_record("macos", stage, create=False)
            (stage / "gambatte_libretro.dylib").write_bytes(b"tampered")
            with self.assertRaisesRegex(ValueError, "bundle differs"):
                gate.check_record("macos", stage, create=False)


if __name__ == "__main__":
    unittest.main()
