#!/usr/bin/env python3
"""Idempotently apply the SideSign GrandSlam auth patch (-20970 / -29004 / 503)."""

from __future__ import annotations

import subprocess
import sys
from pathlib import Path


def run_git(sidesign_dir: Path, args: list[str]) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["git", "-C", str(sidesign_dir), *args],
        capture_output=True,
        text=True,
        check=False,
    )


def main() -> int:
    repo_root = Path(__file__).resolve().parent.parent
    patch_file = repo_root / "patches" / "sidesign-auth-20970.patch"
    sidesign_dir = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else (repo_root / "Dependencies" / "SideSign")

    if not patch_file.is_file():
        print(f"Error: SideSign patch file not found at {patch_file}", file=sys.stderr)
        return 1

    if not (sidesign_dir / "Package.swift").is_file():
        print(
            f"Error: SideSign submodule is not initialized at {sidesign_dir}. "
            "Run 'git submodule update --init --recursive' first.",
            file=sys.stderr,
        )
        return 1

    already_applied = run_git(sidesign_dir, ["apply", "--reverse", "--check", str(patch_file)])
    if already_applied.returncode == 0:
        print(f"SideSign auth patch already applied in {sidesign_dir}.")
        return 0

    check = run_git(sidesign_dir, ["apply", "--check", str(patch_file)])
    if check.returncode != 0:
        print(f"Error: Failed to apply {patch_file} cleanly to {sidesign_dir}.", file=sys.stderr)
        if check.stderr:
            print(check.stderr.strip(), file=sys.stderr)
        return 1

    applied = run_git(sidesign_dir, ["apply", str(patch_file)])
    if applied.returncode != 0:
        print(f"Error: git apply failed for {patch_file}.", file=sys.stderr)
        if applied.stderr:
            print(applied.stderr.strip(), file=sys.stderr)
        return 1

    print(f"Applied SideSign auth patch ({patch_file}) to {sidesign_dir}.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
