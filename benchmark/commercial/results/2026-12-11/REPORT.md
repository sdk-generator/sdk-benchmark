# Commercial benchmark rerun, 2026-12-11

The [regression follow-up](../2026-12-11-regression-followup/REPORT.md) records the corrected build and the native-constructor comparison for Wikimedia.

## Variants and method

| Variant | Generator | Runtime | typed-array |
| --- | --- | --- | --- |
| Published | 3.0.0, 98a04cb | 2.1.0, 09ff7a7 | 1.4.1, 8cb2a07 |
| Local candidate | a6c19a2 | cbd4ae2 | dac9471 (implementation from 78b2122) |
| OpenAPI Generator | 7.26.0, PHP, Guzzle, modern templates | Guzzle, generated models | |

The candidate used local Composer path repositories with aliases 2.1.99 for runtime and 1.5.0 for typed-array. Candidate and published SDKs in the public API samples used the same versions and references of the other installed dependencies. [Installation locks](install-locks/) · [Candidate source fingerprints](../../../inputs/results/2026-12-11-stripe-profile/fuentes.sha256)

The transport returns the same fixture inside Docker with networking disabled. One new PHP 8.4.28 CLI process per sample, pinned to Linux CPU 6 on an Intel Core Ultra 9 275HX. JIT was off. The order of variants rotates within consecutive blocks. Public API results pool two series of 18 blocks each. Stripe and small API startup use 36 blocks per OPcache mode. Every time is a median. Percentage intervals use 10,000 bootstrap resamples of complete blocks. The intervals reflect sampling variation on this host. [Machine details and raw Stripe samples](stripe-series-1/) · [Public series 1](public-series-1/) · [Public series 2](public-series-2/) · [Machine-readable summary](summary.json)

## Public APIs

Latency is wall time in µs per request after warm-up. Each sample averages 100 calls. Peak PHP heap in KiB includes the fixture, mock, client and SDK code. Casafari uses synthetic answers from its two endpoint schemas. PokeAPI, Wikimedia and met.no use downloaded API responses. The harness verifies a representative result from each response, including the 1,000 articles nested in the Wikimedia top response. [Fixtures and origin manifest](fixtures/manifest.json)

| Scenario | Published µs | Candidate µs | OAG µs | PHP heap, Candidate / OAG (KiB) |
| --- | ---: | ---: | ---: | ---: |
| PokeAPI, one Pokémon | 3,486.3 | 3,692.1 | 6,941.1 | 9,782 / 14,396 |
| PokeAPI, 20 results | 45.3 | 47.6 | 55.8 | 2,508 / 3,495 |
| Wikimedia, top articles | 906.6 | 923.8 | 1,647.8 | 3,848 / 4,351 |
| Wikimedia, article history | 80.6 | 78.5 | 134.2 | 2,435 / 2,255 |
| met.no, compact forecast | 579.4 | 597.5 | 1,613.0 | 3,802 / 4,933 |
| met.no, complete forecast | 733.3 | 740.0 | 1,840.2 | 3,983 / 5,114 |
| Casafari, types | 109.5 | 121.0 | 142.0 | 2,494 / 2,397 |
| Casafari, location | 52.9 | 53.8 | 49.2 | 2,620 / 2,558 |

| SDK | Generated PHP, candidate / OAG (bytes) | Installed, candidate / OAG (bytes) |
| --- | ---: | ---: |
| PokeAPI | 918,862 / 5,149,007 | 3,717,842 / 6,684,101 |
| Wikimedia | 239,943 / 1,819,377 | 3,038,979 / 3,336,165 |
| met.no | 57,499 / 386,262 | 2,856,506 / 1,880,749 |
| Casafari | 962,282 / 4,743,937 | 3,761,347 / 6,277,444 |

The candidate generated 195 operations across these four contracts, with zero skipped. Installed size counts regular files, including production dependencies and package metadata. For met.no the Swagger has no host. The benchmark sets the default base URL in both clients.

### Regressions against the published SDKs

The candidate costs 5.9% more warm wall time for one Pokémon (95% interval +3.8% to +8.7%) and 10.6% more for Casafari types (+6.1% to +14.0%). PokeAPI's list costs 5.2% more with an interval of 0.0% to +9.9%. This remains an indication. [Paired uncertainty and CPU medians](summary.json)

In cold public API calls, Wikimedia's article history rose from 3.865 to 4.135 ms for client setup plus first call, +7.0% (95% interval +2.3% to +11.6%). Both individual series showed a slowdown. The Pokémon scenario also rose from 9.645 to 10.175 ms in the pooled cold measurements, +5.5% (+1.6% to +8.9%). The second series alone has a wider, inconclusive interval.

