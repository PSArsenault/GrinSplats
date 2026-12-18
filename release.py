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
PUBLIC_SCRIPTS = (
    "Logic.lua", "Pain.lua", "PeriodicData.lua", "GroundData.lua", "Periodic.lua",
    "BlizzardText.lua", "Profiles.lua", "GrinHits.lua", "Settings.lua",
)
PUBLIC_SAVED_VARIABLES = (
    "## SavedVariables: GrinHitsDB",
    "## SavedVariablesPerCharacter: GrinHitsCharDB",
)
# Reserve trace and monitor in identifiers too, including the private databases,
# H.InitMonitor, H.ArmTraceOnCombat and any new H.Monitor* callbacks.
LOCAL_ONLY = re.compile(
    rb"Trace|Monitor|Diagnostics\.lua|GRINSPLATS_MON"
    rb"|LoggingCombat|advancedCombatLogging|/combatlog\b|\bC_Log\b"
    rb"|\b(?:ensureLogging|loggingState|loggingDungeon|logMarker)\b", re.I
)
BETA_ONLY = re.compile(rb"\bdebug\b|Support(?:Event|Command|Report|\.lua)|-- beta-only", re.I)
HOOK = b" -- beta-only"


def select_hooks(name, data, beta):
    """The shared Lua source has single-line opt-in hooks. Omit them entirely outside beta."""
    if name not in ("GrinHits.lua", "Periodic.lua"):
        if BETA_ONLY.search(data):
            raise ValueError(f"Unexpected support code in {name}")
        return data
    output = []
    for line in data.splitlines(keepends=True):
        if line.rstrip(b"\n").endswith(HOOK):
            if b"H.SupportEvent" not in line and b"H.SupportCommand" not in line:
                raise ValueError(f"Unexpected beta hook in {name}")
            if beta:
                output.append(line.rstrip(b"\n")[:-len(HOOK)] + b"\n")
        elif BETA_ONLY.search(line):
            raise ValueError(f"Unmarked beta support code in {name}")
        else:
            output.append(line)
    return b"".join(output)


def release_notes(channel):
    changelog = (ROOT / "CHANGELOG.md").read_text(encoding="utf-8")
    for section in changelog.split("\n## ")[1:]:
        notes = section.split("\n", 1)[1].strip()
        if channel != "beta" and "/grinsplats debug" in notes:
            continue
        return notes
    raise ValueError("Missing release notes for this channel")


def public_version(toc):
    lines = toc.splitlines()
    scripts = tuple(line for line in lines if line.strip() and not line.startswith("#"))
    if scripts != PUBLIC_SCRIPTS:
        raise ValueError("Unexpected public script list or load order in the TOC")
    saved = tuple(line for line in lines if re.match(r"^#+\s*SavedVariables", line, re.I))
    if saved != PUBLIC_SAVED_VARIABLES:
        raise ValueError("Unexpected SavedVariables declarations in the TOC")
    versions = [line for line in lines if re.match(r"^#+\s*Version\b", line, re.I)]
    match = len(versions) == 1 and re.fullmatch(r"## Version: (\d+\.\d+\.\d+)", versions[0])
    if not match:
        raise ValueError("Expected a single X.Y.Z version in the public TOC")
    return match[1]


def package_contents(toc, beta):
    """Validate the exact bytes to write before creating or replacing any ZIP."""
    files = [TOC, *PUBLIC_SCRIPTS, "GrinPixelNumbersFine.ttf", "GrinPixelText.ttf"]
    files.extend(style + layer + ".tga" for style in ("Splat", "Classic", "Round", "Star", "Heal", "Spark", "Heart")
                 for layer in ("Fill", "MediumFill", "CritFill", "Border"))
    if set(files) != {p.name for p in ADDON.iterdir()}:
        raise ValueError("Unexpected or missing addon files. Review the package contents.")
    contents = {}
    for name in sorted(files + ["LICENSE.txt"]):
        source = ROOT / name if name == "LICENSE.txt" else ADDON / name
        if source.is_symlink() or not source.is_file():
            raise ValueError(f"Expected a regular file for {name}")
        data = toc.encode() if name == TOC else source.read_bytes()
        if name.endswith((".toc", ".lua", ".txt")):
            data = data.replace(b"\r\n", b"\n")
        if LOCAL_ONLY.search(data):
            raise ValueError(f"Local diagnostics or combat logging found in {name}")
        contents[name] = select_hooks(name, data, beta)
    if beta:
        source = ROOT / "beta" / "Support.lua"
        if source.is_symlink() or not source.is_file():
            raise ValueError("Missing beta Support.lua")
        data = source.read_bytes().replace(b"\r\n", b"\n")
        if LOCAL_ONLY.search(data) or b"RegisterEvent" in data or b"RegisterUnitEvent" in data:
            raise ValueError("Automatic logging or monitoring in beta Support.lua")
        contents["Support.lua"] = data
        contents[TOC] = contents[TOC].replace(b"\nGrinHits.lua", b"\nSupport.lua\nGrinHits.lua")
        if b"H.SupportCommand(arg)" not in contents["GrinHits.lua"] or b"Support.lua" not in contents[TOC]:
            raise ValueError("Beta support is not connected to the slash command")
    elif any(BETA_ONLY.search(data) for data in contents.values()):
        raise ValueError("Beta support leaked into a non-beta package")
    return contents


def build(ref):
    release_notes(ref)  # Validate the upload notes before the package passes CI.
    toc = (ADDON / TOC).read_text(encoding="utf-8")
    base = public_version(toc)
    if ref in ("alpha", "beta"):
        # Immutable across retries and the same for local and CI builds.
        serial = subprocess.check_output(
            ["git", "rev-list", "--count", "HEAD", "--", "GrinHits", "beta/Support.lua"], cwd=ROOT, text=True
        ).strip()
        version, channel = f"{base}-{ref}.{serial}", ref
    elif ref == "main" or ref == "v" + base:
        version, channel = base, "release"
    else:
        raise ValueError("Use main, alpha, beta, or the vX.Y.Z tag matching the TOC")

    contents = package_contents(toc.replace(f"## Version: {base}", f"## Version: {version}"), channel == "beta")
    path = ROOT / "dist" / f"GrinSplats-{version}.zip"
    path.parent.mkdir(exist_ok=True)
    with ZipFile(path, "w") as archive:
        for name, data in contents.items():
            entry = ZipInfo(f"GrinHits/{name}", date_time=(2026, 1, 1, 0, 0, 0))
            entry.create_system = 3
            entry.external_attr = 0o100644 << 16
            archive.writestr(entry, data, compress_type=ZIP_DEFLATED, compresslevel=9)
    return path, version, channel


def upload(path, version, channel):
    notes = release_notes(channel)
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
