#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
import os
import platform
import shutil
import subprocess
import sys
from datetime import datetime
from pathlib import Path
from typing import Iterable


REPO_ROOT = Path(__file__).resolve().parents[1]
if getattr(sys, "frozen", False) and hasattr(sys, "_MEIPASS"):
    DATA_ROOT = Path(getattr(sys, "_MEIPASS"))
else:
    DATA_ROOT = REPO_ROOT

WINDOWS_SRC = DATA_ROOT / "Windows"
LINUX_SRC = DATA_ROOT / "Linux"
BACKUP_DIRNAME = ".zhtool-backups"


class ToolError(RuntimeError):
    pass


def now_stamp() -> str:
    return datetime.now().strftime("%Y%m%d-%H%M%S")


def ensure_file(path: Path, label: str) -> Path:
    if not path.is_file():
        raise ToolError(f"{label} not found: {path}")
    return path


def source_files(kind: str) -> tuple[Path, Path]:
    if kind in {"windows"}:
        root = WINDOWS_SRC
    elif kind in {"linux", "android", "wsl"}:
        root = LINUX_SRC
    else:
        raise ToolError(f"Unsupported source kind: {kind}")
    return (
        ensure_file(root / "main.js", "source main.js"),
        ensure_file(root / "renderer.js", "source renderer.js"),
    )


def normalize_local_target(path: Path) -> Path:
    if not path.exists():
        raise ToolError(f"Target path not found: {path}")

    direct_main = path / "main.js"
    direct_renderer = path / "renderer.js"
    if direct_main.is_file() and direct_renderer.is_file():
        return path

    nested = path / "resources" / "app"
    nested_main = nested / "main.js"
    nested_renderer = nested / "renderer.js"
    if nested_main.is_file() and nested_renderer.is_file():
        return nested

    raise ToolError(f"Not a GitHub Desktop app folder: {path}")


def ensure_local_backup(target: Path) -> Path:
    backup = target / BACKUP_DIRNAME / now_stamp()
    backup.mkdir(parents=True, exist_ok=True)
    shutil.copy2(target / "main.js", backup / "main.js")
    shutil.copy2(target / "renderer.js", backup / "renderer.js")
    return backup


def local_apply(target: Path, src_kind: str) -> dict[str, str]:
    target = normalize_local_target(target.resolve())
    src_main, src_renderer = source_files(src_kind)
    backup = ensure_local_backup(target)
    shutil.copy2(src_main, target / "main.js")
    shutil.copy2(src_renderer, target / "renderer.js")
    return {
        "target": str(target),
        "backup": str(backup),
    }


def local_restore(target: Path) -> dict[str, str]:
    target = normalize_local_target(target.resolve())
    backup_root = target / BACKUP_DIRNAME
    if not backup_root.exists():
        raise ToolError(f"Backup folder not found: {backup_root}")
    versions = sorted([p for p in backup_root.iterdir() if p.is_dir()], reverse=True)
    if not versions:
        raise ToolError(f"No backups found in: {backup_root}")
    latest = versions[0]
    ensure_file(latest / "main.js", "backup main.js")
    ensure_file(latest / "renderer.js", "backup renderer.js")
    shutil.copy2(latest / "main.js", target / "main.js")
    shutil.copy2(latest / "renderer.js", target / "renderer.js")
    return {
        "target": str(target),
        "restored_from": str(latest),
    }


def detect_windows_paths() -> list[str]:
    out: list[str] = []
    local_appdata = Path(os.environ.get("LOCALAPPDATA", ""))
    root = local_appdata / "GitHubDesktop"
    if root.exists():
        for d in sorted(root.glob("app-*"), reverse=True):
            app = d / "resources" / "app"
            if (app / "main.js").is_file() and (app / "renderer.js").is_file():
                out.append(str(app))

    for base_key in ("ProgramFiles", "ProgramFiles(x86)"):
        base = os.environ.get(base_key)
        if not base:
            continue
        app = Path(base) / "GitHub Desktop" / "resources" / "app"
        if (app / "main.js").is_file() and (app / "renderer.js").is_file():
            out.append(str(app))

    seen: set[str] = set()
    unique: list[str] = []
    for p in out:
        if p not in seen:
            seen.add(p)
            unique.append(p)
    return unique


