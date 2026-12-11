#!/usr/bin/env bash
set -euo pipefail

suite=$(cd "$(dirname "$0")/../.." && pwd)
root=${SYNTHETIC_SDKS:-/bench/synthetic}
results=${1:?Pass a new results directory}
runs=${RUNS:-36}
mkdir "$results"
variants=(released candidate oag)
orders=('0 1 2' '1 2 0' '2 0 1' '2 1 0' '0 2 1' '1 0 2')
cache_root=$(mktemp -d)
trap 'rm -rf -- "$cache_root"' EXIT

for spec in accounts-openapi30 orders-openapi30; do
    for mode in plain file-cache; do
        sample() {
            local variant=$1 tool=ours
            local flags=(-d opcache.enable_cli=0 -d opcache.jit=disable)
            if [[ $variant == oag ]]; then tool=oag; fi
            if [[ $mode == file-cache ]]; then
                flags=(-d opcache.enable_cli=1 -d opcache.file_cache_only=1 -d opcache.file_update_protection=0
                       -d opcache.validate_timestamps=0 -d opcache.jit=disable -d opcache.file_cache="$cache_root/$variant")
            fi
            AUDIT_SPEC="$spec" AUDIT_OUT="$root/$variant" AUDIT_AUTOLOAD="$root/$variant/$tool-$spec/vendor/autoload.php" \
                php "${flags[@]}" "$suite/runtime/audit/bench-cold.php" "$tool"
        }
        for variant in "${variants[@]}"; do
            mkdir -p "$cache_root/$variant"
            sample "$variant" >> "$results/preflight-$spec-$mode.jsonl"
        done
        for ((block=0; block<runs; block++)); do
            for index in ${orders[block%6]}; do
                variant=${variants[$index]}
                sample "$variant" | sed "s/^{/{\"block\":$block,\"variant\":\"$variant\",\"mode\":\"$mode\",/"
            done
        done > "$results/$spec-$mode.jsonl"
    done
done
