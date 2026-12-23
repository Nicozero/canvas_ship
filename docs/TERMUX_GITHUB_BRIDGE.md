# DANKYANZ GitHub-backed Termux bridge

The bridge lets this ChatGPT project request a small set of operations on an Android device running Termux, without an OpenAI API key. ChatGPT creates a specially formatted GitHub issue using the connected GitHub integration. A Termux process on the device polls the repository using a fine-grained GitHub token, runs one allowlisted operation, posts the result as an issue comment, and closes the issue.

This is a pull-based bridge: the phone makes outbound HTTPS requests to GitHub. It does not open an inbound port, expose SSH, or run an arbitrary shell command supplied by an issue.

## Security model

- Create a **fine-grained** GitHub personal access token scoped only to `Nicozero/canvas_ship`.
- Grant repository permissions: **Issues: Read and write**; **Metadata: Read-only**. Do not grant Contents, Actions, Administration, or workflow permissions for this bridge.
- The token is entered with hidden terminal input and stored in `~/.config/dankyanz-bridge/config.json` with owner-only permissions (`0600`). Never commit this file or paste the token into a GitHub issue/chat.
- Configure the exact GitHub username permitted to create bridge tasks. Issues from any other author are ignored.
- The issue body must be a JSON object with exactly `bridge_command` and optional `request_id`. The command must match the hard-coded allowlist. No shell parsing, `eval`, or arbitrary command arguments are supported.
- The allowlist is `device_info`, `repo_status`, `git_log`, `git_diff`, `git_fetch`, `git_pull`, `godot_version`, and `test_suite`.
- `git_pull` refuses to run if the working tree contains modified, staged, or untracked files, requires a configured upstream, and uses `git pull --ff-only` to prevent merge commits or conflict resolution. Review local changes before requesting it.
- `git_fetch` contacts the configured `origin` remote and updates remote-tracking refs; it does not merge changes into the working tree.
- The agent writes a started marker before running a task, posts bounded output, and closes the issue. A task with a started marker is not automatically repeated after a crash; inspect it before manually recovering it.
- Treat output as private project/device information. Do not add personal identifiers, phone numbers, Wi-Fi details, or location data to commands or reports.

## Android setup

1. Install **Termux** from your chosen distribution source.
2. In Termux, install the small runtime dependencies:

   ```sh
   pkg update
   pkg install python git
   ```

3. Clone the repository (or use the existing checkout):

   ```sh
   git clone https://github.com/Nicozero/canvas_ship.git
   cd canvas_ship
   ```

4. Configure the bridge. The token input is hidden:

   ```sh
   python tools/termux_bridge.py --setup
   ```

   Enter `Nicozero/canvas_ship`, your GitHub login, and the local checkout path when prompted. Paste the fine-grained token only into the hidden token prompt.

5. Test locally without waiting for a task:

   ```sh
   python tools/termux_bridge.py --once
   ```

6. Start the polling agent:

   ```sh
   python tools/termux_bridge.py
   ```

   Keep the Termux session alive. Android battery optimization may stop background work; for a persistent session use Termux's wake lock intentionally and review Android's battery settings. The default poll interval is 30 seconds; minimum is 15 seconds.

## Requesting a task from ChatGPT

Create a GitHub issue in `Nicozero/canvas_ship` with a title beginning `[TERMUX]` and a JSON body. The issue author must be the configured allowed GitHub username.

Example: request device details:

```json
{
  "bridge_command": "device_info",
  "request_id": "android-check-001"
}
```

Supported commands:

| Command | Result |
|---|---|
| `device_info` | Platform, OS release, architecture, Python version, Termux prefix (where available). |
| `repo_status` | `git status --short --branch` for the configured local checkout. |
| `git_log` | The latest eight commits (`git log --oneline`). |
| `git_diff` | Summary of staged and unstaged tracked-file changes; does not expose full file contents. |
| `git_fetch` | Fetch and prune remote-tracking refs from `origin`; does not change checked-out files. |
| `git_pull` | Fast-forward-only pull for the current branch, only when the working tree is clean and an upstream is configured. |
| `godot_version` | Godot CLI version, if `godot` or `godot4` is on Termux PATH. |
| `test_suite` | Import, compile check, and the repository's five existing headless test runners, but only if a Godot CLI binary is available. |

The agent replies on the issue with the result and closes it. ChatGPT can then read the issue/comment through the existing GitHub integration.

## Git behavior and recommended workflow

Use the read-only commands first:

1. `repo_status` to see whether the checkout is clean.
2. `git_log` to confirm the current commit.
3. `git_diff` to review the size of local tracked-file changes.
4. `git_fetch` to refresh remote information.
5. Request `git_pull` only when you intend to update the phone's checkout and it is clean.

The bridge does not commit, push, switch branches, reset, stash, or run user-provided Git arguments. Keep commits and pushes explicit so local work is not silently overwritten or published.

## Godot-on-Android limitation

The Android Godot Editor app does not automatically install a Linux-style `godot` CLI executable into Termux. The bridge checks for a CLI and reports a clear skip if none exists; it does not try to automate or control the Godot Android Editor UI. Use the Android Editor for interactive device testing, and use the bridge for basic platform information, repository status, and any CLI checks supported by the installed environment. Godot's official Android editor is an Android app, while the documented command-line workflow expects an editor binary that can run in a terminal.

## Recovery and troubleshooting

- `401` or `403`: check token expiry and repository scope; ensure Issues read/write and Metadata read permissions are granted.
- No tasks are picked up: confirm the issue title begins `[TERMUX]`, the issue body is valid JSON, the author matches the configured GitHub login, and the agent is running against the same repository.
- A task has a started marker but no result: inspect the phone/Termux process first. The agent intentionally avoids repeating a possibly completed operation. Close the stale issue and create a new task after resolving the cause.
- A pull is refused: inspect `git status --short --branch`, commit or stash local work yourself, and confirm the current branch has an upstream.
- Stop the agent with `Ctrl+C`. Revoke the fine-grained token in GitHub settings if the phone is lost or the token may have been exposed.

## Implementation notes

`tools/termux_bridge.py` uses only Python's standard library. GitHub REST is used solely as a task queue and result channel. The bridge does not call OpenAI services. All command execution uses argument arrays with `subprocess.run(..., shell=False)` and fixed command definitions.

Run the bridge unit tests with `python -m unittest discover -s tests -p 'test_termux_bridge.py'` before changing the allowlist or GitHub polling behavior.

The bridge uses only Python's standard library; no pip dependencies are required. Run its unit tests with `python -m unittest discover -s tests -p 'test_termux_bridge.py'` before changing its polling or allowlist behavior.
