#!/usr/bin/env bash
# Usage: bash reproduce.sh GENERATOR_REPO RUNTIME_REPO TYPED_ARRAY_REPO STRIPE_REPO NEW_OUTPUT
set -euo pipefail

if command -v cygpath >/dev/null; then
    docker() { MSYS2_ARG_CONV_EXCL='*' command docker "$@"; }
    docker_path() { cygpath -am "$1"; }
else
    docker_path() { printf '%s\n' "$1"; }
fi

[[ $# == 5 ]] || { head -n 2 "$0"; exit 2; }
generator="$(cd "$1" && pwd)"
runtime="$(cd "$2" && pwd)"
typed_array="$(cd "$3" && pwd)"
stripe="$(cd "$4" && pwd)"
mkdir "$5"
output="$(cd "$5" && pwd)"
here="$(cd "$(dirname "$0")" && pwd)"
benchmark="$(cd "$here/../.." && pwd)"
inputs="$output/inputs"
locks="$here/../results/2026-12-10-stripe-integration/preparation"
mkdir "$inputs"

# These public branch commits have the same executable content as the local integration merges.
generator_ref="${SDK_GENERATOR_REF:-7d898c8d68743487a2ff57bbb48b2ac4015ea2ed}"
runtime_ref="${SDK_RUNTIME_REF:-a81b6392808265ce229e3bc094be6f5c457b515c}"
typed_array_ref="${TYPED_ARRAY_REF:-78b212220b6cccddd8100dd6e4c0aafcbfa136f7}"
export_component() {
    local package="$1" repository="$2" ref="$3" commit
    commit="$(git -C "$repository" rev-parse --verify "$ref^{commit}")"
    git -C "$repository" archive --output="$inputs/$package.tar" "$commit"
    printf '%s %s\n' "$package" "$commit" >> "$output/revisions.txt"
}
export_component gen-A "$generator" v2.0.0
export_component gen-B "$generator" v3.0.0
export_component gen-C "$generator" "$generator_ref"
export_component run-A "$runtime" v2.0.0
export_component run-B "$runtime" v2.1.0
export_component run-C "$runtime" "$runtime_ref"
export_component typed-C "$typed_array" "$typed_array_ref"
git -C "$stripe" show '9920bea80f8006a1bc11d2358e8d1660606c3971:contract/stripe-spec3.json' > "$inputs/stripe-spec3.json"
cp "$here/prepare.sh" "$here/call-list.php" "$here/../stripe-release/call.php" "$here/../stripe-release/measure.php" "$benchmark/support/use-runtime.sh" "$inputs"

if [[ -z "${STRIPE_IMAGE:-}" ]]; then
    STRIPE_IMAGE=sdk-stripe-release-replay:8.4.28
    docker build --platform linux/amd64 --tag "$STRIPE_IMAGE" --file "$(docker_path "$here/../stripe-release/Dockerfile")" "$(docker_path "$here/../stripe-release")"
fi
image="$(docker image inspect "$STRIPE_IMAGE" --format '{{.Id}}')"
printf 'image %s\n' "$image" >> "$output/revisions.txt"

session="sdk-stripe-integration-$(date +%Y%m%d%H%M%S)-$RANDOM"
docker volume create "$session" >/dev/null
trap 'docker volume rm "$session" >/dev/null' EXIT
lock_args=()
if [[ "${STRIPE_REFRESH_DEPS:-0}" == 0 ]]; then
    lock_args=(--mount "type=bind,source=$(docker_path "$locks"),target=/locks,readonly")
fi
docker run --rm "${lock_args[@]}" \
    --mount "type=volume,source=$session,target=/bench" \
    --mount "type=bind,source=$(docker_path "$inputs"),target=/inputs,readonly" \
    --entrypoint bash "$image" \
    -lc 'sed "s/\r$//" /inputs/prepare.sh > /tmp/prepare.sh && bash /tmp/prepare.sh' 2>&1 | tee "$output/prepare.log"

cpu=()
if [[ -n "${STRIPE_CPU:-}" ]]; then cpu=(--cpuset-cpus "$STRIPE_CPU"); fi
docker run --rm --network none --read-only "${cpu[@]}" \
    --tmpfs '/measure:rw,nosuid,nodev,size=512m' \
    --mount "type=volume,source=$session,target=/bench,readonly" \
    --mount "type=bind,source=$(docker_path "$output"),target=/results" \
    --entrypoint bash "$image" -lc '
set -e
mkdir -p /measure/harness /results/preparation
cp /bench/harness/measure.php /measure/harness/
php -v > /results/environment.txt
uname -a >> /results/environment.txt
for scenario in single list; do
    case "$scenario" in single) entry=call.php; seed=20261210;; list) entry=call-list.php; seed=20261212;; esac
    cp "/bench/harness/$entry" /measure/harness/call.php
    for series in 1 2; do
        directory="$scenario/series-$series"
        mkdir -p "/results/$directory"
        php /measure/harness/measure.php "/measure/$directory" "$((seed + series - 1))" 60
        cp "/measure/$directory/"{raw.jsonl,run.json,preflight.json} "/results/$directory/"
        rm -r "/measure/$directory/cache"
    done
done
cp /bench/evidence/*.{generated-size,lock,verify.json,original.json} /results/preparation/
'

for scenario in single list; do
    for series in 1 2; do
        dir="$output/$scenario/series-$series"
        "${STRIPE_PYTHON:-python3}" "$here/../stripe-release/summarize.py" "$dir" > "$dir/SUMMARY.md"
    done
done
printf 'Results: %s\n' "$output"
