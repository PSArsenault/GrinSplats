"""Build the Forever addon and publish its tested ZIP to CurseForge."""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import urllib.request
import uuid
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parent
PROJECT_ID = 1850720
ADDON = ROOT / "GrinHits"
TOC = "GrinHits.toc"
GAME_VERSION = "1.60.1"


def release_notes():
    changelog = (ROOT / "CHANGELOG.md").read_text(encoding="utf-8")
    return changelog.split("\n## ", 2)[1].split("\n", 1)[1].strip()


def build(ref):
    release_notes()  # Validate the upload notes before the package passes CI.
    toc = (ADDON / TOC).read_text(encoding="utf-8")
    base = re.search(r"^## Version: (\d+\.\d+\.\d+)$", toc, re.M)[1]
    if ref in ("alpha", "beta"):
        # Immutable across retries and the same for local and CI builds.
        serial = subprocess.check_output(
            ["git", "rev-list", "--count", "HEAD", "--", "GrinHits"], cwd=ROOT, text=True
        ).strip()
        version, channel = f"{base}-{ref}.{serial}", ref
    elif ref == "main" or ref == "v" + base:
        version, channel = base, "release"
    else:
        raise ValueError("Use main, alpha, beta, or the vX.Y.Z tag matching the TOC")

    scripts = [line for line in toc.splitlines() if line and not line.startswith("#")]
    files = [TOC, *scripts, "GrinPixelNumbersFine.ttf", "GrinPixelText.ttf"]
    files.extend(style + layer + ".tga" for style in ("Splat", "Classic", "Round", "Star", "Heal", "Spark", "Heart")
                 for layer in ("Fill", "MediumFill", "CritFill", "Border"))
    if any(name != Path(name).name for name in files) or set(files) != {p.name for p in ADDON.iterdir()}:
        raise ValueError("Unexpected or missing addon files. Review the package contents.")
    path = ROOT / "dist" / f"GrinSplats-{version}.zip"
    path.parent.mkdir(exist_ok=True)
    with ZipFile(path, "w") as archive:
        for name in sorted(files + ["LICENSE.txt"]):
            data = (ROOT / name if name == "LICENSE.txt" else ADDON / name).read_bytes()
            if name == TOC:
                data = toc.replace(f"## Version: {base}", f"## Version: {version}").encode()
            elif name.endswith((".lua", ".txt")):
                data = data.replace(b"\r\n", b"\n")
            if name.endswith((".toc", ".lua")) and any(s in data for s in (b"GrinHitsTraceDB", b"Diagnostics.lua", b"H.Trace")):
                raise ValueError("Development tracing found in the release")
            entry = ZipInfo(f"GrinHits/{name}", date_time=(2026, 1, 1, 0, 0, 0))
            entry.create_system = 3
            entry.external_attr = 0o100644 << 16
            archive.writestr(entry, data, compress_type=ZIP_DEFLATED, compresslevel=9)
    return path, version, channel


def upload(path, version, channel):
    notes = release_notes()
    commit = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    metadata = {"displayName": f"GrinSplats {version}", "releaseType": channel,
                "gameVersionNames": [GAME_VERSION], "changelogType": "markdown",
                "changelog": notes + f"\n\n[Full changelog](https://github.com/PSArsenault/GrinSplats/blob/{commit}/CHANGELOG.md)"}
    boundary = uuid.uuid4().hex
    header = (f'--{boundary}\r\nContent-Disposition: form-data; name="metadata"\r\n'
              f'Content-Type: application/json\r\n\r\n{json.dumps(metadata)}\r\n'
              f'--{boundary}\r\nContent-Disposition: form-data; name="file"; filename="{path.name}"\r\n'
              'Content-Type: application/zip\r\n\r\n').encode()
    request = urllib.request.Request(
        f"https://wow.curseforge.com/api/projects/{PROJECT_ID}/upload-file",
        data=header + path.read_bytes() + f"\r\n--{boundary}--\r\n".encode(),
        headers={"X-Api-Token": os.environ["CF_API_TOKEN"].strip(),
                 "Content-Type": f"multipart/form-data; boundary={boundary}"})
    with urllib.request.urlopen(request, timeout=120) as response:
        file_id = int(json.load(response)["id"])
    print(f"CurseForge file: https://www.curseforge.com/wow/addons/grinsplats/files/{file_id}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--ref", required=True)
    parser.add_argument("--upload", action="store_true")
    args = parser.parse_args()
    if args.upload and args.ref == "main":
        parser.error("The main branch validates only")
    if args.upload and args.ref.startswith("v"):
        subprocess.run(["git", "merge-base", "--is-ancestor", "HEAD", "origin/main"], cwd=ROOT, check=True)
    package, version, channel = build(args.ref)
    print(f"Built {package.name}")
    if args.upload:
        upload(package, version, channel)
