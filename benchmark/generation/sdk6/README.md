# SDK Generator 6 generation benchmark

[Results from 28 December 2026](results/2026-12-28/REPORT.md) · [Raw samples](results/2026-12-28/generation.jsonl) · [SDK list and fingerprints](results/2026-12-28/contracts.json)

This suite measures how long [SDK Generator 6.0.0](https://github.com/sdk-generator/sdk-generator/tree/v6.0.0) takes to turn 25 contracts into PHP packages. Each of five passes runs one PHP CLI process per contract. It checks the generated route inventory, the runtime constraint and the complete output hash after generation. No API credentials or service calls are involved.

## Prepare the checkouts

Use a parent directory containing `sdk-benchmark`, `sdk-generator` and the [25 SDK checkouts](https://github.com/sdk-generator/sdk-generator/blob/v6.0.0/docs/CAPABILITIES.md#contracts-used-for-the-25-package-comparison). Select `v6.0.0` for the generator. Each entry in [contracts.json](results/2026-12-28/contracts.json) lists the SDK tag for its contract, the package name, the namespace and generation options. The hand-written Redsys SDK is outside this suite.

Install the generator dependencies with Composer before measuring. The recorded checkout included development dependencies. The [environment](results/2026-12-28/environment.json) records the production dependency versions. Composer may resolve different versions on a later installation.

The runner reads 22 inputs from the SDKs’ `contract` directories. Prepare the other three outside Git using the [generator’s verification layout](https://github.com/sdk-generator/sdk-generator/blob/v6.0.0/docs/CAPABILITIES.md#verify-the-local-sdks). The paths below start in the external directory.

| Entry point | Source and preparation |
| --- | --- |
| `commercetools-sdk/api/api.raml` | [Pinned RAML tree](https://github.com/sdk-generator/commercetools-sdk/blob/v0.6.0/contract/SOURCE.md) with the SDK’s category scope patch applied. Copy the full `api` directory. |
| `mollie-sdk/mollie.json` | [Pinned Postman collection](https://github.com/sdk-generator/mollie-sdk/blob/v0.5.0/contract/SOURCE.md) processed with the SDK’s `contract/prepare.php`. |
| `rick-and-morty-sdk/rick.postman_collection.json` | [Pinned Postman collection](https://github.com/sdk-generator/rick-and-morty-sdk/blob/v0.5.0/contract/SOURCE.md), unchanged. |

## Run offline

Use a Linux image with PHP CLI 8.5, intl, tokenizer, curl, the generator's other PHP requirements, Python 3.10+ and GNU time at `/usr/bin/time`. Allow a PHP memory limit of 2 GiB and enough temporary disk space for the dependencies, contracts and generated packages. Select two CPU IDs available on your machine. Run the following in Bash from the parent directory. Set `IMAGE` to the prepared Docker image and `EXTERNAL` to the absolute path of the three prepared contracts.

~~~bash
set -euo pipefail
composer install --working-dir=sdk-generator --no-interaction --prefer-dist
out=$(mktemp -d)
docker run --rm --network none --cpuset-cpus=10,11 \
  -v "$PWD:/repos:ro" -v "$EXTERNAL:/external:ro" -v "$out:/output" \
  "$IMAGE" python3 -B /repos/sdk-benchmark/benchmark/generation/sdk6/measure.py \
  /repos /external /output/run
cat "$out/run/summary.json"
~~~

The [runner](measure.py) stages the generator, its installed dependencies and the inputs on container storage. It reuses the [LF-normalized fingerprint function](../sdk5/verify.py). It sorts relative file paths by component, then hashes each UTF-8 path, a NUL and the file bytes. Text uses LF for this check only. Markdown files are excluded. Both the generator source and the contracts must match the pinned fingerprints before timing begins.

The [route fingerprints](results/2026-12-28/contracts.json) come from the previously verified generated packages. Each is the SHA-256 of sorted `METHOD /path` strings joined by LF without a trailing newline. The runner rejects missing, additional and duplicate operations. The two special CLI options are `--validate-formats` for Casafari and `--skip-unsupported` for commercetools. All 834 expected commercetools operations must still be present.

Each run produces `generation.jsonl`, `generation.csv` and `summary.json` in a new directory. The raw output hash uses actual file bytes including line endings, so it can differ between machines. Within one run, all five passes must produce identical bytes per package. Compare the [recorded environment](results/2026-12-28/environment.json) before interpreting timing differences.
