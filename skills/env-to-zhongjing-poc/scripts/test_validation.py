#!/usr/bin/env python3
"""Self-tests for validate_deliverables.py and validate_slots.py."""

from __future__ import annotations

import json
import os
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPTS_DIR = Path(__file__).resolve().parent
VALIDATOR = SCRIPTS_DIR / "validate_deliverables.py"
SLOTS_VALIDATOR = SCRIPTS_DIR / "validate_slots.py"


def _make_valid_bundle(root: Path, *, include_handbook: bool = True) -> None:
    (root / "docs").mkdir(parents=True, exist_ok=True)
    (root / "scripts").mkdir(parents=True, exist_ok=True)
    (root / "ssh").mkdir(parents=True, exist_ok=True)
    (root / "ssh" / "id_ed25519").write_text("dummy-key\n", encoding="utf-8")
    (root / "ssh" / "known_hosts").write_text("127.0.0.1 ssh-ed25519 AAA\n", encoding="utf-8")

    guide_extra = "\n- `handbooks/compile-poc/SKILL.md`\n" if include_handbook else ""
    (root / "docs" / "ENVIRONMENT_GUIDE.md").write_text(
        f"# Test Guide\n{guide_extra}",
        encoding="utf-8",
    )

    hc = root / "scripts" / "healthcheck-on-lease.sh"
    hc.write_text(
        "#!/usr/bin/env bash\n"
        "set -euo pipefail\n"
        "test -f \"$BRAINAFK_ENV_SLOT_JSON\"\n"
        "test -d \"$BRAINAFK_ENV_BUNDLE_ROOT\"\n"
        "test -f \"$BRAINAFK_ENV_GUIDE\"\n"
        "test -d \"$BRAINAFK_ARTIFACT_ROOT\"\n"
        "echo \"ok\"\n",
        encoding="utf-8",
    )
    hc.chmod(0o755)

    (root / "bundle.yaml").write_text(
        "schema_version: brainafk.external_environment_bundle.v2\n"
        "name: test-env\n"
        "display_name: Test Env\n"
        "documents:\n"
        "  guide:\n"
        "    - docs/ENVIRONMENT_GUIDE.md\n"
        "framework:\n"
        "  hooks:\n"
        "    healthcheck_on_lease: scripts/healthcheck-on-lease.sh\n",
        encoding="utf-8",
    )

    if include_handbook:
        hb = root / "handbooks" / "compile-poc"
        hb.mkdir(parents=True, exist_ok=True)
        (hb / "SKILL.md").write_text(
            "---\n"
            "name: compile-poc\n"
            "description: Compile a C PoC for the leased slot.\n"
            "---\n\n"
            "# Compile PoC\n",
            encoding="utf-8",
        )


def _write_slots(path: Path, rows: list[dict[str, object]]) -> None:
    path.write_text(
        "\n".join(json.dumps(r) for r in rows) + "\n",
        encoding="utf-8",
    )