def detect_linux_paths() -> list[str]:
    candidates = [
        Path("/usr/lib/github-desktop/resources/app"),
        Path("/usr/share/github-desktop/resources/app"),
        Path("/opt/github-desktop/resources/app"),
    ]
    out = []
    for c in candidates:
        if (c / "main.js").is_file() and (c / "renderer.js").is_file():
            out.append(str(c))
    return out


def _strip_nul(s: str) -> str:
    return s.replace("\x00", "").strip()


def wsl_distros() -> list[str]:
    try:
        proc = subprocess.run(
            ["wsl.exe", "-l", "-q"],
            capture_output=True,
            check=True,
        )
    except Exception:
        return []
    raw = proc.stdout or b""
    if b"\x00" in raw:
        decoded = raw.decode("utf-16-le", errors="ignore")
    else:
        decoded = raw.decode("utf-8", errors="ignore")
    lines = [_strip_nul(x) for x in decoded.splitlines()]
    return [x for x in lines if x]


def run_wsl(distro: str, script: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["wsl.exe", "-d", distro, "--", "bash", "-lc", script],
        capture_output=True,
        text=True,
        check=True,
    )


def win_to_wsl_path(distro: str, path: Path) -> str:
    proc = run_wsl(distro, f"wslpath -a {shell_quote(str(path))}")
    out = proc.stdout.strip()
    if not out:
        raise ToolError(f"Cannot map Windows path into WSL: {path}")
    return out


def shell_quote(value: str) -> str:
    return "'" + value.replace("'", "'\"'\"'") + "'"


def normalize_wsl_target(distro: str, target: str) -> str:
    script = "\n".join(
        [
            "set -euo pipefail",
            f"t={shell_quote(target)}",
            "if [[ -f \"$t/main.js\" && -f \"$t/renderer.js\" ]]; then echo \"$t\"; exit 0; fi",
            "if [[ -f \"$t/resources/app/main.js\" && -f \"$t/resources/app/renderer.js\" ]]; then echo \"$t/resources/app\"; exit 0; fi",
            "echo INVALID",
        ]
    )
    proc = run_wsl(distro, script)
    out = proc.stdout.strip()
    if out == "INVALID" or not out:
        raise ToolError(f"Not a GitHub Desktop app folder in WSL: {target}")
    return out


def detect_wsl_paths(distro: str) -> list[str]:
    script = "\n".join(
        [
            "set -euo pipefail",
            "for p in /usr/lib/github-desktop/resources/app /usr/share/github-desktop/resources/app /opt/github-desktop/resources/app; do",
            "  if [[ -f \"$p/main.js\" && -f \"$p/renderer.js\" ]]; then",
            "    echo \"$p\"",
            "  fi",
            "done",
        ]
    )
    proc = run_wsl(distro, script)
    return [x.strip() for x in proc.stdout.splitlines() if x.strip()]


def wsl_apply(distro: str, target: str | None) -> dict[str, str]:
    src_main, src_renderer = source_files("wsl")
    src_main_wsl = win_to_wsl_path(distro, src_main)
    src_renderer_wsl = win_to_wsl_path(distro, src_renderer)

    if target is None:
        paths = detect_wsl_paths(distro)
        if not paths:
            raise ToolError("No GitHub Desktop app path detected in WSL.")
        target = paths[0]

    normalized = normalize_wsl_target(distro, target)
    stamp = now_stamp()
    script = "\n".join(
        [
            "set -euo pipefail",
            f"target={shell_quote(normalized)}",
            f"src_main={shell_quote(src_main_wsl)}",
            f"src_renderer={shell_quote(src_renderer_wsl)}",
            f"stamp={shell_quote(stamp)}",
            f"backup=\"$target/{BACKUP_DIRNAME}/$stamp\"",
            "mkdir -p \"$backup\"",
            "cp \"$target/main.js\" \"$backup/main.js\"",
            "cp \"$target/renderer.js\" \"$backup/renderer.js\"",
            "cp \"$src_main\" \"$target/main.js\"",
            "cp \"$src_renderer\" \"$target/renderer.js\"",
            "echo \"$backup\"",
        ]
    )
    proc = run_wsl(distro, script)
    backup = proc.stdout.strip().splitlines()[-1]
    return {
        "distro": distro,
        "target": normalized,
        "backup": backup,
    }


