#!/usr/bin/env python3
"""List Terraform root stacks affected by a git diff, as a JSON array (for a CI matrix).

A stack is any directory under live/ that contains a backend.tf (live/bootstrap is excluded:
it is applied by hand). A stack is "affected" when:
  - a file inside it changed, or
  - a file inside a LOCAL module it uses (directly or transitively) changed, or
  - a global file changed (Terraform version, lint config, CI workflows, this script).

Usage:
  scripts/changed-stacks.py origin/main     # stacks affected by HEAD vs merge-base with origin/main
  scripts/changed-stacks.py --all           # every stack (drift detection)
  scripts/changed-stacks.py --all --env prod

Output: a JSON array of objects, sorted so dev comes before prod:
  [{"stack": "live/dev/storage", "env": "dev", "ENV": "DEV"}, ...]
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LIVE = ROOT / "live"
EXCLUDED_STACKS = {"live/bootstrap"}
GLOBAL_TRIGGERS = (
    ".terraform-version",
    ".tflint.hcl",
    ".github/workflows/ci.yml",
    ".github/workflows/deploy.yml",
    "scripts/changed-stacks.py",
)
SOURCE_RE = re.compile(r'^\s*source\s*=\s*"(\.{1,2}/[^"]+)"', re.MULTILINE)


def rel(path: Path) -> str:
    return path.resolve().relative_to(ROOT).as_posix()


ENV_ORDER = {"dev": 0, "sandbox": 0, "staging": 1, "prod": 2}


def all_stacks() -> list[str]:
    stacks = []
    for backend in LIVE.rglob("backend.tf"):
        if ".terraform" in backend.parts:
            continue
        stack = rel(backend.parent)
        if stack not in EXCLUDED_STACKS:
            stacks.append(stack)
    # Lower environments first, so a sequential apply matrix reaches prod last.
    return sorted(stacks, key=lambda s: (ENV_ORDER.get(s.split("/")[1], 1), s))


def local_module_dirs(directory: Path, seen: set[str] | None = None) -> set[str]:
    """Every local module directory used by `directory`, transitively."""
    seen = set() if seen is None else seen
    for tf in directory.glob("*.tf"):
        for source in SOURCE_RE.findall(tf.read_text(encoding="utf-8")):
            module_dir = (directory / source.split("//")[0]).resolve()
            if not module_dir.is_dir():
                continue
            key = rel(module_dir)
            if key not in seen:
                seen.add(key)
                local_module_dirs(module_dir, seen)
    return seen


def changed_files(base: str) -> list[str]:
    out = subprocess.run(
        ["git", "diff", "--name-only", f"{base}...HEAD"],
        cwd=ROOT, check=True, capture_output=True, text=True,
    ).stdout
    return [line.strip() for line in out.splitlines() if line.strip()]


def is_under(path: str, directory: str) -> bool:
    return path == directory or path.startswith(directory + "/")


def affected(stacks: list[str], files: list[str]) -> list[str]:
    if any(f in GLOBAL_TRIGGERS for f in files):
        return stacks
    result = []
    for stack in stacks:
        watched = {stack} | local_module_dirs(ROOT / stack)
        if any(is_under(f, d) for f in files for d in watched):
            result.append(stack)
    return result


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("base", nargs="?", help="git ref to diff against (e.g. origin/main)")
    parser.add_argument("--all", action="store_true", help="list every stack")
    parser.add_argument("--env", help="only stacks of this environment (live/<env>/...)")
    args = parser.parse_args()

    stacks = all_stacks()
    if args.env:
        stacks = [s for s in stacks if s.split("/")[1] == args.env]

    if args.all:
        selected = stacks
    elif args.base:
        selected = affected(stacks, changed_files(args.base))
    else:
        parser.error("give a base ref or --all")

    matrix = [{"stack": s, "env": s.split("/")[1], "ENV": s.split("/")[1].upper()} for s in selected]
    print(json.dumps(matrix, separators=(",", ":")))
    return 0


if __name__ == "__main__":
    sys.exit(main())
