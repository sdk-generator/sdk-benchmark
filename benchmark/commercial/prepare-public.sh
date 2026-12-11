#!/usr/bin/env bash
set -euo pipefail

suite=$(cd "$(dirname "$0")/../.." && pwd)
root=${PUBLIC_SDKS:-/bench/commercial}
sources=${GENERATOR_SOURCES:-/bench/commercial-sources}
inputs=${INPUTS:-$root/upstream}
jar="$inputs/openapi-generator-cli-7.26.0.jar"
export COMPOSER_ALLOW_SUPERUSER=1

# Sources and inputs must live in the volume containing the installed SDKs.
for api in pokeapi wikimedia metno casafari; do
    flags=(--skip-unsupported)
    package="bench/$api"
    oag_package=bench/audit
    case "$api" in
        pokeapi) spec=openapi.yml; namespace=PokeApiSDK;;
        wikimedia) spec=swagger.json; namespace=WikimediaSDK;;
        metno) spec=swagger.json; namespace=MetNoSDK; flags+=(--server=https://api.met.no);;
        casafari) spec=openapi.json; namespace=CasafariSDK; flags=(); package=sdk-generator/casafari-sdk; oag_package=bench/casafari;;
    esac
    contract="$inputs/$api/$spec"
    for variant in released candidate oag; do
        directory="$root/$api/$variant"
        if [[ -e "$directory" ]]; then
            echo "Choose a clean SDK destination: $directory already exists" >&2
            exit 2
        fi
        case "$variant" in
            released)
                php "$sources/gen-B/bin/generate-sdk.php" "${flags[@]}" "$contract" "$directory" "$namespace" "$package"
                composer require --working-dir="$directory" sdk-generator/sdk-runtime:2.1.0 sdk-generator/typed-array:1.4.1 --no-update --no-interaction
                ;;
            candidate)
                php "$sources/gen-C/bin/generate-sdk.php" "${flags[@]}" "$contract" "$directory" "$namespace" "$package"
                SDK_RUNTIME_PATH="$sources/run-C" SDK_RUNTIME_ALIAS=2.1.99 TYPED_ARRAY_PATH="$sources/typed-C" TYPED_ARRAY_ALIAS=1.5.0 \
                    bash "$suite/benchmark/support/use-runtime.sh" "$directory"
                ;;
            oag)
                java -Xms64m -Xmx1g -jar "$jar" generate --skip-validate-spec -g php -i "$contract" -o "$directory" \
                    --additional-properties="invokerPackage=OpenAPI\\Client,composerPackageName=$oag_package,library=guzzle,modern=true" \
                    --global-property='modelDocs=false,apiDocs=false,modelTests=false,apiTests=false'
                ;;
        esac
        if [[ -n ${LOCKS:-} ]]; then
            cp "$LOCKS/composer-$api-$variant.lock" "$directory/composer.lock"
        fi
        composer install --working-dir="$directory" --no-dev --no-interaction --prefer-dist --no-progress
    done
done