def wsl_restore(distro: str, target: str | None) -> dict[str, str]:
    if target is None:
        paths = detect_wsl_paths(distro)
        if not paths:
            raise ToolError("No GitHub Desktop app path detected in WSL.")
        target = paths[0]
    normalized = normalize_wsl_target(distro, target)
    script = "\n".join(
        [
            "set -euo pipefail",
            f"target={shell_quote(normalized)}",
            f"backup_root=\"$target/{BACKUP_DIRNAME}\"",
            "if [[ ! -d \"$backup_root\" ]]; then echo NO_BACKUP; exit 0; fi",
            "latest=$(ls -1 \"$backup_root\" | sort -r | head -n 1 || true)",
            "if [[ -z \"$latest\" ]]; then echo NO_BACKUP; exit 0; fi",
            "src=\"$backup_root/$latest\"",
            "cp \"$src/main.js\" \"$target/main.js\"",
            "cp \"$src/renderer.js\" \"$target/renderer.js\"",
            "echo \"$src\"",
        ]
    )
    proc = run_wsl(distro, script)
    result = proc.stdout.strip().splitlines()
    if not result or result[-1] == "NO_BACKUP":
        raise ToolError(f"No backup found for: {normalized}")
    restored = result[-1]
    return {
        "distro": distro,
        "target": normalized,
        "restored_from": restored,
    }


def detect_auto() -> dict[str, object]:
    sys_name = platform.system().lower()
    if "windows" in sys_name:
        return {
            "platform": "windows",
            "paths": detect_windows_paths(),
            "wsl_distros": wsl_distros(),
        }
    if "linux" in sys_name:
        return {
            "platform": "linux",
            "paths": detect_linux_paths(),
        }
    return {"platform": sys_name, "paths": []}


