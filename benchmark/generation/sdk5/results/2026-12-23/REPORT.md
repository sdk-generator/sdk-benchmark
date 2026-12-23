# Local comparison · 23 December 2026

Read each pair from SDK Generator 4.0.0 (tag) with SDK Runtime 3.0.0 to SDK Generator 5 (source checkout) with SDK Runtime 4.0.0. See the [reproduction steps](../../README.md), [input revisions](inputs.json) and [dependency versions](environment.json).

The [raw source hashes](candidate/run.json) and [input hashes](inputs.json) record the measured Windows checkout. The [LF-normalized fingerprints](normalized.json) let Linux checkouts verify the same generator and staged contracts across line-ending differences. This additional check leaves the measurements unchanged.

## Contracts

All 25 generated packages preserved the 3,984 distinct method and path pairs in the existing SDKs. The candidate added [five POST operations](summary.json) for commercetools. All 25 regenerated identically and loaded with their production dependencies. Generated files occupied 43,159,092 → 18,199,279 bytes across 28,064 → 26,889 PHP files plus package metadata. [Package details](generation.csv) include single-pass baseline timings for context only.

[Selected integration checks](candidate/integrations.log) used simulated transports. They cover Casafari, Stripe and commercetools, including the new operations. The corpus test checks routes and type declarations. It does not execute all 3,989 endpoints. The contract reader still reports lossy repairs, such as dropping discriminators when some branches cannot preserve the base record. Review generation diagnostics before adopting any generated package.

## Generation

Medians from six paired CLI runs per contract with OPcache disabled. The baseline includes its formatter pass. CPU resolution is 10 ms. RSS is per process. Package bytes exclude installed dependencies.

| SDK | Wall (ms) | CPU (ms) | Peak RSS (MiB) | Package (kB) | PHP files |
| --- | ---: | ---: | ---: | ---: | ---: |
| Frankfurter | 200.8 → 31.8 | 185 → 20 | 42.4 → 30.8 | 26.4 → 10.7 | 26 → 20 |
| Casafari | 2,891.0 → 69.7 | 2,875 → 55 | 49.5 → 36.8 | 993.0 → 384.2 | 568 → 698 |
| eLife | 4,698.7 → 191.4 | 4,630 → 170 | 58.3 → 53.2 | 1,610.7 → 503.5 | 913 → 790 |

## OpenAPI Generator 7.26.0

The [Accounts and Catalog recipe](../../../../../README.md#generator-comparison) ran in the same Docker environment with OpenJDK 17.0.21.1. It used the [same candidate source](candidate/run.json) as the 25-SDK run and [the pinned generator JAR](../../../../commercial/results/2026-12-11/fixtures/manifest.json). Both generators processed the same synthetic inputs with three alternating fresh-process trials per pair. The elapsed time includes JVM or PHP startup. GNU time reports seconds at 10 ms resolution. PHP output passed syntax checks. The comparison excludes installed dependencies, SDK execution and network time.

| Contract | Generator | Wall (s) | Peak RSS (MiB) | PHP files | Package (KiB) |
| --- | --- | ---: | ---: | ---: | ---: |
| Accounts | SDK Generator 5 | 0.020 | 29.4 | 8 | 4.6 |
| Accounts | OpenAPI Generator 7.26.0 | 1.440 | 138.1 | 10 | 123.4 |
| Catalog | SDK Generator 5 | 0.020 | 29.5 | 8 | 4.8 |
| Catalog | OpenAPI Generator 7.26.0 | 1.430 | 138.2 | 10 | 125.9 |

[Raw generation trials](openapi.csv) · [Recipe, tools and input hashes](openapi-environment.json)

## Generated Frankfurter GET

Medians from 48 pairs with identical in-memory responses and account checks. Cold includes autoload and one call per account in a fresh request. Cold A/B includes both first calls. Warm measures time per call and incremental PHP peak for the whole 128-call batch. A/B alternates accounts in sequence. These figures exclude network latency.

| OPcache | Accounts | Phase | Wall (µs) | CPU (µs) | PHP peak (KiB) | Candidate faster |
| --- | --- | --- | ---: | ---: | ---: | ---: |
| On | A | Cold | 215.75 → 188.02 | 218.00 → 191.00 | 36.56 → 32.99 | 38/48 |
| On | A | Warm | 25.92 → 11.86 | 25.91 → 11.87 | 16.98 → 14.95 | 48/48 |
| On | A/B | Cold | 253.37 → 217.87 | 256.00 → 220.00 | 48.65 → 45.57 | 35/48 |
| On | A/B | Warm | 24.71 → 11.90 | 24.71 → 11.91 | 15.54 → 14.95 | 48/48 |
| Off | A | Cold | 3,238.64 → 2,764.65 | 3,241.00 → 2,768.00 | 1,170.22 → 922.60 | 46/48 |
| Off | A | Warm | 29.19 → 14.37 | 29.20 → 14.38 | 16.97 → 14.94 | 48/48 |
| Off | A/B | Cold | 3,289.14 → 2,703.99 | 3,292.00 → 2,706.00 | 1,168.66 → 924.44 | 48/48 |
| Off | A/B | Warm | 28.00 → 14.47 | 28.01 → 14.48 | 15.52 → 14.94 | 48/48 |

See [generation quartiles](paired.csv), [call quartiles](calls.csv), [paired CLI samples](paired/generation.jsonl) and [GET samples](paired/calls.jsonl). To recompute the CSV tables, run the report script with this directory, followed by the labels `base candidate paired`.
