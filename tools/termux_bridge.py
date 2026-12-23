#!/usr/bin/env python3
"""Safe, GitHub-issue-backed command bridge for the DANKYANZ Termux device."""
from __future__ import annotations

import argparse
import getpass
import json
import os
import platform
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any

APP_DIR = Path.home() / ".config" / "dankyanz-bridge"
CONFIG_PATH = APP_DIR / "config.json"
API_ROOT = "https://api.github.com"
MARKER_STARTED = "<!-- dankyanz-termux-bridge:started -->"
MARKER_DONE = "<!-- dankyanz-termux-bridge:done -->"
MAX_OUTPUT = 8000
MAX_COMMENT_OUTPUT = 50000


def load_config() -> dict[str, Any]:
    if not CONFIG_PATH.is_file():
        raise RuntimeError(f"Config missing. Run: python {Path(__file__).name} --setup")
    config = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
    required = ("token", "repo", "allowed_user", "project_path")
    missing = [key for key in required if not config.get(key)]
    if missing:
        raise RuntimeError("Missing config values: " + ", ".join(missing))
    return config


def setup() -> None:
    print("DANKYANZ Termux bridge setup (token is stored locally, never in the repo).")
    repo = input("GitHub repository [Nicozero/canvas_ship]: ").strip() or "Nicozero/canvas_ship"
    allowed_user = input("GitHub username allowed to issue commands: ").strip()
    project_path = input("Local canvas_ship checkout path: ").strip()
    token = getpass.getpass("Fine-grained GitHub token (hidden): ").strip()
    if "/" not in repo or not allowed_user or not token:
        raise SystemExit("Repository, username, and token are required.")
    project = Path(project_path).expanduser().resolve()
    if not (project / ".git").exists() or not (project / "project.godot").is_file():
        raise SystemExit("Project path must be the canvas_ship Git checkout (contains .git and project.godot).")
    APP_DIR.mkdir(parents=True, exist_ok=True)
    fd = os.open(CONFIG_PATH, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as config_file:
        config_file.write(json.dumps({
            "token": token,
            "repo": repo,
            "allowed_user": allowed_user,
            "project_path": str(project),
            "poll_seconds": 30,
        }, indent=2) + "\n")
    CONFIG_PATH.chmod(0o600)
    print(f"Saved private configuration to {CONFIG_PATH}")
    print("Start with: python termux_bridge.py --once")


class GitHub:
    def __init__(self, token: str, repo: str) -> None:
        self.token = token
        self.repo = repo

    def request(self, method: str, path: str, payload: dict[str, Any] | None = None) -> Any:
        url = API_ROOT + path
        data = json.dumps(payload).encode() if payload is not None else None
        req = urllib.request.Request(url, data=data, method=method, headers={
            "Accept": "application/vnd.github+json",
            "Authorization": f"Bearer {self.token}",
            "X-GitHub-Api-Version": "2022-11-28",
            "User-Agent": "dankyanz-termux-bridge/1.0",
            "Content-Type": "application/json",
        })
        try:
            with urllib.request.urlopen(req, timeout=25) as response:
                raw = response.read()
                return json.loads(raw.decode()) if raw else None
        except urllib.error.HTTPError as exc:
            detail = exc.read().decode("utf-8", "replace")[:1000]
            raise RuntimeError(f"GitHub API HTTP {exc.code}: {detail}") from exc

    def open_issues(self) -> list[dict[str, Any]]:
        return self.request("GET", f"/repos/{self.repo}/issues?state=open&per_page=100") or []

    def comments(self, number: int) -> list[dict[str, Any]]:
        return self.request("GET", f"/repos/{self.repo}/issues/{number}/comments?per_page=100") or []

    def comment(self, number: int, body: str) -> None:
        self.request("POST", f"/repos/{self.repo}/issues/{number}/comments", {"body": body})

    def close(self, number: int) -> None:
        self.request("PATCH", f"/repos/{self.repo}/issues/{number}", {"state": "closed"})


def run_process(args: list[str], cwd: Path | None = None, timeout: int = 180) -> tuple[int, str]:
    try:
        result = subprocess.run(args, cwd=str(cwd) if cwd else None, text=True,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                timeout=timeout, check=False)
        return result.returncode, result.stdout[-MAX_OUTPUT:]
    except FileNotFoundError:
        return 127, f"Command not installed: {args[0]}"
    except subprocess.TimeoutExpired as exc:
        output = exc.stdout or b""
        if isinstance(output, bytes):
            output = output.decode("utf-8", "replace")
        return 124, str(output)[-MAX_OUTPUT:] + "\nTimed out."


def project_path(config: dict[str, Any]) -> Path:
    project = Path(config["project_path"]).expanduser().resolve()
    if not (project / ".git").exists() or not (project / "project.godot").is_file():
        raise RuntimeError("Configured project path is not a canvas_ship Git checkout.")
    return project


def command_device_info(_: dict[str, Any]) -> tuple[int, str]:
    return 0, "\n".join([
        f"Platform: {platform.platform()}",
        f"System: {platform.system()} {platform.release()}",
        f"Architecture: {platform.machine()}",
        f"Python: {platform.python_version()}",
        f"Termux prefix: {os.environ.get('PREFIX', 'unknown')}",
    ])


def command_repo_status(config: dict[str, Any]) -> tuple[int, str]:
    return run_process(["git", "status", "--short", "--branch"], cwd=project_path(config), timeout=30)


def command_git_log(config: dict[str, Any]) -> tuple[int, str]:
    return run_process(["git", "log", "-8", "--oneline", "--decorate"], cwd=project_path(config), timeout=30)


def command_git_diff(config: dict[str, Any]) -> tuple[int, str]:
    project = project_path(config)
    code, summary = run_process(["git", "diff", "--stat"], cwd=project, timeout=30)
    if code != 0:
        return code, summary
    staged_code, staged = run_process(["git", "diff", "--cached", "--stat"], cwd=project, timeout=30)
    if staged_code != 0:
        return staged_code, staged
    return 0, "Unstaged changes:\n" + (summary or "(none)") + "\nStaged changes:\n" + (staged or "(none)")


def command_git_fetch(config: dict[str, Any]) -> tuple[int, str]:
    return run_process(["git", "fetch", "--prune", "origin"], cwd=project_path(config), timeout=180)


def command_git_pull(config: dict[str, Any]) -> tuple[int, str]:
    project = project_path(config)
    status_code, status = run_process(["git", "status", "--porcelain"], cwd=project, timeout=30)
    if status_code != 0:
        return status_code, status
    if status.strip():
        return 2, "Refusing to pull: the working tree has local or untracked changes. Commit or stash them first.\n" + status
    upstream_code, upstream = run_process(
        ["git", "rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}"],
        cwd=project, timeout=30,
    )
    if upstream_code != 0:
        return upstream_code, "Refusing to pull: the current branch has no configured upstream.\n" + upstream
    return run_process(["git", "pull", "--ff-only"], cwd=project, timeout=180)


def command_godot_version(_: dict[str, Any]) -> tuple[int, str]:
    binary = shutil.which("godot") or shutil.which("godot4")
    if not binary:
        return 127, "Godot CLI is not installed or not on PATH. The Godot Android Editor app does not automatically provide a Termux CLI binary."
    return run_process([binary, "--version"], timeout=20)


def command_test_suite(config: dict[str, Any]) -> tuple[int, str]:
    binary = shutil.which("godot") or shutil.which("godot4")
    if not binary:
        return 127, "Skipped: Godot CLI is not installed in Termux. The bridge will not attempt to control the Android Editor UI."
    project = project_path(config)
    commands = [
        [binary, "--headless", "--path", str(project), "--import"],
        [binary, "--headless", "--path", str(project), "--script", "res://.agents/skills/godot-gdscript/assets/check_scripts_compile.gd"],
        [binary, "--headless", "--path", str(project), "--script", "res://tests/test_runner.gd"],
        [binary, "--headless", "--path", str(project), "--script", "res://tests/touch_smoke.gd"],
        [binary, "--headless", "--path", str(project), "--script", "res://tests/radial_touch_smoke.gd"],
        [binary, "--headless", "--path", str(project), "--script", "res://tests/playtest_smoke.gd"],
        [binary, "--headless", "--path", str(project), "--script", "res://tests/timeline_smoke.gd"],
    ]
    logs: list[str] = []
    for args in commands:
        code, output = run_process(args, cwd=project, timeout=600)
        logs.append(f"$ {' '.join(args)}\nexit_code={code}\n{output}")
        if code != 0:
            return code, "\n\n".join(logs)
    return 0, "\n\n".join(logs)


COMMANDS = {
    "device_info": command_device_info,
    "repo_status": command_repo_status,
    "git_log": command_git_log,
    "git_diff": command_git_diff,
    "git_fetch": command_git_fetch,
    "git_pull": command_git_pull,
    "godot_version": command_godot_version,
    "test_suite": command_test_suite,
}


def parse_command(issue: dict[str, Any]) -> str | None:
    try:
        payload = json.loads(issue.get("body") or "")
    except json.JSONDecodeError:
        return None
    if not isinstance(payload, dict) or set(payload) - {"bridge_command", "request_id"}:
        return None
    command = payload.get("bridge_command")
    return command if isinstance(command, str) and command in COMMANDS else None


def process_queue(config: dict[str, Any], github: GitHub) -> int:
    handled = 0
    for issue in github.open_issues():
        if issue.get("pull_request") or not issue.get("title", "").startswith("[TERMUX]"):
            continue
        author = (issue.get("user") or {}).get("login", "")
        if author.lower() != config["allowed_user"].lower():
            continue
        command = parse_command(issue)
        if not command:
            continue
        number = int(issue["number"])
        comments = github.comments(number)
        bodies = [item.get("body", "") for item in comments]
        if any(MARKER_STARTED in body or MARKER_DONE in body for body in bodies):
            continue
        github.comment(number, f"{MARKER_STARTED}\nTermux bridge accepted `{command}`. Only this allowlisted operation will run.")
        try:
            code, output = COMMANDS[command](config)
        except Exception as exc:
            code, output = 1, f"Bridge error: {type(exc).__name__}: {exc}"
        safe_output = output.replace("```", "'''")[-MAX_COMMENT_OUTPUT:]
        github.comment(number, f"{MARKER_DONE}\n**Termux result: `{command}` — {'success' if code == 0 else 'failed'} (exit {code})**\n\n```text\n{safe_output}\n```")
        github.close(number)
        handled += 1
        print(f"Processed issue #{number}: {command} (exit {code})", flush=True)
    return handled


def main() -> int:
    parser = argparse.ArgumentParser(description="DANKYANZ GitHub-backed Termux bridge")
    parser.add_argument("--setup", action="store_true", help="securely save local GitHub bridge configuration")
    parser.add_argument("--once", action="store_true", help="poll once and exit")
    parser.add_argument("--poll-seconds", type=int, default=None, help="poll interval (minimum 15 seconds)")
    args = parser.parse_args()
    if args.setup:
        setup()
        return 0
    try:
        config = load_config()
        github = GitHub(config["token"], config["repo"])
        interval = max(15, args.poll_seconds or int(config.get("poll_seconds", 30)))
        while True:
            try:
                count = process_queue(config, github)
                if args.once:
                    print(f"Queue checked; {count} task(s) processed.")
                    return 0
            except Exception as exc:
                print(f"Bridge polling error: {type(exc).__name__}: {exc}", file=sys.stderr, flush=True)
                if args.once:
                    return 1
            if args.once:
                return 0
            time.sleep(interval)
    except Exception as exc:
        print(f"Setup/runtime error: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
