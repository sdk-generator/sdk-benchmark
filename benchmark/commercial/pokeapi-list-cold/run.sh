#!/usr/bin/env bash
set -euo pipefail

probe=$(cd "$(dirname "$0")" && pwd)
root=${COLD_SDKS:-/bench/commercial/pokeapi}
fixture=${COLD_FIXTURE:-/bench/commercial/upstream/pokeapi/answers/list.json}
out=${1:?Pass a new output directory}
runs=${2:-100}
read -r -a variants <<< "${COLD_VARIANTS:-released corrected}"
read -r -a modes <<< "${COLD_MODES:-plain file-cache}"
mkdir "$out"
php -v > "$out/php.txt"
awk '/^model name/ {print; exit}' /proc/cpuinfo > "$out/cpu.txt"
awk '/^Cpus_allowed_list/ {print}' /proc/self/status >> "$out/cpu.txt"
sha256sum "$fixture" > "$out/fixture.sha256"

sample() {
    php "${flags[@]}" "$probe/cold.php" "$root/$1" "$fixture" "$diagnostic"
}
count=${#variants[@]}
for mode in "${modes[@]}"; do
    flags=(-d opcache.enable_cli=0 -d opcache.jit=disable)
    diagnostic=none
    case "$mode" in
        plain) ;;
        load-decode) diagnostic=load-decode;;
        file-cache)
            cache=$(mktemp -d)
            flags=(-d opcache.enable_cli=1 -d opcache.file_cache_only=1 -d opcache.file_update_protection=0 -d opcache.validate_timestamps=0 -d opcache.jit=disable -d opcache.file_cache="$cache")
            ;;
        *) printf 'Unknown mode: %s\n' "$mode" >&2; exit 2;;
    esac
    for variant in "${variants[@]}"; do
        RECORD_FILES=1 sample "$variant" > "$out/preflight-$mode-$variant.json"
        if [[ $mode == file-cache ]]; then
            php "$probe/check-cache.php" "$cache" "$out/preflight-$mode-$variant.json"
        fi
    done
    for ((block=0; block<runs; block++)); do
        for ((slot=0; slot<count; slot++)); do
            if (( block / count % 2 == 0 )); then index=$(( (block + slot) % count ))
            else index=$(( (block + count - slot) % count )); fi
            variant=${variants[$index]}
            sample "$variant" | sed "s/^{/{\"block\":$block,\"position\":$slot,\"variant\":\"$variant\",/"
        done
    done > "$out/$mode.jsonl"
done
