#!/usr/bin/env bash
set -euo pipefail

probe=$(cd "$(dirname "$0")" && pwd)
sdks=${FPM_SDKS:-/release/final-bench}
fixture=${FPM_FIXTURE:-$probe/../results/2026-12-11/fixtures/pokeapi/answers/list.json}
out=${1:?Pass a new output directory}
blocks=${2:-80}
variant_order=${FPM_VARIANTS:-released release-build}
mode_order=${FPM_MODES:-off shared}
[[ $blocks =~ ^[1-9][0-9]*$ && $((blocks % 2)) == 0 ]]
[[ $variant_order == 'released release-build' || $variant_order == 'release-build released' ]]
[[ $mode_order == 'off shared' || $mode_order == 'shared off' ]]
read -r -a variants <<< "$variant_order"
read -r -a modes <<< "$mode_order"
mkdir "$out"
php-fpm -v > "$out/php-fpm.txt"
dpkg-query -W libfcgi-bin > "$out/fastcgi.txt"
awk '/^model name/ {print; exit}' /proc/cpuinfo > "$out/cpu.txt"
awk '/^Cpus_allowed_list/ {print}' /proc/self/status >> "$out/cpu.txt"
sha256sum "$fixture" > "$out/fixture.sha256"

work=$(mktemp -d)
socket=$work/fpm.sock
config=$work/fpm.conf
master=
stop() {
    if [[ -n $master ]]; then
        kill "$master" 2>/dev/null || true
        wait "$master" || true
        master=
    fi
}
trap 'stop; rm -f -- "$socket" "$config"; rmdir -- "$work"' EXIT

cat > "$config" <<EOF
[global]
error_log = /proc/self/fd/2
[benchmark]
user = www-data
group = www-data
listen = $socket
pm = static
pm.max_children = 2
pm.max_requests = 0
catch_workers_output = yes
EOF

sample() {
    local variant=$1 preflight=${2:-0} response body
    response=$(SCRIPT_FILENAME="$probe/request.php" REQUEST_METHOD=GET \
        QUERY_STRING="variant=$variant&preflight=$preflight" \
        BENCH_SDKS="$sdks" BENCH_FIXTURE="$fixture" cgi-fcgi -bind -connect "$socket")
    body=${response#*$'\r\n\r\n'}
    if [[ $body != \{* ]]; then
        printf '%s\n' "$response" >&2
        return 1
    fi
    printf '%s\n' "$body"
}

for mode in "${modes[@]}"; do
    enabled=0
    [[ $mode == off ]] || enabled=1
    php-fpm -F -y "$config" -d opcache.enable="$enabled" -d opcache.jit=disable \
        -d opcache.preload= -d opcache.file_cache= -d opcache.file_cache_only=0 \
        -d opcache.file_update_protection=0 -d opcache.validate_timestamps=0 \
        > "$out/fpm-$mode.log" 2>&1 &
    master=$!
    for ((attempt=0; attempt<100; attempt++)); do
        [[ ! -S $socket ]] || break
        kill -0 "$master"
        sleep .05
    done
    [[ -S $socket ]]
    for ((warm=0; warm<12; warm++)); do
        for variant in "${variants[@]}"; do
            sample "$variant" >/dev/null
        done
    done
    for variant in "${variants[@]}"; do
        sample "$variant" 1 > "$out/preflight-$mode-$variant.json"
    done
    for ((block=0; block<blocks; block++)); do
        for ((slot=0; slot<2; slot++)); do
            variant=${variants[(block + slot) % 2]}
            row=$(sample "$variant")
            printf '{"block":%s,"position":%s,"variant":"%s",%s\n' "$block" "$slot" "$variant" "${row:1}"
        done
    done > "$out/$mode.jsonl"
    stop
done
