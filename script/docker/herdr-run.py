#!/usr/bin/python3 -I
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile


def report(cli, state):
    action = "release-agent" if state == "release" else "report-agent"
    command = [os.environ.get("HERDR_BIN_PATH") or "herdr", "pane", action,
               os.environ["HERDR_PANE_ID"], "--source", f"ai-agent:{cli}",
               "--agent", f"container-{cli}"]
    if state != "release":
        command.extend(["--state", state])
    try:
        subprocess.run(command, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL, timeout=1)
    except (OSError, subprocess.TimeoutExpired):
        pass


def hook():
    cli = os.environ.get("AI_AGENT_HERDR_CLI")
    if not cli or not os.environ.get("HERDR_PANE_ID"):
        return
    try:
        payload = json.load(sys.stdin)
    except ValueError:
        return
    if not isinstance(payload, dict) or payload.get("agent_id"):
        return
    event = payload.get("hook_event_name") or payload.get("hookEventName")
    if event in ("UserPromptSubmit", "PreInvocation", "PreToolUse", "PostToolUse", "PostToolUseFailure"):
        report(cli, "working")
    elif event == "PermissionRequest":
        report(cli, "blocked")
    elif event in ("Stop", "StopFailure", "Interrupt"):
        report(cli, "idle")
    if cli == "agy":
        print("{}")


def private_command(cli, argv, tmp):
    mount = ["bwrap", "--dev-bind", "/", "/"]
    try:
        if cli == "codex":
            mount.extend(["--ro-bind", "/etc/agent-cli/codex", "/etc/codex"])
        else:
            mount.extend(agy_mount(tmp))
        mount.append("--")
        subprocess.run(mount + ["/bin/true"], check=True, stderr=subprocess.DEVNULL)
    except (OSError, ValueError, TypeError, subprocess.CalledProcessError):
        print(f"{cli}: cannot mount private herdr hooks, only reporting startup and exit", file=sys.stderr)
        return argv
    if cli == "agy":
        argv.insert(1, "--no-server")
    return mount + argv


def agy_mount(tmp):
    directory = Path.home() / ".gemini/config"
    hooks = directory / "hooks.json"
    merged = Path(tmp) / "hooks.json"
    mount = []
    existing = json.loads(hooks.read_text()) if hooks.exists() else {}
    existing["ai-agent-herdr"] = {
        event: [{"type": "command", "command": "/usr/local/bin/herdr-run"}]
        for event in ("PreInvocation", "Stop")
    }
    merged.write_text(json.dumps(existing))
    if not hooks.exists():
        directory.mkdir(parents=True, exist_ok=True)
        mount.extend(["--tmpfs", str(directory)])
        for entry in directory.iterdir():
            mount.extend(["--bind", str(entry), str(entry)])
    return mount + ["--ro-bind", str(merged), str(hooks)]


def launch(argv):
    cli = Path(argv[0]).name
    os.environ.pop("HERDR_ENV", None)
    os.environ.pop("AI_AGENT_HERDR_SHELL", None)
    os.environ["AI_AGENT_HERDR_CLI"] = cli
    with tempfile.TemporaryDirectory() as tmp:
        if cli == "claude":
            argv[1:1] = ["--settings", "/etc/agent-cli/claude.json"]
        else:
            argv = private_command(cli, argv, tmp)
        report(cli, "idle")
        try:
            child = subprocess.Popen(argv)
            for sig in (signal.SIGHUP, signal.SIGTERM):
                signal.signal(sig, lambda signum, frame: child.send_signal(signum))
            signal.signal(signal.SIGINT, signal.SIG_IGN)
            status = child.wait()
            return status if status >= 0 else 128 - status
        finally:
            report(cli, "release")


if __name__ == "__main__":
    if len(sys.argv) == 1:
        hook()
    else:
        sys.exit(launch(sys.argv[1:]))
