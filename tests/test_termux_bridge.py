"""Unit tests for the GitHub task payload allowlist and safe Git operations."""
import importlib.util
import unittest
import tempfile
from pathlib import Path
from unittest.mock import patch

SCRIPT = Path(__file__).parents[1] / "tools" / "termux_bridge.py"
SPEC = importlib.util.spec_from_file_location("termux_bridge", SCRIPT)
bridge = importlib.util.module_from_spec(SPEC)
assert SPEC.loader is not None
SPEC.loader.exec_module(bridge)


class ParseCommandTests(unittest.TestCase):
    def issue(self, body: str) -> dict[str, str]:
        return {"body": body}

    def test_accepts_allowlisted_command(self) -> None:
        self.assertEqual(bridge.parse_command(self.issue('{"bridge_command":"device_info"}')), "device_info")

    def test_accepts_git_commands(self) -> None:
        for command in ("repo_status", "git_log", "git_diff", "git_fetch", "git_pull"):
            with self.subTest(command=command):
                self.assertEqual(bridge.parse_command(self.issue(f'{{"bridge_command":"{command}"}}')), command)

    def test_accepts_optional_request_id(self) -> None:
        self.assertEqual(bridge.parse_command(self.issue('{"bridge_command":"device_info","request_id":"test-1"}')), "device_info")

    def test_rejects_removed_battery_command(self) -> None:
        self.assertIsNone(bridge.parse_command(self.issue('{"bridge_command":"battery"}')))

    def test_rejects_unknown_command(self) -> None:
        self.assertIsNone(bridge.parse_command(self.issue('{"bridge_command":"arbitrary_shell"}')))

    def test_rejects_shell_arguments(self) -> None:
        self.assertIsNone(bridge.parse_command(self.issue('{"bridge_command":"repo_status","args":"; rm -rf /"}')))

    def test_rejects_non_json_body(self) -> None:
        self.assertIsNone(bridge.parse_command(self.issue("run: rm -rf /")))

    def test_rejects_non_object_payload(self) -> None:
        self.assertIsNone(bridge.parse_command(self.issue('["device_info"]')))


class GitCommandTests(unittest.TestCase):
    def setUp(self) -> None:
        self._project_dir = tempfile.TemporaryDirectory()
        self.project = Path(self._project_dir.name)
        (self.project / ".git").mkdir()
        (self.project / "project.godot").write_text("", encoding="utf-8")
        self.config = {"project_path": str(self.project)}

    def tearDown(self) -> None:
        self._project_dir.cleanup()

    @patch.object(bridge, "run_process")
    def test_git_log_uses_fixed_arguments(self, run_process: unittest.mock.Mock) -> None:
        run_process.return_value = (0, "recent commits")
        self.assertEqual(bridge.command_git_log(self.config), (0, "recent commits"))
        self.assertEqual(run_process.call_args.args[0], ["git", "log", "-8", "--oneline", "--decorate"])

    @patch.object(bridge, "run_process")
    def test_git_pull_refuses_dirty_worktree(self, run_process: unittest.mock.Mock) -> None:
        run_process.return_value = (0, " M scripts/main.gd")
        code, output = bridge.command_git_pull(self.config)
        self.assertEqual(code, 2)
        self.assertIn("Refusing to pull", output)
        self.assertEqual(run_process.call_count, 1)

    @patch.object(bridge, "run_process")
    def test_git_pull_requires_upstream(self, run_process: unittest.mock.Mock) -> None:
        run_process.side_effect = [(0, ""), (128, "no upstream")]
        code, output = bridge.command_git_pull(self.config)
        self.assertEqual(code, 128)
        self.assertIn("no configured upstream", output)
        self.assertEqual(run_process.call_count, 2)

    @patch.object(bridge, "run_process")
    def test_git_pull_is_fast_forward_only(self, run_process: unittest.mock.Mock) -> None:
        run_process.side_effect = [(0, ""), (0, "origin/main"), (0, "Already up to date.")]
        code, output = bridge.command_git_pull(self.config)
        self.assertEqual((code, output), (0, "Already up to date."))
        self.assertEqual(run_process.call_args.args[0], ["git", "pull", "--ff-only"])


if __name__ == "__main__":
    unittest.main()
