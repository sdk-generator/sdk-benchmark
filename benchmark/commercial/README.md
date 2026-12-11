# Commercial benchmark replay

The [11 December report](results/2026-12-11/REPORT.md) names the source revisions and settings. The [fixture manifest](results/2026-12-11/fixtures/manifest.json) identifies the downloaded inputs and the OpenAPI Generator 7.26.0 JAR. The JSONL and lockfiles shipped with the report are the original evidence.

## Prepare

Build the PHP CLI base from [the Stripe replay Dockerfile](../inputs/stripe-release/Dockerfile). The [commercial Dockerfile](Dockerfile) adds Java 17.

```sh
docker build -t sdk-stripe-release-replay:8.4.28 benchmark/inputs/stripe-release
docker build -t sdk-commercial:8.4.28 benchmark/commercial
docker volume create sdk-commercial
```

Use a Linux-native work volume mounted at /bench. Put the candidate and released generator checkouts in /bench/commercial-sources/gen-C and gen-B, with Composer dependencies installed. Put the candidate runtime and typed-array checkouts at /bench/commercial-sources/run-C and typed-C, using the revisions in the report. Copy the frozen fixture folders into /bench/commercial/upstream and place the JAR there.

```sh
bash benchmark/oag-jar.sh 7.26.0 /bench/commercial/upstream/openapi-generator-cli-7.26.0.jar
bash benchmark/commercial/prepare-public.sh
```

Set LOCKS to the report's install-locks directory for a lockfile replay at the same in-container paths. The original published and candidate installs resolved the same other dependencies. If composer reports that a path lock has changed, compare the installed package references against the report before treating the run as a replay.

For accounts, orders and catalog, run prepare-synthetic.sh in the same image, with the audit directory mounted at /audit and the JAR directory at /inputs. Invoke its ours, oag-generate and oag-install subcommands in order. It reads /bench/commercial-sources and uses the same local runtime configuration. The helper use-runtime.sh from benchmark/support belongs in the sources directory for this preparation.

For Stripe, use the [pinned Stripe contract and lockfile preparation](../inputs/stripe-release/reproduce.sh) as the starting point. Install SDKs with namespace StripeSDK at /bench/sdk/B (published) and /bench/sdk/D (candidate). Generate OAG to /bench/sdk/oag-stripe with the OpenAPI\Client namespace and the same settings as prepare-public.sh. Use the same candidate commits and path repositories as the public API run. For the warm list, install the original integration candidate at /bench/sdk/C as well. Use the same three-variant runner with the [list-specific worker](stripe-list/call.php), which checks 50 customers and their metadata.

```
STRIPE_BENCH_CALL="$PWD/benchmark/commercial/stripe-list/call.php" STRIPE_SDK_DIRECTORIES=B,C,D \
  php benchmark/inputs/stripe-release/measure.php /bench/results/stripe-list-1 20261211 60
```

For the Fern PokeAPI and validation comparison, see [the existing competitor setup](../competitors/setup.sh) and its pinned Fern CLI and generator versions. Use the frozen PokeAPI specification and responses from this report. Use a Linux CLI to run Fern. The Windows Fern CLI can hand the Linux generator a backslash-delimited config path. That run was recovered by invoking the same image with the same IR and a POSIX path.

## Measure

Pin the container to one CPU with --cpuset-cpus and disable Docker networking with --network none. Run each timing campaign by itself. Each command needs a new output directory. PHP autoloads the production SDK inside the benchmark process.

```sh
RUNS=18 CALLS=100 bash benchmark/commercial/replay.sh public /bench/results/public-1
RUNS=18 CALLS=100 bash benchmark/commercial/replay.sh public /bench/results/public-2
RUNS=36 bash benchmark/commercial/replay.sh stripe /bench/results/stripe
RUNS=36 bash benchmark/commercial/cold.sh /bench/results/cold
RUNS=6 bash benchmark/commercial/generation.sh /bench/results/generation
python3 benchmark/commercial/summarize.py /bench/results/public-1 /bench/results/public-2 \
  /bench/results/stripe /bench/results/cold /bench/results/generation
```

For targeted comparisons, name the generated SDK subdirectories in PUBLIC_VARIANTS and the operations in PUBLIC_WORKLOADS. In the follow-up, the published SDK, previous candidate and corrected SDK occupy released, candidate and corrected under each API directory.

```sh
PUBLIC_VARIANTS='released candidate corrected' PUBLIC_WORKLOADS='pokeapi/pokemon casafari/types wikimedia/article' \
  RUNS=36 bash benchmark/commercial/replay.sh public /bench/results/targeted
python3 benchmark/commercial/summarize.py --compare released corrected /bench/results/targeted
WIKIMEDIA_RESPONSE_PATH=/bench/commercial/upstream/wikimedia/answers/article.json \
  WIKIMEDIA_CANDIDATE_DIR=/bench/commercial/wikimedia/corrected \
  bash benchmark/commercial/wikimedia-probe/run-control.sh 1 36 native
```

[Follow-up measurements and attribution](results/2026-12-11-regression-followup/REPORT.md) · [PokeAPI list startup and final repeat](results/2026-12-11-pokeapi-list-cold/REPORT.md)

For the Fern comparison, set WORK to a directory with ours, oag, fern/sdks/php and answers in the layout used by run-pokeapi.sh. It can point to the existing SDK installations.

```sh
RUNS=18 POKEMON_CALLS=100 LIST_CALLS=100 WORK=/bench/poke-fern \
  bash benchmark/competitors/run-pokeapi.sh
```

Use validate.php with the shared users.yaml specification for the validation cases. That exercise records whether transport saw a request. Run Xdebug separately when looking for additional PHP work. Its timings have instrumentation overhead.
