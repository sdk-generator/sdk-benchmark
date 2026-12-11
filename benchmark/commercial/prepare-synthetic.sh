#!/usr/bin/env bash
# Mount the commercial volume at /bench, sdk-benchmark/runtime/audit at /audit,
# and the directory containing the pinned OAG jar at /inputs (Java only).
set -euo pipefail

root=/bench/synthetic
sources=/bench/commercial-sources
jar=/inputs/openapi-generator-cli-7.26.0.jar
specs=(accounts-openapi30 orders-openapi30 catalog-openapi30)
export COMPOSER_ALLOW_SUPERUSER=1 COMPOSER_DISABLE_NETWORK=1 COMPOSER_CACHE_DIR=/bench/commercial-composer-cache
mkdir -p "$root/evidence"

install() {
    local package=$1
    composer update --working-dir="$package" --no-dev --no-interaction --prefer-dist --no-progress --no-plugins --no-scripts || return
    composer show --format=json --working-dir="$package" > "$package/installed-packages.json" || return
    composer check-platform-reqs --no-dev --working-dir="$package" || return
    test -f "$package/vendor/autoload.php"
}

generate_ours() {
    local spec=$1 variant=$2 generator package
    case "$variant" in
        candidate) generator=gen-C;;
        released) generator=gen-B;;
        *) return 2;;
    esac
    package="$root/$variant/ours-$spec"
    php "$sources/$generator/bin/generate-sdk.php" "/audit/specs/$spec.json" "$package" Ours ours/accounts || return
    if [[ "$variant" == candidate ]]; then
        SDK_RUNTIME_PATH="$sources/run-C" SDK_RUNTIME_ALIAS=2.1.99 TYPED_ARRAY_PATH="$sources/typed-C" TYPED_ARRAY_ALIAS=1.5.0             bash "$sources/use-runtime.sh" "$package" || return
    else
        composer require --working-dir="$package" 'sdk-generator/sdk-runtime:2.1.0' 'sdk-generator/typed-array:1.4.1' --no-update --no-interaction --quiet || return
    fi
    install "$package"
}

case "${1:-}" in
    ours)
        unset SDK_RUNTIME_REF
        mkdir -p "$root/candidate" "$root/released"
        php -v > "$root/evidence/php-version.txt"
        composer --version > "$root/evidence/composer-version.txt"
        sha256sum /audit/specs/{accounts,orders,catalog}-openapi30.json > "$root/evidence/specifications.sha256"
        for spec in "${specs[@]}"; do
            for variant in released candidate; do
                log="$root/evidence/$spec-$variant-generate.log"
                if ! generate_ours "$spec" "$variant" >"$log" 2>&1; then
                    tail -n 40 "$log" >&2
                    exit 1
                fi
                printf 'Prepared %s/%s\n' "$spec" "$variant"
            done
        done
        ;;
    oag-generate)
        mkdir -p "$root/oag"
        java -version > "$root/evidence/java-version.txt" 2>&1
        java -jar "$jar" version > "$root/evidence/oag-version.txt"
        [[ $(tail -n1 "$root/evidence/oag-version.txt") == 7.26.0 ]]
        sha256sum "$jar" > "$root/evidence/oag.sha256"
        for spec in "${specs[@]}"; do
            log="$root/evidence/$spec-oag-generate.log"
            if ! java -jar "$jar" generate -i "/audit/specs/$spec.json" -g php -o "$root/oag/oag-$spec"                 --additional-properties=invokerPackage=Oag,composerPackageName=bench/accounts,library=guzzle,modern=true                 >"$log" 2>&1; then
                tail -n 40 "$log" >&2
                exit 1
            fi
            test -f "$root/oag/oag-$spec/composer.json"
            printf 'Generated %s/oag\n' "$spec"
        done
        ;;
    oag-install)
        for spec in "${specs[@]}"; do
            log="$root/evidence/$spec-oag-install.log"
            if ! install "$root/oag/oag-$spec" >"$log" 2>&1; then
                tail -n 40 "$log" >&2
                exit 1
            fi
            printf 'Prepared %s/oag\n' "$spec"
        done
        ;;
    *)
        printf '%s\n' 'Usage: bash prepare-synthetic.sh <ours|oag-generate|oag-install>' >&2
        exit 2
        ;;
esac
