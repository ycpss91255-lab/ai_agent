import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys


def inventory(directory, root):
    files = {}

    def visit(folder):
        if folder == root:
            return
        for entry in folder.iterdir():
            if entry == root:
                continue
            info = entry.lstat()
            files[entry] = (info.st_ino, info.st_size, info.st_mtime_ns, info.st_ctime_ns)
            if not entry.is_symlink() and entry.is_dir():
                visit(entry)

    visit(directory.resolve(strict=True))
    return files


def watch(root, directory, command):
    before = inventory(directory, root)
    status = subprocess.run(command).returncode
    after = inventory(directory, root)
    for path in sorted(before.keys() | after.keys()):
        if before.get(path) != after.get(path):
            print("outside:", path)
            status = status or 1
    return status


def output(*args, **kwargs):
    return subprocess.check_output(args, text=True, **kwargs).strip()


def check(root, refresh):
    failed = False

    def report(label, path):
        nonlocal failed
        actual = Path(path).resolve()
        inside = actual == root or root in actual.parents
        if not inside:
            failed = True
        print("ok" if inside else "outside", label, path,
              "-> " + str(actual) if str(actual) != str(path) else "")

    repo = Path(__file__).resolve().parents[2]
    os.chdir(repo)
    report("checkout", repo)
    home = Path.home()
    report("HOME", home)
    report("install", home / ".local/bin/just")
    report("just", shutil.which("just") or home / ".local/bin/just")
    docker = Path(os.getenv("DOCKER_CONFIG") or home / ".docker")
    report("DOCKER_CONFIG", docker)
    report("BUILDX_CONFIG", os.getenv("BUILDX_CONFIG") or docker / "buildx")
    report("TMPDIR", os.getenv("TMPDIR") or "/tmp")
    for var in ("XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_STATE_HOME",
                "XDG_CACHE_HOME", "XDG_RUNTIME_DIR", "JUST_TEMPDIR", "TMP", "TEMP"):
        if os.getenv(var):
            report(var, os.environ[var])
    for name in (".claude", ".codex", ".gemini", ".agents", ".config/gh"):
        report("pre-run", home / name)
    for name in ("data", "log", ".env", ".env.local", ".env.generated",
                 "setup.local.toml", "compose.yaml", "compose.host.yaml"):
        report("checkout", repo / name)
    if failed:
        return 1

    print("daemon exception", output("docker", "info", "--format", "{{.DockerRootDir}}"))
    if refresh:
        selected = os.getenv("AI_AGENT_PROFILE")
        states = [repo / "data/profile" / selected if selected else repo]
    else:
        states = [repo] + sorted(p.parent for p in repo.glob("data/profile/*/setup.local.toml"))
    for state in states:
        profile = "" if state == repo else state.name
        env = dict(os.environ, AI_AGENT_PROFILE=profile)
        data = state if profile else repo / "data"
        report("snapshot", data / "host-claude")
        report("memory", data / "memory")
        generated = state / ".env.generated"
        stale = not generated.is_file() or not (state / "compose.yaml").is_file()
        apply = ["./script/setup.sh", "apply"]
        hint = "just docker setup apply"
        if profile:
            local = state / "setup.local.toml"
            stale = stale or any(path.stat().st_mtime_ns > generated.stat().st_mtime_ns
                                 for path in (repo / "setup.toml", local))
            apply.extend(["--local-conf", str(local.relative_to(repo)), "-o", str(state.relative_to(repo))])
            hint = f"just setup profile {profile} DIR"
        elif not stale:
            stale = subprocess.run(["./script/setup.sh", "check-drift"], stdout=subprocess.DEVNULL).returncode != 0
        if stale:
            if not refresh:
                raise ValueError(f"{state}: refresh settings with '{hint}'")
            output(*apply, env=env)
        preview = output("./script/local/run/host_mounts.sh", "--preview", env=env)
        config = json.loads(output("./script/local/run/compose.sh", "--preview",
                                   "config", "--format", "json", input=preview, env=env))
        project = config["name"]
        for mount in config["services"]["devel"].get("volumes", []):
            if mount["type"] == "bind":
                report(f'{project} {mount["target"]}', mount["source"])
        ids = output("docker", "ps", "-q", "--filter",
                     f"label=com.docker.compose.project={project}").split()
        for container in ids:
            mounts = json.loads(output("docker", "inspect", "--format", "{{json .Mounts}}", container))
            for mount in mounts:
                if mount["Type"] == "bind":
                    report(f'{container} {mount["Destination"]}', mount["Source"])
    return int(failed)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("root", type=Path)
    parser.add_argument("--watch", type=Path)
    parser.add_argument("--refresh", action="store_true")
    args, command = parser.parse_known_args()
    root = args.root.resolve(strict=True)
    if not root.is_dir() or root == Path("/"):
        parser.error("choose a private directory")
    if args.watch:
        if len(command) < 2 or command[0] != "--":
            parser.error("expected --watch DIR -- COMMAND ...")
        directory = args.watch.resolve(strict=True)
        if directory == root or root in directory.parents:
            parser.error("--watch DIR must be outside the allowed directory")
        return watch(root, directory, command[1:])
    if command:
        parser.error("unexpected arguments")
    return check(root, args.refresh)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, RuntimeError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        sys.exit(f"check: {error}")
