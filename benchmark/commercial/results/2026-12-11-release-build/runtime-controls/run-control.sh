#!/usr/bin/env bash
set -euo pipefail

output=${PUBLIC_CONTROL_OUT:-/evidence/public-runtime-db8c1ba}
test ! -e "$output"
mkdir "$output"
root=/tmp/public-apis
source=/bench/commercial
donor=/release/final-bench/release-build/vendor/sdk-generator

diff -rq "$donor/sdk-runtime/src" /runtime/src
diff -rq "$donor/typed-array/src" /typed-array/src
printf 'sdk-runtime db8c1ba11c507e93c9d21d8c5011a156cfcf5c61\ntyped-array %s\nbenchmark %s\n' "$TYPED_REVISION" "$BENCHMARK_REVISION" > "$output/source-revisions.txt"
for pkg in sdk-runtime typed-array; do
    (cd "$donor/$pkg/src"; find . -type f -print0 | sort -z | xargs -0 sha256sum) > "$output/$pkg-src.sha256"
done

mkdir -p "$root/casafari" "$root/wikimedia" "$root/original-src"
ln -s "$source/upstream" "$root/upstream"
for api in casafari wikimedia; do
    for variant in released corrected oag; do
        cp -a "$source/$api/$variant" "$root/$api/$variant"
    done
    cp -a "$root/$api/corrected" "$root/$api/final"
    for pkg in sdk-runtime typed-array; do
        staged="$root/$api/final/vendor/sdk-generator/$pkg/src"
        test -d "$staged" && test ! -L "$staged"
        mv "$staged" "$root/original-src/$api-$pkg"
        cp -a "$donor/$pkg/src" "$staged"
        diff -rq "$donor/$pkg/src" "$staged"
    done
    (cd "$root/$api/final/src"; find . -type f -print0 | sort -z | xargs -0 sha256sum) > "$output/$api-generated-src.sha256"
    diff -rq "$root/$api/corrected/src" "$root/$api/final/src"
    cmp "$root/$api/corrected/composer.lock" "$root/$api/final/composer.lock"
done
sha256sum "$source/upstream/wikimedia/answers/article.json" /suite/runtime/audit/bench-casafari.php /suite/benchmark/commercial/wikimedia-probe/{call.php,run-control.sh} /suite/benchmark/commercial/replay.sh > "$output/fixtures-and-workers.sha256"
printf '%s\n' 'The final treatment keeps the historical generated SDK and dependency resolution. Its runtime and typed-array sources are copied from the verified release build. Composer lock hashes record the original resolution.' > "$output/README.txt"

export PUBLIC_SDKS="$root" PUBLIC_WORKLOADS='casafari/types' RUNS=16 CALLS=100
PUBLIC_VARIANTS='released corrected final oag' bash /suite/benchmark/commercial/replay.sh public "$output/casafari-1"
PUBLIC_VARIANTS='oag final corrected released' bash /suite/benchmark/commercial/replay.sh public "$output/casafari-2"
export WIKIMEDIA_RELEASED_DIR="$root/wikimedia/released" WIKIMEDIA_CANDIDATE_DIR="$root/wikimedia/final"
export WIKIMEDIA_RESPONSE_PATH="$source/upstream/wikimedia/answers/article.json"
for series in 1 2; do
    bash /suite/benchmark/commercial/wikimedia-probe/run-control.sh "$series" 36 native > "$output/wikimedia-$series.jsonl"
done
sha256sum "$output/"wikimedia-*.jsonl "$output/"casafari-*/casafari-types.jsonl > "$output/raw-evidence.sha256"
