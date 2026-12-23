#!/usr/bin/env python3
"""Stage contracts and index the published method/path pairs without running any SDK."""
import hashlib, json, re, subprocess, sys, tarfile
from pathlib import Path

repos = Path(sys.argv[1]).resolve()
lab = Path(sys.argv[2]).resolve()
out = lab / "out"
out.mkdir(parents=True, exist_ok=True)
manifest = {}
with tarfile.open(lab / "local.tar", "w") as archive:
    for sdk in sorted(repos.glob("*-sdk")):
        resources = sdk / "src/Resources"
        if not resources.is_dir():
            continue
        name = sdk.name
        contract = sdk / "contract"
        composer = json.loads((sdk / "composer.json").read_text(encoding="utf-8"))
        namespace, = [k.rstrip("\\") for k, v in composer["autoload"]["psr-4"].items() if v.rstrip("/") == "src"]
        flags = {"casafari-sdk": ["--validate-formats"], "commercetools-sdk": ["--skip-unsupported"]}.get(name, [])
        external = lab / "contracts" / name
        extra = {}
        if external.is_dir():
            extra["external"] = (external/"ok").read_text().strip()
            extra["source_archive_sha256"] = hashlib.sha256((lab / (name+".tar.gz")).read_bytes()).hexdigest()
            contract = external
        elif (contract / "SOURCE.md").exists() and name in ("commercetools-sdk","mollie-sdk","rick-and-morty-sdk"):
            raise SystemExit("Run setup.sh before building the inventory.")
        source, = [f for f in contract.iterdir() if f.suffix in (".yaml",".yml",".har",".json",".raml",".tar")]
        checksum = hashlib.sha256()
        for f in sorted(contract.rglob("*")):
            if f.is_file() and f.suffix not in (".md",) and f.name != "ok":
                rel = f.relative_to(contract).as_posix()
                checksum.update((rel+"\n").encode())
                checksum.update(f.read_bytes())
                archive.add(f, f"{name}/{rel}")
        operations = []
        for f in sorted(resources.rglob("*.php")):
            code = f.read_text(encoding="utf-8")
            for method, path in re.findall(r"'method' => '([^']+)',\s+'path' => '([^']+)'", code):
                operations.append(method + " " + path)
        assert operations and len(set(operations)) == len(operations), name
        manifest[name] = dict(namespace=namespace, package=composer["name"], flags=flags,
            source=source.name, inputs_sha256=checksum.hexdigest(), operations=sorted(operations),
            commit=subprocess.check_output(["git","-C",str(sdk),"rev-parse","HEAD"], text=True).strip(),**extra)
(out/"inventory.json").write_text(json.dumps(manifest,indent=2)+"\n")
print("SDKs",len(manifest),"operations",sum(len(s["operations"]) for s in manifest.values()))
