"""Checks the server setup before a start: python tools/check_setup.py

Reports resources that are listed but not on disk, dependencies that are not listed, duplicate
resource names, versions that are not three plain numbers, ledger settings that are too long, and leftover CHANGE-ME values. Needs only
Python 3.8+. Exits 1 when something would stop the server from working.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path(__file__).resolve().parent.parent
errors, warnings = [], []


def read_jsonc(path):
    """JSON with // comments. Strings are kept whole, so URLs survive."""
    text = path.read_text(encoding="utf-8")
    text = re.sub(r'("(?:\\.|[^"\\])*")|//[^\n]*', lambda m: m.group(1) or "", text)
    return json.loads(text)


def find_resources():
    """name -> manifest text, looking up to two category folders deep as the server does."""
    found = {}
    for depth in ("*", "*/*", "*/*/*"):
        for manifest in sorted((ROOT / "resources").glob(depth + "/open77.lua")):
            text = re.sub(r"--[^\n]*", "", manifest.read_text(encoding="utf-8"))
            match = re.search(r'^\s*resource\s+"([^"]+)"', text, re.M)
            name = match.group(1) if match else manifest.parent.name
            if name in found:
                errors.append(f"{name} is in resources/ twice; the server refuses both copies")
            found[name] = text
            version = re.search(r"""^\s*version\s+["']([^"']*)["']""", text, re.M)
            if version and not re.fullmatch(r"\d+\.\d+\.\d+", version.group(1)):
                errors.append(f'{name} has version "{version.group(1)}"; use three plain numbers, such as 1.0.1')
    return found


def dependencies(text):
    names = re.findall(r'\bdependency\s+"([^"]+)"', text)
    for block in re.findall(r"\bdependencies\s*\{([^}]*)\}", text):
        names += re.findall(r'"([^"]+)"', block)
    return [name.split()[0] for name in names]


def check(profile, resources, installed):
    config = read_jsonc(ROOT / profile)
    load = config["resources"]["load"]
    commands = config["startup"]["commands"]

    for name in sorted({n for n in load if load.count(n) > 1}):
        errors.append(f"{profile}: {name} is listed twice")

    missing = [name for name in load if name not in resources]
    if missing and installed:
        errors.append(f"{profile}: listed but not in resources/: {', '.join(missing)}")
    elif missing:
        warnings.append(f"{profile}: {len(missing)} platform resources come from the server download, "
                        "which is not unpacked here yet")

    for name in load:
        for dependency in dependencies(resources.get(name, "")):
            if dependency not in load:
                errors.append(f"{profile}: {name} needs {dependency}, which is not listed")

    # A resource that starts by itself also starts what it depends on.
    manual = {n for n in load if re.search(r"^\s*auto_start\s+false", resources.get(n, ""), re.M)}
    pulled_in = {d for n in load if n not in manual for d in dependencies(resources.get(n, ""))}
    for name in load:
        if name in manual - pulled_in and f"ensure {name}" not in commands:
            errors.append(f'{profile}: {name} does not start by itself; add "ensure {name}" to startup')

    for command in commands:
        match = re.match(r"tunable\.set (\S+) (\S+) (.*)", command)
        if match and len(match.group(3)) > 256:
            errors.append(f"{profile}: {match.group(1)} {match.group(2)} is over 256 characters")

    if profile == "server.jsonc" and "CHANGE-ME" in json.dumps(config):
        warnings.append("server.jsonc still has CHANGE-ME addresses; set them before going live")
    return load, commands


def main():
    resources = find_resources()
    installed = any((ROOT / name).exists() for name in ("Open77.Server", "Open77.Server.exe"))
    live, live_commands = check("server.jsonc", resources, installed)
    local, local_commands = check("server.local.jsonc", resources, installed)
    if [n for n in local if n != "rp_selftest"] != live or local_commands != live_commands:
        errors.append("server.jsonc and server.local.jsonc no longer start the same resources")

    for line in warnings:
        print("note:  " + line)
    for line in errors:
        print("ERROR: " + line)
    print("Setup check failed." if errors else "Setup check passed.")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
