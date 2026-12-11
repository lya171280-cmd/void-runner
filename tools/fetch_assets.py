#!/usr/bin/env python3
"""
fetch_assets.py — re-download the CC0 Kenney source packs from GitHub.

WHY THIS EXISTS
---------------
The game ships a *curated* set (art/sprites, art/ui, art/digits, audio/sfx) that is
already committed, so cloning the repository is enough to build and play.
The full 3000-file Kenney library (`art/kenney/`, ~25 MB) is intentionally NOT
committed — it is only needed if you want to re-curate or browse every asset.

Source repository (public mirror of kenney.nl packs, CC0):
    https://github.com/shorepine/kenney      layout: 2d/<Pack>/…, ui/<Pack>/…

Usage
-----
    python3 tools/fetch_assets.py              # download the packs used by this game
    python3 tools/fetch_assets.py --curate     # …then rebuild the curated set

The audio packs that the game uses (Digital Audio / music jingles) are not in the
mirror above; they are committed under audio/kenney already.
"""
from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.dirname(HERE)
ART = os.path.join(PROJECT, "art", "kenney")

REPO = "shorepine/kenney"
BRANCH = "main"
API = f"https://api.github.com/repos/{REPO}/git/trees/{BRANCH}"

PACKS = [
    "2d/Space Shooter Remastered",
    "2d/Space Shooter Extension",
    "2d/Simple Space",
    "2d/Planets",
    "2d/Explosion Pack",
    "2d/Particle Pack",
    "2d/Smoke Particles",
    "ui/UI Pack - Sci-fi",
    "ui/UI Pack",
]


def slug(path: str) -> str:
    """`2d/Space Shooter Remastered` -> `Space_Shooter_Remastered` (matches curate.py)."""
    s = path.split("/", 1)[1]
    s = s.replace("UI Pack - Sci-fi", "UIPackSciFi").replace("UI Pack", "UIPack")
    for ch in " -()":
        s = s.replace(ch, "_")
    while "__" in s:
        s = s.replace("__", "_")
    return s.strip("_")


def fetch_tree() -> list[dict]:
    cache = os.path.join(HERE, ".kenney_tree.json")
    if os.path.exists(cache):
        with open(cache, encoding="utf-8") as fh:
            return json.load(fh)["tree"]
    print(f"· fetching file list from {REPO} …", flush=True)
    req = urllib.request.Request(API, headers={"User-Agent": "void-runner"})
    data = json.loads(urllib.request.urlopen(req, timeout=120).read())
    with open(cache, "w", encoding="utf-8") as fh:
        json.dump(data, fh)
    return data["tree"]


def build_jobs(tree: list[dict]) -> list[tuple[str, str, int]]:
    jobs = []
    for entry in tree:
        if entry["type"] != "blob":
            continue
        for pack in PACKS:
            if entry["path"].startswith(pack + "/"):
                rel = entry["path"][len(pack) + 1:]
                dest = os.path.join(ART, slug(pack), rel.replace(" ", "_"))
                jobs.append((entry["path"], dest, int(entry.get("size") or 0)))
                break
    return jobs


def download(job: tuple[str, str, int]):
    path, dest, size = job
    if os.path.exists(dest) and os.path.getsize(dest) == size:
        return None
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    url = f"https://raw.githubusercontent.com/{REPO}/{BRANCH}/" + urllib.parse.quote(path)
    err: str | None = None
    for _ in range(4):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "void-runner"})
            blob = urllib.request.urlopen(req, timeout=60).read()
            with open(dest, "wb") as fh:
                fh.write(blob)
            return None
        except Exception as exc:  # noqa: BLE001 - retry any network hiccup
            err = str(exc)
    return (path, err)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--curate", action="store_true", help="run tools/curate.py afterwards")
    args = ap.parse_args()

    tree = fetch_tree()
    jobs = build_jobs(tree)
    total = sum(j[2] for j in jobs) / 1e6
    print(f"· {len(jobs)} files, {total:.1f} MB → {ART}")

    ok, fails = 0, []
    with ThreadPoolExecutor(max_workers=24) as pool:
        for i, res in enumerate(pool.map(download, jobs), 1):
            if res:
                fails.append(res)
            else:
                ok += 1
            if i % 200 == 0:
                print(f"  {i}/{len(jobs)}", flush=True)

    # keep Godot from importing the raw library (it is a reference, not game content)
    gdignore = os.path.join(ART, ".gdignore")
    if not os.path.exists(gdignore):
        open(gdignore, "w", encoding="utf-8").close()

    print(f"✔ done — {ok} files fetched, {len(fails)} failed")
    for path, err in fails[:20]:
        print("  FAIL", path, err)

    if args.curate:
        script = os.path.join(HERE, "curate.py")
        print(f"· running {script}")
        subprocess.run([sys.executable, script], check=False)
    return 0 if not fails else 1


if __name__ == "__main__":
    raise SystemExit(main())
