#!/usr/bin/env python3
"""Check every relative Markdown link in the repo: the target file exists and, for
links with a #fragment into a .md file, that heading exists (GitHub anchor rules).

Usage: python3 scripts/check-links.py   (exit 1 if anything is broken)
"""
import glob
import os
import re
import sys

LINK = re.compile(r"\]\(([^)\s]*)\)")
HEADING = re.compile(r"^#{1,6} (.*)")


def slug(heading: str) -> str:
    # GitHub: lowercase, drop punctuation except '-' and '_', spaces become '-'.
    return re.sub(r"[^\w\- ]", "", heading.strip().lower()).replace(" ", "-")


def anchors(path: str, cache: dict) -> set:
    if path not in cache:
        found, seen, in_code = set(), {}, False
        with open(path, encoding="utf-8") as fh:
            for line in fh:
                if line.startswith("```"):
                    in_code = not in_code
                    continue
                m = None if in_code else HEADING.match(line)
                if m:
                    s = slug(m.group(1))
                    n = seen.get(s, 0)
                    seen[s] = n + 1
                    found.add(s if n == 0 else f"{s}-{n}")
        cache[path] = found
    return cache[path]


def main() -> int:
    cache, problems = {}, []
    for md in sorted(glob.glob("**/*.md", recursive=True)):
        if "/.terraform/" in md or md.startswith(".terraform/"):
            continue
        with open(md, encoding="utf-8") as fh:
            text = fh.read()
        for m in LINK.finditer(text):
            link = m.group(1)
            if not link or link.startswith(("http://", "https://", "mailto:")):
                continue
            path, _, frag = link.partition("#")
            target = os.path.normpath(os.path.join(os.path.dirname(md), path)) if path else md
            if not os.path.exists(target):
                problems.append(f"{md}: missing target {link}")
            elif frag and target.endswith(".md") and frag not in anchors(target, cache):
                problems.append(f"{md}: missing anchor {link}")
    for p in problems:
        print(p, file=sys.stderr)
    print(f"links: {len(problems)} problem(s)")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