def parse_args(argv: Iterable[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="GithubDesktopTW multi-platform tool")
    sub = parser.add_subparsers(dest="command", required=True)

    detect = sub.add_parser("detect", help="Detect target paths")
    detect.add_argument("--platform", default="auto", choices=["auto", "windows", "linux", "wsl"])
    detect.add_argument("--distro", default="Ubuntu")

    apply_cmd = sub.add_parser("apply", help="Apply translated files")
    apply_cmd.add_argument("--platform", default="auto", choices=["auto", "windows", "linux", "wsl", "android"])
    apply_cmd.add_argument("--target", default=None)
    apply_cmd.add_argument("--distro", default="Ubuntu")

    restore_cmd = sub.add_parser("restore", help="Restore from latest backup")
    restore_cmd.add_argument("--platform", default="auto", choices=["auto", "windows", "linux", "wsl", "android"])
    restore_cmd.add_argument("--target", default=None)
    restore_cmd.add_argument("--distro", default="Ubuntu")

    sub.add_parser("self-test", help="Run source and environment checks")
    return parser.parse_args(list(argv))


def resolve_platform(requested: str) -> str:
    if requested != "auto":
        return requested
    system_name = platform.system().lower()
    if "windows" in system_name:
        return "windows"
    if "linux" in system_name:
        if os.environ.get("PREFIX", "").startswith("/data/data/com.termux"):
            return "android"
        return "linux"
    return system_name


def run_self_test() -> dict[str, object]:
    win_main = WINDOWS_SRC / "main.js"
    win_renderer = WINDOWS_SRC / "renderer.js"
    lin_main = LINUX_SRC / "main.js"
    lin_renderer = LINUX_SRC / "renderer.js"
    data: dict[str, object] = {
        "windows_source_exists": win_main.is_file() and win_renderer.is_file(),
        "linux_source_exists": lin_main.is_file() and lin_renderer.is_file(),
        "repo_root": str(REPO_ROOT),
        "platform": platform.system(),
    }
    if platform.system().lower().startswith("win"):
        data["windows_paths"] = detect_windows_paths()
        data["wsl_distros"] = wsl_distros()
    elif platform.system().lower().startswith("linux"):
        data["linux_paths"] = detect_linux_paths()
    return data


def cmd_detect(ns: argparse.Namespace) -> dict[str, object]:
    if ns.platform == "auto":
        return detect_auto()
    if ns.platform == "windows":
        return {"platform": "windows", "paths": detect_windows_paths()}
    if ns.platform == "linux":
        return {"platform": "linux", "paths": detect_linux_paths()}
    if ns.platform == "wsl":
        return {"platform": "wsl", "distro": ns.distro, "paths": detect_wsl_paths(ns.distro)}
    raise ToolError(f"Unsupported platform for detect: {ns.platform}")


def cmd_apply(ns: argparse.Namespace) -> dict[str, str]:
    pf = resolve_platform(ns.platform)
    if pf == "windows":
        target = Path(ns.target) if ns.target else None
        if target is None:
            paths = detect_windows_paths()
            if not paths:
                raise ToolError("No GitHub Desktop app path detected on Windows.")
            target = Path(paths[0])
        return local_apply(target, "windows")
    if pf in {"linux", "android"}:
        target = Path(ns.target) if ns.target else None
        if target is None:
            paths = detect_linux_paths()
            if not paths:
                raise ToolError("No GitHub Desktop app path detected on Linux.")
            target = Path(paths[0])
        return local_apply(target, "linux")
    if pf == "wsl":
        return wsl_apply(ns.distro, ns.target)
    raise ToolError(f"Unsupported apply platform: {pf}")


def cmd_restore(ns: argparse.Namespace) -> dict[str, str]:
    pf = resolve_platform(ns.platform)
    if pf == "windows":
        target = Path(ns.target) if ns.target else None
        if target is None:
            paths = detect_windows_paths()
            if not paths:
                raise ToolError("No GitHub Desktop app path detected on Windows.")
            target = Path(paths[0])
        return local_restore(target)
    if pf in {"linux", "android"}:
        target = Path(ns.target) if ns.target else None
        if target is None:
            paths = detect_linux_paths()
            if not paths:
                raise ToolError("No GitHub Desktop app path detected on Linux.")
            target = Path(paths[0])
        return local_restore(target)
    if pf == "wsl":
        return wsl_restore(ns.distro, ns.target)
    raise ToolError(f"Unsupported restore platform: {pf}")


def main(argv: Iterable[str]) -> int:
    ns = parse_args(argv)
    try:
        if ns.command == "self-test":
            print(json.dumps(run_self_test(), ensure_ascii=False, indent=2))
            return 0
        if ns.command == "detect":
            print(json.dumps(cmd_detect(ns), ensure_ascii=False, indent=2))
            return 0
        if ns.command == "apply":
            print(json.dumps(cmd_apply(ns), ensure_ascii=False, indent=2))
            return 0
        if ns.command == "restore":
            print(json.dumps(cmd_restore(ns), ensure_ascii=False, indent=2))
            return 0
        raise ToolError(f"Unknown command: {ns.command}")
    except ToolError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 2
    except subprocess.CalledProcessError as exc:
        detail = exc.stderr.strip() if exc.stderr else str(exc)
        print(f"ERROR: command failed: {detail}", file=sys.stderr)
        return 3


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