class DeliverableValidationTests(unittest.TestCase):
    def test_valid_bundle_healthcheck_and_export_zip(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            bundle = tmp_path / "bundle"
            _make_valid_bundle(bundle)
            slots = tmp_path / "slots.jsonl"
            _write_slots(
                slots,
                [
                    {
                        "slot_id": "slot-1",
                        "ssh": {
                            "host": "127.0.0.1",
                            "identity_file": "ssh/id_ed25519",
                            "known_hosts_file": "ssh/known_hosts",
                        },
                    }
                ],
            )
            out_zip = tmp_path / "out" / "environment_bundle.zip"
            proc = subprocess.run(
                [
                    sys.executable,
                    str(VALIDATOR),
                    "--bundle-root",
                    str(bundle),
                    "--slots",
                    str(slots),
                    "--run-healthcheck",
                    "--export-zip",
                    str(out_zip),
                ],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(proc.returncode, 0, msg=proc.stdout + proc.stderr)
            self.assertTrue(out_zip.is_file())

            # Also verify validate_slots.py succeeds without fake command warnings
            proc2 = subprocess.run(
                [sys.executable, str(SLOTS_VALIDATOR), str(slots), "--bundle-root", str(bundle)],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(proc2.returncode, 0, msg=proc2.stdout + proc2.stderr)
            self.assertIn("0 warning(s)", proc2.stdout)

            # If brainafk-next exists on this machine, verify real ExternalEnvironmentUploadStore accepts it
            brainafk_src = Path.home() / "aiaiai" / "brainafk-next" / "src"
            if brainafk_src.is_dir():
                sys.path.insert(0, str(brainafk_src))
                try:
                    from brainafk.environments.environment_uploads import (
                        ExternalEnvironmentUploadStore,
                    )
                    from brainafk.environments.external_contract import (
                        load_external_contract,
                    )

                    loaded = load_external_contract(
                        bundle_path=bundle,
                        slots_jsonl_path=slots,
                    )
                    self.assertEqual(len(loaded.slots), 1)
                    self.assertIn("healthcheck_on_lease", loaded.framework_hooks)

                    ws = tmp_path / "workspaces"
                    store = ExternalEnvironmentUploadStore(ws)
                    record = store.create(
                        project_id="proj-test",
                        bundle_filename="environment_bundle.zip",
                        bundle_payload=out_zip.read_bytes(),
                        slots_filename="slots.jsonl",
                        slots_payload=slots.read_bytes(),
                    )
                    self.assertTrue(record.healthcheck_hook_present)
                finally:
                    sys.path.pop(0)

    def test_rejects_deprecated_placeholder(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            bundle = tmp_path / "bundle"
            _make_valid_bundle(bundle)
            slots = tmp_path / "slots.jsonl"
            _write_slots(
                slots,
                [
                    {
                        "slot_id": "slot-1",
                        "ssh": {"identity_file": "${POCENV_ENV_BUNDLE_ROOT}/ssh/id_ed25519"},
                    }
                ],
            )
            proc = subprocess.run(
                [sys.executable, str(VALIDATOR), "--bundle-root", str(bundle), "--slots", str(slots)],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertNotEqual(proc.returncode, 0)
            self.assertIn("POCENV_ENV_BUNDLE_ROOT", proc.stderr)

    def test_rejects_missing_healthcheck_hook(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            bundle = tmp_path / "bundle"
            _make_valid_bundle(bundle)
            (bundle / "bundle.yaml").write_text(
                "name: test-env\ndocuments:\n  guide:\n    - docs/ENVIRONMENT_GUIDE.md\n",
                encoding="utf-8",
            )
            slots = tmp_path / "slots.jsonl"
            _write_slots(slots, [{"slot_id": "slot-1"}])
            proc = subprocess.run(
                [sys.executable, str(VALIDATOR), "--bundle-root", str(bundle), "--slots", str(slots)],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertNotEqual(proc.returncode, 0)
            self.assertIn("healthcheck_on_lease", proc.stderr)

    def test_rejects_non_executable_hook(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            bundle = tmp_path / "bundle"
            _make_valid_bundle(bundle)
            os.chmod(bundle / "scripts" / "healthcheck-on-lease.sh", stat.S_IRUSR | stat.S_IWUSR)
            slots = tmp_path / "slots.jsonl"
            _write_slots(slots, [{"slot_id": "slot-1"}])
            proc = subprocess.run(
                [sys.executable, str(VALIDATOR), "--bundle-root", str(bundle), "--slots", str(slots)],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertNotEqual(proc.returncode, 0)
            self.assertIn("not executable", proc.stderr)

    def test_rejects_invalid_handbook_frontmatter(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            bundle = tmp_path / "bundle"
            _make_valid_bundle(bundle)
            (bundle / "handbooks" / "compile-poc" / "SKILL.md").write_text(
                "---\nname: compile-poc\ndescription: Bad <angle> bracket\nextra_key: 1\n---\n",
                encoding="utf-8",
            )
            slots = tmp_path / "slots.jsonl"
            _write_slots(slots, [{"slot_id": "slot-1"}])
            proc = subprocess.run(
                [sys.executable, str(VALIDATOR), "--bundle-root", str(bundle), "--slots", str(slots)],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertNotEqual(proc.returncode, 0)
            self.assertIn("unsupported frontmatter keys", proc.stderr)

    def test_rejects_symlink_in_bundle(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            bundle = tmp_path / "bundle"
            _make_valid_bundle(bundle)
            (bundle / "bad-link").symlink_to(bundle / "bundle.yaml")
            slots = tmp_path / "slots.jsonl"
            _write_slots(slots, [{"slot_id": "slot-1"}])
            proc = subprocess.run(
                [sys.executable, str(VALIDATOR), "--bundle-root", str(bundle), "--slots", str(slots)],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertNotEqual(proc.returncode, 0)
            self.assertIn("symlink", proc.stderr)


    def test_shipped_minimal_example_passes(self) -> None:
        minimal = SCRIPTS_DIR.parent / "assets" / "minimal-example"
        bundle = minimal / "bundle"
        slots = minimal / "slots.jsonl"
        with tempfile.TemporaryDirectory() as tmp:
            out_zip = Path(tmp) / "minimal-bundle.zip"
            proc = subprocess.run(
                [
                    sys.executable,
                    str(VALIDATOR),
                    "--bundle-root",
                    str(bundle),
                    "--slots",
                    str(slots),
                    "--run-healthcheck",
                    "--export-zip",
                    str(out_zip),
                ],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(proc.returncode, 0, msg=proc.stdout + proc.stderr)
            self.assertIn("healthcheck[local-slot-1]: PASSED", proc.stdout)
            self.assertTrue(out_zip.is_file())


if __name__ == "__main__":
    unittest.main()
