#!/usr/bin/env python3
"""Zips every package under examples/ and writes a catalogue the hub can browse.

    python3 tools/pack.py            # into dist/
    python3 tools/pack.py --out site

dist/index.json lists each package with its version, size and SHA-256, and a link to its zip
relative to index.json, so the folder can be served from anywhere (GitHub Pages does it here,
see .github/workflows/packages.yml). On the hub: Functions or Watch face, then Browse, and the
address of index.json.

The zips are the same byte for byte each time the files are, so their checksums only change
when a package does.
"""

import argparse
import hashlib
import html
import json
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FILES = ("manifest.json", "main.lua", "page.html")  # all a package can have; anything else is left out
LIMITS = {"manifest.json": 4 * 1024, "main.lua": 64 * 1024, "page.html": 128 * 1024}
MAX_ZIP = 256 * 1024
API = 1


def fail(folder, why):
    sys.exit(f"{folder.relative_to(ROOT)}: {why}")


def read_manifest(folder):
    try:
        manifest = json.loads((folder / "manifest.json").read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        fail(folder, f"manifest.json cannot be read: {e}")
    if manifest.get("api") != API:
        fail(folder, f"api must be {API}")
    pid = manifest.get("id", "")
    if not (0 < len(pid) <= 24) or any(c not in "abcdefghijklmnopqrstuvwxyz0123456789-_" for c in pid):
        fail(folder, "its id may only have small letters, digits, - and _")
    if not (0 < len(manifest.get("name", "")) <= 24):
        fail(folder, "its name is missing or too long")
    if manifest.get("kind", "function") not in ("function", "face"):
        fail(folder, "kind must be function or face")
    if not (folder / "main.lua").is_file():
        fail(folder, "it has no main.lua")
    return manifest


def pack(folder, out):
    """Writes the zip and gives its bytes."""
    path = out / "packages" / f"{folder.name}.zip"
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for name in FILES:
            source = folder / name
            if not source.is_file():
                continue
            data = source.read_bytes()
            if len(data) > LIMITS[name]:
                fail(folder, f"{name} is larger than {LIMITS[name] // 1024} KB")
            info = zipfile.ZipInfo(name, date_time=(2020, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o644 << 16
            z.writestr(info, data)
    data = path.read_bytes()
    if len(data) > MAX_ZIP:
        fail(folder, f"the zip is larger than {MAX_ZIP // 1024} KB")
    return data


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", default="dist", help="the folder to write, relative to the repo (default dist)")
    parser.add_argument("--source", default="examples", help="where the packages are (default examples)")
    args = parser.parse_args()
    out = ROOT / args.out
    (out / "packages").mkdir(parents=True, exist_ok=True)
    for old in (out / "packages").glob("*.zip"):
        old.unlink()

    packages, seen = [], {}
    for manifest_path in sorted((ROOT / args.source).rglob("manifest.json")):
        folder = manifest_path.parent
        manifest = read_manifest(folder)
        pid = manifest["id"]
        if folder.name != pid:
            fail(folder, f"the folder must be named after its id, {pid}")
        if pid in seen:
            fail(folder, f"{seen[pid]} has the same id")
        seen[pid] = folder.relative_to(ROOT)
        data = pack(folder, out)
        packages.append({
            "id": pid,
            "name": manifest["name"],
            "version": str(manifest.get("version", "")),
            "kind": manifest.get("kind", "function"),
            "uses": manifest.get("uses", []),
            "sites": manifest.get("sites", []),
            "url": f"packages/{pid}.zip",
            "size": len(data),
            "sha256": hashlib.sha256(data).hexdigest(),
        })
        print(f"  {pid:<12} {manifest.get('version', ''):<6} {len(data):>7} bytes")

    index = {"api": API, "packages": packages}
    (out / "index.json").write_text(json.dumps(index, indent=1) + "\n", encoding="utf-8")

    # A page for people who open the address in a browser.
    rows = "".join(
        f"<tr><td>{html.escape(p['name'])}</td><td>{html.escape(p['version'])}</td><td>{p['kind']}</td>"
        f"<td><a href=\"{p['url']}\">{p['id']}.zip</a></td></tr>"
        for p in packages
    )
    (out / "index.html").write_text(
        "<!DOCTYPE html><meta charset=utf-8><title>Packages</title>"
        "<style>body{font:16px system-ui;margin:2em}td{padding:4px 14px 4px 0}</style>"
        "<h1>Packages</h1><p>On the hub: Functions or Watch face, then <b>Browse</b>, and the address of "
        "<a href=index.json>index.json</a>.</p><table>" + rows + "</table>\n",
        encoding="utf-8",
    )
    shown = out.relative_to(ROOT) if out.is_relative_to(ROOT) else out
    print(f"{len(packages)} packages in {shown}/")


if __name__ == "__main__":
    main()