Xdebug traces show 60 calls to Hydrator::scalars() in Casafari's response and 63 trusted() constructions through reflection. Both versions check the same 220 strings. In PokeAPI the candidate checks types in 125 collections and calls Wire::property() about 2,587 times per Pokémon. The full Xdebug PokeAPI profile ran faster in the candidate. A controlled comparison changing one path at a time is needed to attribute the uninstrumented timing differences. [Profile walk-through and code](profile-notes.md)

## Stripe

The 612-operation Stripe contract is the pinned replay input with SHA-256 7cff4cc46d0654101a36a3302f7544640f5f73e4f3cad6f264f0e23c19fa1776. The simulated request is GET /v1/customers/{id}. The harness checks the returned email. Initialization plus first call excludes PHP startup, Composer autoload setup and mock construction.

| Mode | Published (ms) | Candidate (ms) | OAG (ms) |
| --- | ---: | ---: | ---: |
| Without OPcache | 4.32 | 4.24 | 87.71 |
| Warmed OPcache file cache | 1.72 | 1.69 | 15.33 |

The candidate generated 11,026,245 bytes of PHP versus 13,807,454 published and 66,836,032 from OAG. Installed sizes were 13,825,152, 16,573,246 and 68,825,995 bytes, respectively. PHP heap growth from before client initialization through the second call without OPcache was 1,374 KiB for the candidate and 28,753 KiB for OAG. This heap delta is distinct from the peak PHP heap reported for public APIs. [Size counts and raw samples](stripe-series-1/)

The separate paired warm-list benchmark for 50 customers put the candidate 8.6–10.9% below the published release across two series and both OPcache settings. The commercial replay repeated that result in another 36 paired blocks. Calls took 137.2 µs versus 154.6 µs without OPcache (−11.2%) and 133.8 versus 144.3 µs with a warmed file cache (−7.3%). [Commercial list replay](stripe-list-replay/SUMMARY.md) [Stripe warm-list evidence and profiling](../../../inputs/results/2026-12-11-stripe-profile/REPORT.md)

## Small API startup

| Contract | OPcache | Published (ms) | Candidate (ms) | OAG (ms) |
| --- | --- | ---: | ---: | ---: |
| Accounts | Off | 3.647 | 3.683 | 2.829 |
| Accounts | Warmed file cache | 1.464 | 1.426 | 1.100 |
| Orders | Off | 3.665 | 3.789 | 2.762 |
| Orders | Warmed file cache | 1.472 | 1.524 | 1.114 |

Client setup plus first call in a fresh process. For Accounts without OPcache the candidate loads 9 + 37 PHP files during initialization and first call, against OAG's 3 + 26. The timing intervals against our published SDKs include zero. [Raw cold samples](cold-series-1/)

## Generation

Median of six fresh subprocesses per tool and contract. The first figure is wall time in seconds, and the second is peak RSS in MiB. OpenAPI Generator uses a Java 17 process on the same core. This measures generation through file output, before Composer installs the SDK. [Raw wall, CPU and peak RSS](generation-series-1/)

| Contract | Published s / MiB | Candidate s / MiB | OAG s / MiB |
| --- | ---: | ---: | ---: |
| Accounts | 0.154 / 44.1 | 0.148 / 44.0 | 1.431 / 123.6 |
| Catalog | 0.154 / 44.0 | 0.149 / 44.1 | 1.430 / 123.0 |
| PokeAPI | 3.587 / 52.4 | 3.466 / 52.3 | 3.298 / 165.9 |

## Fern

Fern CLI 5.238.1 and PHP generator 2.31.5, compared with the same candidate and OAG 7.26.0 in a separate series of 18 fresh processes per scenario and variant. The trial used the frozen PokeAPI fixtures and 100 measured warm calls per process.

| PokeAPI scenario | Candidate | Fern | OAG |
| --- | ---: | ---: | ---: |
| One Pokémon, warm wall | 3.835 ms | 8.343 ms | 7.275 ms |
| One Pokémon, peak PHP heap | 9,790 KiB | 10,260 KiB | 14,404 KiB |
| List of 20, warm wall | 50.4 µs | 64.0 µs | 59.6 µs |
| List of 20, peak PHP heap | 2,515 KiB | 2,777 KiB | 3,503 KiB |

The PokeAPI candidate's cold first call for a list took 3.63 ms, versus 1.97 ms for Fern and 2.36 ms for OAG. [Fern comparison samples](fern-series-1/)

## Validation

Published and candidate SDKs sent the valid request and rejected the same seven invalid assignments before transport. Both sent a DTO with the required name property unset when the caller skipped explicit validation. This is existing behavior in the published comparison. [Observed transport outcomes](validation.tsv) · [Fern outcomes](fern-validation.tsv)

## Reproduction

See the [commercial replay instructions](../../README.md) for generation, isolated timing, locks and the Fern configuration. The [Stripe input manifest](../../../inputs/results/2026-12-10-stripe-integration/REPORT.md) records the pinned contract and source references.
