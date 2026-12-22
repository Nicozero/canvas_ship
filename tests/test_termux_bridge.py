"""Unit tests for the GitHub task payload allowlist."""
import importlib.util
import unittest
from pathlib import Path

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


if __name__ == "__main__":
    unittest.main()
