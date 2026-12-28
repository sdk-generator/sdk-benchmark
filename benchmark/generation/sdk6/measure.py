#!/usr/bin/env python3
"""Measure the SDK Generator 6 CLI against the 25 pinned contracts on Linux."""

import argparse
import csv
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import statistics
import subprocess
import sys
import tempfile
from time import perf_counter

HERE = Path(__file__).resolve().parent
REFERENCE = HERE / 'results' / '2026-12-28'
sys.path.insert(0, str(HERE.parent / 'sdk5'))
from verify import digest  # Same LF-normalized input fingerprints as the previous suite.


def fingerprint(directory):
    return digest((file.relative_to(directory).as_posix(), file.read_bytes())
                  for file in directory.rglob('*') if file.is_file() and file.suffix != '.md')


def output_stats(package):
    checksum = hashlib.sha256()
    size = files = 0
    operations = []
    for file in sorted(package.rglob('*')):
        if not file.is_file():
            continue
        name = file.relative_to(package).as_posix()
        data = file.read_bytes()
        checksum.update(name.encode() + b'\0' + data)
        size += len(data)
        files += file.suffix == '.php'
        if name.startswith('src/Api/') and file.suffix == '.php':
            for method, path in re.findall(r"Methods::(\w+)\s*,\s*(?:uri:\s*)?'((?:[^'\\]|\\.)*)'", data.decode()):
                operations.append(method + ' ' + path.replace("\\'", "'").replace('\\\\', '\\'))
    if len(operations) != len(set(operations)):
        raise ValueError(f'Duplicate HTTP operation in {package.name}')
    routes = hashlib.sha256('\n'.join(sorted(operations)).encode()).hexdigest()
    return dict(operations=len(operations), php_files=files, bytes=size, sha256=checksum.hexdigest()), routes


def prepare(repos, external, manifest):
    source = repos / 'sdk-generator'
    meta = json.loads((REFERENCE / 'environment.json').read_text())
    for directory, expected in meta['normalized_source'].items():
        if fingerprint(source / directory) != expected:
            raise ValueError(f'Unexpected generator source in {directory}')
    for name in ('src', 'bin', 'vendor'):
        shutil.copytree(source / name, Path('generator') / name)
    for name in ('composer.json', 'VERSION'):
        shutil.copy2(source / name, 'generator')
    for sdk, entry in manifest.items():
        dest = Path('inputs') / sdk
        if entry['external']:
            src = external / sdk
            if entry['source'].startswith('api/'):
                shutil.copytree(src / 'api', dest / 'api')
            else:
                dest.mkdir(parents=True)
                shutil.copy2(src / entry['source'], dest)
        else:
            shutil.copytree(repos / sdk / 'contract', dest)
        if fingerprint(dest) != entry['contract_sha256']:
            raise ValueError(f'Contract fingerprint mismatch for {sdk}')
    return meta['cli']


def measure(sdk, entry, block, php):
    dest = (Path('packages') / f'{sdk}-{block}').resolve()
    spec = (Path('inputs') / sdk / entry['source']).resolve()
    cli = [*php, 'bin/generate-sdk.php', *entry['flags'], str(spec), str(dest), entry['namespace'], entry['package']]
    stats = Path('timing').resolve()
    with Path('cli.log').open('wb') as log:
        start = perf_counter()
        proc = subprocess.Popen(['/usr/bin/time', '-f', '%M', '-o', str(stats), *cli],
                                cwd='generator', stdout=log, stderr=subprocess.STDOUT)
        _, status, usage = os.wait4(proc.pid, 0)
        elapsed = perf_counter() - start
        proc.returncode = os.waitstatus_to_exitcode(status)
    if proc.returncode:
        raise RuntimeError(f'{sdk} failed with status {proc.returncode}. Run its CLI separately for diagnostics.')
    result, routes = output_stats(dest)
    if result['operations'] != entry['operations'] or routes != entry['routes_sha256']:
        raise ValueError(f'HTTP operation mismatch for {sdk}')
    req = json.loads((dest / 'composer.json').read_text())['require']
    if req.get('sdk-generator/sdk-runtime') != '^5.0':
        raise ValueError(f'Unexpected runtime dependency for {sdk}')
    shutil.rmtree(dest)
    return dict(sdk=sdk, block=block, elapsed_ms=round(elapsed * 1000, 3),
                cpu_ms=round((usage.ru_utime + usage.ru_stime) * 1000, 3),
                rss_kib=int(stats.read_text().splitlines()[-1]), **result)


def summarize(rows, manifest, repeats):
    blocks = range(1, repeats + 1)
    if len(rows) != len(manifest) * repeats:
        raise ValueError('Incomplete run')
    results = []
    for sdk, entry in manifest.items():
        samples = [r for r in rows if r['sdk'] == sdk]
        if sorted(r['block'] for r in samples) != list(blocks):
            raise ValueError(f'Missing or duplicate block for {sdk}')
        if len({r['sha256'] for r in samples}) != 1 or any(r['operations'] != entry['operations'] for r in samples):
            raise ValueError(f'Unexpected output for {sdk}')
        point = {k: samples[0][k] for k in ('sdk', 'operations', 'php_files', 'bytes')}
        for k in ('elapsed_ms', 'cpu_ms', 'rss_kib'):
            point[k] = statistics.median(r[k] for r in samples)
        results.append(point)

    def totals(key):
        return [sum(r[key] for r in rows if r['block'] == block) for block in blocks]

    elapsed = totals('elapsed_ms')
    total = {k: sum(r[k] for r in results) for k in ('operations', 'php_files', 'bytes')}
    total.update(packages=len(results), total_runs=len(rows), deterministic=len(results),
                 median_block_ms=round(statistics.median(elapsed), 3),
                 min_block_ms=round(min(elapsed), 3), max_block_ms=round(max(elapsed), 3),
                 median_block_cpu_ms=round(statistics.median(totals('cpu_ms')), 3),
                 max_process_rss_kib=max(r['rss_kib'] for r in rows))
    return results, total


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('repos', type=Path, help='Parent directory of sdk-generator and the SDKs')
    parser.add_argument('external', type=Path, help='Three prepared external contracts')
    parser.add_argument('output', type=Path, help='New directory for measurements')
    args = parser.parse_args()
    repos, external, output = (p.resolve() for p in (args.repos, args.external, args.output))
    manifest = json.loads((REFERENCE / 'contracts.json').read_text())
    repeats = 5
    output.mkdir()
    with tempfile.TemporaryDirectory() as work:
        previous = Path.cwd()
        try:
            os.chdir(work)
            Path('packages').mkdir()
            cli = prepare(repos, external, manifest)
            with (output / 'generation.jsonl').open('w', buffering=1) as stream:
                for block in range(1, repeats + 1):
                    for sdk in (manifest if block % 2 else reversed(manifest)):
                        print(json.dumps(measure(sdk, manifest[sdk], block, cli)), file=stream)
        finally:
            os.chdir(previous)
    rows = [json.loads(line) for line in (output / 'generation.jsonl').read_text().splitlines()]
    stats, total = summarize(rows, manifest, repeats)
    with (output / 'generation.csv').open('w', newline='') as stream:
        writer = csv.DictWriter(stream, fieldnames=stats[0], lineterminator='\n')
        writer.writeheader()
        writer.writerows(stats)
    (output / 'summary.json').write_text(json.dumps(total, indent=2) + '\n')
    print(json.dumps(total, indent=2))


if __name__ == '__main__':
    main()
