#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
specs="$here/../../runtime/audit/specs"
out=${1:?Pass a new results directory}
runs=${RUNS:-6}
sources=${GENERATOR_SOURCES:-/bench/commercial-sources}
inputs=${INPUTS:-/bench/commercial/upstream}
variants=(released candidate oag)
orders=('0 1 2' '1 2 0' '2 0 1' '2 1 0' '0 2 1' '1 0 2')
mkdir "$out"
temporary=$(mktemp -d /bench/generation.XXXXXXXX)
trap 'rm -rf -- "$temporary"' EXIT
java -version 2> "$out/java.txt"

for name in accounts catalog pokeapi; do
    spec="$specs/$name-openapi30.json"
    if [[ $name == pokeapi ]]; then spec="$inputs/pokeapi/openapi.yml"; fi
    sha256sum "$spec" >> "$out/specs.sha256"
    for ((block=0; block<runs; block++)); do
        for i in ${orders[block%6]}; do
            variant=${variants[$i]}
            target="$temporary/$name-$variant-$block"
            case "$variant" in
                released) command=(php "$sources/gen-B/bin/generate-sdk.php" "$spec" "$target" Ours bench/generation);;
                candidate) command=(php "$sources/gen-C/bin/generate-sdk.php" "$spec" "$target" Ours bench/generation);;
                oag) command=(java -Xms64m -Xmx1g -jar "$inputs/openapi-generator-cli-7.26.0.jar" generate
                              --skip-validate-spec -g php -i "$spec" -o "$target"
                              '--additional-properties=invokerPackage=Oag,composerPackageName=bench/generation,library=guzzle,modern=true'
                              '--global-property=modelDocs=false,apiDocs=false,modelTests=false,apiTests=false');;
            esac
            php "$here/generation-sample.php" "$variant" "$name" "$block" "${command[@]}" 2>> "$out/generation-stderr.log"
        done
    done > "$out/generation-$name.jsonl"
done
