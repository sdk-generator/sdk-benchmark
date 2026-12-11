# PokeAPI list startup in PHP-FPM, 2026-12-11

One request creates a client, builds the query, and makes its first call against the captured PokeAPI list fixture. The same mock serves both SDK builds. This measures the first SDK call in a PHP-FPM request, with OPcache off or with its shared memory cache warmed.

## Results

| FPM OPcache mode | Published baseline | Release build | Release change | 95% paired interval |
| --- | ---: | ---: | ---: | ---: |
| Off | 2,889.109 µs | 2,845.766 µs | −1.500% | −1.835% to −1.167% |
| Shared memory, warmed | 152.275 µs | 154.356 µs | +1.367% | +0.769% to +1.683% |

The warmed release build took about one eighteenth of its median time with OPcache off in this run. The two mode medians are descriptive. The intervals compare the two SDK builds within each mode.

The pooled difference with shared OPcache was **+2.081 µs**. The two series changed by +2.357% and +0.441%. The second series interval spans −0.183% to +0.963%. The CPU medians changed from 154 to 156 µs with shared OPcache and from 2,889 to 2,847 µs with OPcache off. [Off summary](off-summary.json) · [Shared-memory summary](shared-summary.json) · [Cache checks](cache-verification.json)

## Workload and controls

- Docker ran PHP 8.4.28 FPM on an Intel Core Ultra 9 275HX, pinned to logical CPU 6 with networking disabled. The FastCGI client used a private Unix socket. The [Dockerfile](../../pokeapi-list-fpm/Dockerfile) pins the PHP base image. The installed FastCGI client was Debian `libfcgi-bin` 2.4.5-0.1.
- Each mode used a new FPM master, two fixed workers and no worker recycling. Each worker served both variants. Each variant completed 12 untimed requests per mode. Variants alternated within each pair, and the second series reversed the initial variant and mode order. There were 162 pairs per mode and series, with 10,000 paired block resamples stratified by series.
- JIT, preloading and the file cache were disabled. Shared-cache preflights found all 76 SDK and dependency files for each variant in shared memory. The timed requests used a median of 77 opcode-cache hits per request with zero misses, cache-full events or pending restarts.
- The measured interval is the SDK setup, query construction and first call in the [existing probe](../../pokeapi-list-cold/cold.php). PHP request setup, Composer bootstrap, mock construction, FastCGI overhead and verification of the full response happen outside that interval.
- Every sample produced the same request and full response hash, including all 20 items. It matches the earlier [CLI release experiment](../2026-12-11-release-build/REPORT.md), which used fresh PHP CLI processes and a separate file-cache mode.

Raw samples and preflight evidence are in [series 1](series-1/) and [series 2](series-2/). [Source fingerprints](source-fingerprints.txt) records the generated trees, Composer locks and installed dependency checks.

## Inputs

