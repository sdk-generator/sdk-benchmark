#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
series=${1:-1}
blocks=${2:-36}
method=${3:-native}
if [[ ! $series =~ ^[1-9][0-9]*$ || ! $blocks =~ ^[1-9][0-9]*$ ]]; then
    echo "Usage: run-control.sh [series] [blocks] [native|compat|both]" >&2
    exit 2
fi
case "$method" in
    native) variants=(released/compat candidate/native) ;;
    compat) variants=(released/compat candidate/compat) ;;
    both) variants=(released/compat candidate/compat candidate/native) ;;
    *) exit 2 ;;
esac
released_path=${WIKIMEDIA_RELEASED_DIR:-/bench/commercial/wikimedia/released}
candidate_path=${WIKIMEDIA_CANDIDATE_DIR:-/bench/commercial/wikimedia/candidate}
response_path=${WIKIMEDIA_RESPONSE_PATH:-/answers/article.json}

for mode in plain filecache; do
    flags=(-d opcache.enable_cli=0)
    if [[ $mode == filecache ]]; then
        mkdir -p /tmp/opcache
        flags=(-d opcache.enable_cli=1 -d opcache.file_cache=/tmp/opcache -d opcache.file_cache_only=1 -d opcache.jit=disable)
    fi
    for (( block=0; block<=blocks; block++ )); do
        for offset in "${!variants[@]}"; do
            pair="${variants[(offset + block + series) % ${#variants[@]}]}"
            variant="${pair%/*}"
            if [[ $variant == released ]]; then folder="$released_path"; else folder="$candidate_path"; fi
            row="$(php "${flags[@]}" "$here/call.php" "$folder" "$response_path" "${pair#*/}" none)"
            if (( block > 0 )); then
                printf '{"series":%d,"mode":"%s","block":%d,"stack":"%s","sample":%s}\n' "$series" "$mode" "$block" "$variant" "$row"
            fi
        done
    done
done
