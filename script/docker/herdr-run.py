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
    home = Path.home()
    claude = Path(os.environ.get("CLAUDE_CONFIG_DIR") or home / ".claude")
    codex = Path(os.environ.get("CODEX_HOME") or home / ".codex")
    agy = home / ".gemini/config"
    directory = {"claude": claude / "hooks", "codex": codex, "agy": agy / "hooks"}[cli]
    session = directory / "herdr-agent-state.sh"
    mounts = []
    if session.is_file():
        mask = tmp / "session.sh"
        mask.write_text("#!/bin/sh\n" + ("echo '{}'\n" if cli == "agy" else "exit 0\n"))
        mask.chmod(0o700)
        mounts.append([str(mask), str(session)])
    if cli == "claude":
        argv[1:1] = ["--settings", "/etc/agent-cli/claude.json"]
    elif cli == "codex":
        mounts.append(["/etc/agent-cli/codex", "/etc/codex"])
    elif (agy / "hooks.json").is_file():
        hooks = agy / "hooks.json"
        try:
            existing = json.loads(hooks.read_text())
            existing["ai-agent-herdr"] = {
                event: [{"type": "command", "command": "/usr/local/bin/herdr-run"}]
                for event in ("PreInvocation", "Stop")
            }
            merged = tmp / "hooks.json"
            merged.write_text(json.dumps(existing))
            mounts.append([str(merged), str(hooks)])
        except (OSError, ValueError, TypeError):
            print("agy: cannot load hooks, only reporting startup and exit", file=sys.stderr)
    if not mounts:
        return argv
    if os.environ.get("AS_HOST_USER"):
        prefix = ["unshare", "--user", "--map-current-user", "--keep-caps"]
    else:
        prefix = ["/usr/bin/sudo", "-n", "-E", "/usr/bin/unshare"]
    prefix.extend(["--mount", "--propagation", "private", "--"])
    env = tmp / "environment"
    env.write_text(json.dumps(dict(os.environ)))
    return prefix + [__file__, "--mount", json.dumps(mounts), str(env), *argv]


def mounted(mounts, env, argv):
    root = os.geteuid() == 0
    for source, target in json.loads(mounts):
        subprocess.run(["/usr/bin/mount" if root else "mount", "--bind", source, target], check=True)
    if root and "SUDO_UID" in os.environ:
        os.initgroups(os.environ["SUDO_USER"], int(os.environ["SUDO_GID"]))
        os.setgid(int(os.environ["SUDO_GID"]))
        os.setuid(int(os.environ["SUDO_UID"]))
    environment = json.loads(Path(env).read_text())
    Path(env).unlink()
    if not root:
        argv = ["/usr/bin/setpriv", "--inh-caps=-all", "--ambient-caps=-all", "--", *argv]
    os.execve(argv[0], argv, environment)


def launch(argv):
    cli = Path(argv[0]).name
    os.environ.pop("AI_AGENT_HERDR_SHELL", None)
    os.environ["AI_AGENT_HERDR_CLI"] = cli
    with tempfile.TemporaryDirectory() as tmp:
        command = private_command(cli, argv.copy(), Path(tmp))
        report(cli, "idle")
        try:
            child = subprocess.Popen(command)
            for sig in (signal.SIGHUP, signal.SIGTERM):
                signal.signal(sig, lambda signum, frame: child.send_signal(signum))
            signal.signal(signal.SIGINT, signal.SIG_IGN)
            status = child.wait()
            if status and (Path(tmp) / "environment").exists():
                print(f"{cli}: cannot mount private hooks, starting with original hooks", file=sys.stderr)
                signal.signal(signal.SIGINT, signal.SIG_DFL)
                child = subprocess.Popen(argv)
                signal.signal(signal.SIGINT, signal.SIG_IGN)
                status = child.wait()
            return status if status >= 0 else 128 - status
        finally:
            report(cli, "release")


if __name__ == "__main__":
    if len(sys.argv) == 1:
        hook()
    elif sys.argv[1] == "--mount":
        mounted(sys.argv[2], sys.argv[3], sys.argv[4:])
    else:
        sys.exit(launch(sys.argv[1:]))