| Build | SDK Generator | SDK Runtime | TypedArray |
| --- | --- | --- | --- |
| Published baseline | [3.0.0 · 98a04cb](https://github.com/sdk-generator/sdk-generator/commit/98a04cbaccd83407625f715be877107a7d67782b) | [2.1.0 · 09ff7a7](https://github.com/sdk-generator/sdk-runtime/commit/09ff7a79cb0a816486b2d10726e3d147ef3f6655) | [1.4.1 · 8cb2a07](https://github.com/sdk-generator/typed-array/commit/8cb2a07af58039b5a23aac4fdf9cf22280ac9f91) |
| Release build | [4.0.0 · ef11bce](https://github.com/sdk-generator/sdk-generator/commit/ef11bce32655497d3b58dd112eb067de2f962f0d) | [3.0.0 · 3a0770b](https://github.com/sdk-generator/sdk-runtime/commit/3a0770bb2f00aaeccd981182bdd05eda4c5dec74) | [1.5.0 · 60aae1d](https://github.com/sdk-generator/typed-array/commit/60aae1d926e2877889e44c8adcfd8b3372413868) |

Both SDKs were rebuilt from the same [contract](../2026-12-11/fixtures/pokeapi/openapi.yml) using the published generators. The full generated source and manifests matched the SDKs timed here. The other 12 production packages match by version and reference. The archived release build had installed the runtime from a checkout with CRLF line endings. This run uses the published Composer distribution, and every installed runtime and typed-array source file matches its release tag byte for byte.

## Reproduce

Build the existing Composer-enabled PHP 8.4.28 CLI image for preparation and the pinned FPM image for timing. Run from the repository root in Bash.

```sh
probe=benchmark/commercial/pokeapi-list-fpm
report=benchmark/commercial/results/2026-12-11-pokeapi-list-fpm
docker build --platform linux/amd64 -t sdk-pokeapi-fpm:8.4.28 "$probe"
docker build -t sdk-stripe-release-replay:8.4.28 benchmark/inputs/stripe-release
docker volume create sdk-pokeapi-fpm-inputs

docker run --rm -i \
  --mount "type=bind,source=$PWD,target=/benchmark,readonly" \
  --mount type=volume,source=sdk-pokeapi-fpm-inputs,target=/release \
  --entrypoint bash sdk-stripe-release-replay:8.4.28 -s <<'PREPARE'
set -eu
export COMPOSER_ALLOW_SUPERUSER=1 COMPOSER_HOME=/tmp/composer-home COMPOSER_CACHE_DIR=/tmp/composer-cache
root=/release/final-bench
results=/benchmark/benchmark/commercial/results
spec=$results/2026-12-11/fixtures/pokeapi/openapi.yml
mkdir "$root" /tmp/gen-3 /tmp/gen-4
composer require --working-dir=/tmp/gen-3 sdk-generator/sdk-generator:3.0.0 --update-no-dev --prefer-dist --no-interaction
composer require --working-dir=/tmp/gen-4 sdk-generator/sdk-generator:4.0.0 --update-no-dev --prefer-dist --no-interaction
php /tmp/gen-3/vendor/bin/generate-sdk.php --skip-unsupported "$spec" "$root/released" PokeApiSDK bench/pokeapi
php /tmp/gen-4/vendor/bin/generate-sdk.php "$spec" "$root/release-build" PokeApiSDK sdk-generator/pokeapi-benchmark
composer require --working-dir="$root/released" sdk-generator/sdk-runtime:2.1.0 sdk-generator/typed-array:1.4.1 --no-update --no-interaction
composer require --working-dir="$root/release-build" sdk-generator/sdk-runtime:3.0.0 --no-update --no-interaction
cp "$results/2026-12-11/install-locks/composer-pokeapi-released.lock" "$root/released/composer.lock"
cp "$results/2026-12-11-pokeapi-list-fpm/composer-pokeapi-release-build.lock" "$root/release-build/composer.lock"
for variant in released release-build; do
    composer install --working-dir="$root/$variant" --no-dev --prefer-dist --no-interaction --optimize-autoloader
    (cd "$root/$variant/src"; find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum)
    sha256sum "$root/$variant/composer.lock"
done
PREPARE
```

Compare the output with [source-fingerprints.txt](source-fingerprints.txt). Choose one available CPU. The output is staged on the container's filesystem during timing.

```sh
out=$(mktemp -d)
cpu=6
docker run --rm --cpuset-cpus "$cpu" --network none \
  --mount "type=bind,source=$PWD,target=/benchmark,readonly" \
  --mount type=volume,source=sdk-pokeapi-fpm-inputs,target=/release,readonly \
  --mount "type=bind,source=$out,target=/out" \
  --entrypoint bash sdk-pokeapi-fpm:8.4.28 -c '
    set -e
    probe=/benchmark/benchmark/commercial/pokeapi-list-fpm
    mkdir /tmp/pokeapi-fpm
    bash "$probe/run.sh" /tmp/pokeapi-fpm/series-1 162
    FPM_VARIANTS="release-build released" FPM_MODES="shared off" bash "$probe/run.sh" /tmp/pokeapi-fpm/series-2 162
    cp -a /tmp/pokeapi-fpm/series-{1,2} /out/
  '
python3 "$probe/verify.py" "$out/series-1" "$out/series-2"
for mode in off shared; do
    python3 benchmark/commercial/pokeapi-list-cold/summarize.py "$out/series-1/$mode.jsonl" "$out/series-2/$mode.jsonl"
done
```
