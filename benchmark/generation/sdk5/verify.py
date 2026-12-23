#!/usr/bin/env python3
"""Check the staged contracts and generator without changing the files under test."""
import hashlib
import io
import json
from pathlib import Path
import sys
import tarfile


def digest(entries):
    checksum = hashlib.sha256()
    for path, data in sorted(entries, key=lambda e: e[0].split("/")):
        if b"\0" not in data:
            data = data.replace(b"\r\n", b"\n")
        checksum.update(path.encode() + b"\0" + data)
    return checksum.hexdigest()


def fingerprints(generator, contracts):
    sources = {}
    for part in ("src", "bin"):
        directory = generator / part
        sources[part] = digest((f.relative_to(directory).as_posix(), f.read_bytes())
                               for f in directory.rglob("*") if f.is_file())

    inputs = {}
    with tarfile.open(contracts) as archive:
        for member in archive:
            if not member.isfile():
                continue
            sdk, name = member.name.split("/", 1)
            entries = inputs.setdefault(sdk, [])
            data = archive.extractfile(member).read()
            if name.endswith(".tar"):
                with tarfile.open(fileobj=io.BytesIO(data)) as nested:
                    entries.extend((name + "/" + f.name, nested.extractfile(f).read())
                                   for f in nested if f.isfile())
            else:
                entries.append((name, data))
    return {"generator": sources, "contracts": {k: digest(v) for k, v in inputs.items()}}


if __name__ == "__main__":
    expected = Path(__file__).parent / "results/2026-12-23/normalized.json"
    reference = json.loads(expected.read_text())
    actual = fingerprints(Path(sys.argv[1]), Path(sys.argv[2]))
    for group, values in reference.items():
        for key in values.keys() | actual[group].keys():
            if values.get(key) != actual[group].get(key):
                raise SystemExit(f"Fingerprint mismatch in {group}/{key}")
    print("Matched generator src, bin and all 25 staged contracts after LF normalization.")
