#!/usr/bin/env bash
set -euo pipefail
export COMPOSER_ALLOW_SUPERUSER=1 COMPOSER_CACHE_DIR=/bench/composer-cache LC_ALL=C
mkdir -p /bench/{sources,sdk,harness,evidence,composer-cache} /tmp/audit-php-conf
printf 'memory_limit=1G\n' > /tmp/audit-php-conf/memory.ini
export PHP_INI_SCAN_DIR=:/tmp/audit-php-conf
cd /bench
for package in gen-A gen-B gen-C run-A run-B run-C typed-C; do
    mkdir sources/"$package"
    tar -xf /inputs/"$package.tar" -C sources/"$package"
done
cp /inputs/stripe-spec3.json evidence/stripe-spec3.json
printf '%s  %s\n' 7cff4cc46d0654101a36a3302f7544640f5f73e4f3cad6f264f0e23c19fa1776 evidence/stripe-spec3.json | sha256sum --check
cp /inputs/{measure.php,call.php,call-list.php,use-runtime.sh} harness/
sed -i 's/\r$//' harness/use-runtime.sh
for file in harness/*.php; do php -l "$file"; done

install_package() (
    local package_dir="$1" variant="$2" evidence_key="$3"
    local version
    case "$variant" in
      A) version=2.0.0 ;;
      B) version=2.1.0 ;;
      C) version=2.1.99; export TYPED_ARRAY_PATH=/bench/sources/typed-C TYPED_ARRAY_ALIAS=1.5.0 ;;
    esac
    cd "$package_dir"
    cp composer.json "/bench/evidence/$evidence_key.original.json"
    SDK_RUNTIME_PATH="/bench/sources/run-$variant" SDK_RUNTIME_ALIAS="$version" bash /bench/harness/use-runtime.sh .
    if [[ "$variant" != C ]]; then
        composer require sdk-generator/typed-array:1.4.1 --no-update --no-interaction --quiet
    fi
    if [[ -f "/locks/$evidence_key.lock" ]]; then
        cp "/locks/$evidence_key.lock" composer.lock
        composer install --no-dev --no-interaction --no-progress --prefer-dist
    else
        composer update --no-dev --no-interaction --no-progress --prefer-dist
    fi
    composer check-platform-reqs --no-dev
    cp composer.lock "/bench/evidence/$evidence_key.lock"
    diff -qr "/bench/sources/run-$variant/src" vendor/sdk-generator/sdk-runtime/src
    if [[ "$variant" == C ]]; then
        diff -qr /bench/sources/typed-C/src vendor/sdk-generator/typed-array/src
    fi
)

build() (
    local variant="$1"
    install_package "sources/gen-$variant" "$variant" "generator-$variant"
    php "sources/gen-$variant/bin/generate-sdk.php" evidence/stripe-spec3.json "sdk/$variant" StripeSDK bench/stripe \
      > "evidence/$variant.generation.log" 2>&1 || { tail -n 40 "evidence/$variant.generation.log"; exit 1; }
    install_package "sdk/$variant" "$variant" "stripe-$variant"
    php -d opcache.enable_cli=0 harness/call.php "sdk/$variant/vendor/autoload.php" verify 100 > "evidence/$variant.verify.json"
    find "sdk/$variant/src" -name '*.php' -printf '%s\n' | awk '{sum += $1} END{print NR, sum}' > "evidence/$variant.generated-size"
)
jobs=''
for variant in A B C; do
    build "$variant" > "/bench/evidence/$variant.prepare.log" 2>&1 & jobs="$jobs $!"
done
status=0
for pid in $jobs; do wait "$pid" || status=1; done
for variant in A B C; do echo "$variant"; tail -n 9 "/bench/evidence/$variant.prepare.log"; done
exit "$status"
