#!/usr/bin/env bash
set -euo pipefail

suite=$(cd "$(dirname "$0")/../.." && pwd)
kind=${1:?Choose stripe or public}
out=${2:?Pass a new results directory}
runs=${RUNS:-24}
mkdir "$out"
php -v > "$out/php.txt"
awk '/^model name/ {print; exit}' /proc/cpuinfo > "$out/cpu.txt"
awk '/Cpus_allowed_list/ {print}' /proc/self/status >> "$out/cpu.txt"
php -m > "$out/php-modules.txt"

variants=(released candidate oag)
orders=('0 1 2' '1 2 0' '2 0 1' '2 1 0' '0 2 1' '1 0 2')
plain=(-d opcache.enable_cli=0 -d opcache.jit=disable)
cache=(-d opcache.enable_cli=1 -d opcache.file_cache_only=1 -d opcache.file_update_protection=0 -d opcache.validate_timestamps=0 -d opcache.jit=disable)
record_size() {
    local variant=$1 dir=$2 name=$3 code=src
    if [[ $variant == oag ]]; then code=lib; fi
    printf '%s\t%s\t%s\t%s\n' "$variant" \
        "$(find "$dir/$code" -type f -name '*.php' -printf '%s\n' | awk '{n+=$1} END{print n}')" \
        "$(find "$dir" -type f -printf '%s\n' | awk '{n+=$1} END{print n}')" \
        "$(find "$dir/$code" -type f -name '*.php' | wc -l)" >> "$out/$name-sizes.tsv"
    sha256sum "$dir/composer.lock" >> "$out/lockfiles.sha256"
    cp "$dir/composer.lock" "$out/composer-$name-$variant.lock"
}

case "$kind" in
stripe)
    root=${STRIPE_SDKS:-/bench/sdk}
    dirs=(B D oag-stripe)
    for i in 0 1 2; do
        record_size "${variants[$i]}" "$root/${dirs[$i]}" stripe
    done
    cache_root=$(mktemp -d)
    trap 'rm -rf -- "$cache_root"' EXIT
    for mode in plain file-cache; do
        stripe_call() {
            local index=$1 variant=${variants[$1]} tool=ours
            local flags=("${plain[@]}")
            if [[ $variant == oag ]]; then tool=oag; fi
            if [[ $mode == file-cache ]]; then
                flags=("${cache[@]}" -d opcache.file_cache="$cache_root/$variant")
            fi
            php "${flags[@]}" "$suite/benchmark/competitors/stripe-call.php" \
                "$tool" "$root/${dirs[$index]}/vendor/autoload.php"
        }
        for i in 0 1 2; do
            mkdir -p "$cache_root/${variants[$i]}"
            stripe_call "$i" >> "$out/preflight-$mode.jsonl"
        done
        for ((block=0; block<runs; block++)); do
            for i in ${orders[block%6]}; do
                stripe_call "$i" |
                    sed "s/^{/{\"block\":$block,\"variant\":\"${variants[$i]}\",\"mode\":\"$mode\",/"
            done
        done > "$out/stripe-$mode.jsonl"
    done
    ;;
public)
    root=${PUBLIC_SDKS:-/bench/commercial}
    for workload in pokeapi/pokemon pokeapi/list wikimedia/top wikimedia/article metno/compact metno/complete casafari/types casafari/location; do
        api=${workload%/*}; scenario=${workload#*/}
        if [[ $api == casafari ]]; then script=bench-casafari.php; arguments=(); else script=bench-api.php; arguments=("$api"); fi
        for ((block=0; block<runs; block++)); do
            for i in ${orders[block%6]}; do
                variant=${variants[$i]}
                tool=ours; if [[ $variant == oag ]]; then tool=oag; fi
                AUTOLOAD="$root/$api/$variant/vendor/autoload.php" ANSWERS="$root/upstream/$api/answers" \
                    php "${plain[@]}" "$suite/runtime/audit/$script" "${arguments[@]}" "$tool" "$scenario" "${CALLS:-100}" |
                    sed "s/^{/{\"block\":$block,\"variant\":\"$variant\",/"
            done
        done > "$out/$api-$scenario.jsonl"
    done
    for api in pokeapi wikimedia metno casafari; do
        for variant in "${variants[@]}"; do
            record_size "$variant" "$root/$api/$variant" "$api"
        done
    done
    ;;
*)
    echo "Expected stripe or public, got $kind" >&2
    exit 2
    ;;
esac
