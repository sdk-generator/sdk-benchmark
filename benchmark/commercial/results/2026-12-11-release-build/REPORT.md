# PokeAPI list startup, release build

The release build used the SDK generator 4.0.0 candidate at [043a285](https://github.com/sdk-generator/sdk-generator/commit/043a2855d10c839ede68bde06c440926834f600e), [sdk-runtime 3.0.0](https://github.com/sdk-generator/sdk-runtime/releases/tag/v3.0.0) at 3a0770b, and [typed-array 1.5.0](https://github.com/sdk-generator/typed-array/releases/tag/1.5.0) at 60aae1d. The comparison used the archived published baseline from the [cold-start investigation](../2026-12-11-pokeapi-list-cold/REPORT.md).

Both variants ran on PHP 8.4.28 CLI in Docker, pinned to CPU 6 with the network disabled. Each sample used a fresh process. The timer covered client construction and the first list call using a captured 20-item HTTP response. Two series with reversed starting order produced 324 paired blocks per mode. Every timed call produced the same request and full response hash. The intervals use 10,000 paired block resamples stratified by series.

| Mode | Published baseline | Release build | Change | 95% interval |
| --- | ---: | ---: | ---: | ---: |
| OPcache off | 3.776 ms | 3.666 ms | −2.92% | −3.65% to −2.33% |
| Warmed OPcache file cache | 1.532 ms | 1.474 ms | −3.83% | −4.91% to −3.00% |

For the release build, both the optional collection rule code and wire-name metadata stayed unloaded through the first result. Each file-cache preflight verified that the cache contained the files observed during the measured call. [Series 1](series-1/) · [Series 2](series-2/) · [OPcache off summary](plain-summary.json) · [File cache summary](file-cache-summary.json)

## Reproduce

Use the [commercial replay setup](../../README.md) to install the archived published baseline in a directory called `released`. Generate the second SDK with generator 4.0.0 from the [same PokeAPI document](../2026-12-11/fixtures/pokeapi/openapi.yml) into a sibling directory called `release-build`. Install production dependencies with runtime 3.0.0 and typed-array 1.5.0, and optimize the autoloader.

```sh
export COLD_SDKS=/bench/pokeapi
export COLD_FIXTURE="$PWD/benchmark/commercial/results/2026-12-11/fixtures/pokeapi/answers/list.json"
COLD_VARIANTS='released release-build' bash benchmark/commercial/pokeapi-list-cold/run.sh /out/series-1 162
COLD_VARIANTS='release-build released' bash benchmark/commercial/pokeapi-list-cold/run.sh /out/series-2 162
python3 benchmark/commercial/pokeapi-list-cold/summarize.py /out/series-1/plain.jsonl /out/series-2/plain.jsonl
```

[Casafari and Wikimedia runtime controls](runtime-controls/REPORT.md)
