# SDK Generator 5 comparison

This suite compares the same contracts on SDK Generator 4.0.0 and a local checkout targeting SDK Runtime 4.0.0. It uses 25 generated PHP SDKs and leaves the hand-written Redsys package out. All output goes to a new lab directory. Contract files and downloads stay outside version control.

[View the report and raw data from 23 December 2026](results/2026-12-23/REPORT.md).

## Requirements

The baseline comes from the generator tag `v4.0.0` at commit `ef11bce32655497d3b58dd112eb067de2f962f0d`. The candidate uses the local SDK Generator 5 checkout directly. The runner records hashes of its source and CLI directories in [run.json](results/2026-12-23/candidate/run.json). Select that source revision before running setup. To use the release once available, check out `v5.0.0` and compare the hashes before treating it as the same build.

The original [raw hashes](results/2026-12-23/candidate/run.json) describe the Windows checkout used for measurement. To compare a Linux checkout, run the verification command below. It checks [normalized hashes](results/2026-12-23/normalized.json) for the generator and all 25 staged contracts. The SHA-256 values for the generator after LF normalization are

| Directory | SHA-256 |
| --- | --- |
| `src` | `1c1b23cf6be6f6772a5df27345bf14298b4b699a4c5783544470b6a67b20fb71` |
| `bin` | `bf2fbe20ef51266355678bed0d8b935644663ef509641c16ff0824a029a22bbe` |

Verification sorts relative path components and hashes each UTF-8 path, a NUL byte and the file content. It folds CRLF into LF in text files and reads the nested commercetools tar by member to exclude archive metadata. The CLI still reads the original files. The check leaves the downloaded archives and byte-for-byte regeneration checks intact.

Use a Linux container with PHP CLI 8.5, OPcache, curl, intl, SimpleXML, mbstring, Composer 2.2+, Python 3.10+, GNU time, git, Bash, curl and tar. Give Docker enough memory for a PHP limit of 2 GiB and select two available CPUs. The recorded run used PHP 8.5.13 on an Intel Core Ultra 9 275HX. Build or select a suitable local image before running the commands. Only preparation needs network access.

For the separate [OpenAPI Generator comparison](../../../README.md#generator-comparison), install Java 17 and use the same generator source. Make sure shell scripts have LF line endings inside Linux.

The parent checkout directory contains a folder per SDK, plus `sdk-generator` and `sdk-benchmark`. Use the SDK revisions listed in [inputs.json](results/2026-12-23/inputs.json). Their generated resource files supply the independent inventory of HTTP verbs and paths. Keep the candidate checkout unchanged throughout the run.

## Reproduce

Run these commands in Bash from the parent checkout directory. Set `IMAGE` to your own PHP image. The benchmark mounts repositories read-only and writes its results in `$LAB`.

```bash
set -euo pipefail
export IMAGE=sdk-check-php85-intl:local
ROOT=$PWD
LAB=$(mktemp -d)
cp sdk-benchmark/benchmark/generation/sdk5/*.{sh,py,php} "$LAB/"
git -C sdk-generator archive --format=tar --output="$LAB/v4.tar" v4.0.0
mounts=(--rm -v "$ROOT:/repos:ro" -v "$LAB:/m")
docker run "${mounts[@]}" -v "$LAB/v4.tar:/baseline.tar:ro" "$IMAGE" bash /m/setup.sh
python3 "$LAB/inventory.py" "$ROOT" "$LAB"
python3 sdk-benchmark/benchmark/generation/sdk5/verify.py "$ROOT/sdk-generator" "$LAB/local.tar"
bench=(docker run "${mounts[@]}" --network none --cpuset-cpus=10,11 "$IMAGE")
"${bench[@]}" bash /m/prepare.sh base --version v4
"${bench[@]}" bash /m/prepare.sh all candidate paired
python3 "$LAB/report.py" "$LAB/out" base candidate paired
```

Select a new output label for each run. Use `matrix LABEL` or `pairedRun LABEL` in place of `all candidate paired` to run a single phase. To retest a single package, run `"${bench[@]}" bash /m/prepare.sh trial --only stripe-sdk --repeat 2`. Inspect the logs and fingerprints under `$LAB/out/trial`. Rebuild its production dependencies after changing the candidate manifest. Keep the locks, raw JSONL samples and run metadata with any published measurements.

## What is verified

- The manifest records SDK commits, contract digests, package names, namespaces and operation inventory. The three external contracts use the revisions pinned in their SDKs. Setup checks the SHA-256 of each archive before extracting any files. Mollie runs its local preparation script and commercetools applies its documented patch. Contracts are never fetched in the timed interval.
- The full comparison runs the original CLI once and the candidate twice. A failed generation, lost or duplicate operation, failed PSR-4 load, unresolved type, invalid attribute or difference between successive package hashes fails the run. The report checks for the five additional commercetools POST operations.
- Integration checks use fixed responses via local transports. They exercise login and nested locations in Casafari, binary payloads for three image media types, an encoded commercetools form, session scopes and nested Stripe keys. The checks do not call production providers. Method/path coverage alone cannot establish that every operation is correct.
- Timed generation includes the full CLI, including PHP-CS-Fixer in the older release. It excludes dependency installation, smoke tests, output inspection and cleanup. Use the paired 6-block results for Frankfurter, Casafari and eLife when comparing generation times. Treat the full-corpus timings as exploratory. GNU time provides CPU and peak RSS. File size is based on generated package bytes before installing dependencies.
- For Frankfurter, the harness loads independent production installs for each runtime and compares equivalent GET requests, typed results and account isolation without external HTTP. Cold begins with autoload in a fresh PHP request and includes one call per configured account. Warm measures each call during a 128-call batch after 8 warm-ups. Each OPcache setting uses 8 PHP worker processes and 6 balanced blocks per worker. The bytecode cache is primed when enabled. JIT stays disabled. Client CPU uses getrusage. Peak memory is the increase in PHP allocator use, measured over the phase. Shared OPcache, OS and native allocations are excluded.
- See `$LAB/out/generation.csv` for the 25 comparisons, and `paired.csv` and `calls.csv` for medians, quartiles and matched changes.
