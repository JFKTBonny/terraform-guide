#!/usr/bin/env python3
"""Replace this repo's placeholders with your own values.

Placeholders: account 123456789012, namespace 'acme', region eu-south-1, repo 'acme/infra'.

Usage:
  scripts/configure.py --account 210987654321 --namespace myorg --region eu-west-1 --repo myorg/infra
  scripts/configure.py ... --dry-run        # show what would change
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TARGETS = ["live", "modules/s3-bucket/examples", ".github"]
SUFFIXES = {".tf", ".tfvars", ".example", ".yml", ".yaml", ".md", ".tfbackend"}


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--account", required=True)
    p.add_argument("--namespace", required=True)
    p.add_argument("--region", required=True)
    p.add_argument("--repo", required=True, help="owner/name")
    p.add_argument("--dry-run", action="store_true")
    a = p.parse_args()

    if not re.fullmatch(r"\d{12}", a.account):
        p.error("--account must be 12 digits")
    if not re.fullmatch(r"[a-z][a-z0-9]{1,7}", a.namespace):
        p.error("--namespace must be 2-8 lowercase letters/digits")
    if not re.fullmatch(r"[A-Za-z0-9-]+/[A-Za-z0-9._-]+", a.repo):
        p.error("--repo must be owner/name")

    owner = a.repo.split("/")[0]
    replacements = [
        ("123456789012", a.account),
        ("eu-south-1", a.region),
        ("acme/infra", a.repo),
        ("github.com/acme/", f"github.com/{owner}/"),
        ('namespace   = "acme"', f'namespace   = "{a.namespace}"'),
        ('namespace         = "acme"', f'namespace         = "{a.namespace}"'),
        ('default     = "acme"', f'default     = "{a.namespace}"'),
        ('"acme-tfstate-', f'"{a.namespace}-tfstate-'),
    ]

    changed = 0
    for target in TARGETS:
        for path in (ROOT / target).rglob("*"):
            if not path.is_file() or path.suffix not in SUFFIXES or ".terraform" in path.parts:
                continue
            text = path.read_text(encoding="utf-8")
            new = text
            for old, value in replacements:
                new = new.replace(old, value)
            if new != text:
                changed += 1
                print(("would update " if a.dry_run else "updated ") + path.relative_to(ROOT).as_posix())
                if not a.dry_run:
                    path.write_text(new, encoding="utf-8")

    print(f"{changed} file(s) {'would change' if a.dry_run else 'changed'}.")
    print("Next: review with `git diff`, then follow live/bootstrap/README.md.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
