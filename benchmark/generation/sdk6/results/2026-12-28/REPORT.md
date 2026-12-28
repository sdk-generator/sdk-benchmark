# SDK Generator 6.0.0 on 25 PHP SDKs

28 December 2026 · [Reproduction](../../README.md) · [Raw samples](generation.jsonl) · [Per-package medians](generation.csv) · [Totals](summary.json)

[SDK Generator 6.0.0](https://github.com/sdk-generator/sdk-generator/tree/v6.0.0) generated **3,989 operations across 25 packages in a median of 7.521 seconds** per complete pass. All 25 packages produced byte-identical output across five passes. Their generated packages contained 27,607 PHP files and occupied 16,674,962 bytes including the generated manifests and READMEs, before installing dependencies.

Each pass ran 25 CLI commands in sequence. The elapsed time below sums those commands and excludes input staging and checks between commands. Total elapsed time ranged from 7.149 to 8.492 seconds. Median CPU time per pass was 7.479 seconds. The highest single-process peak resident set size was 151,664 KiB, measured while generating Infobip.

## Five passes

| Pass | Order | Elapsed (ms) | CPU (ms) | Largest process peak RSS (KiB) |
| ---: | --- | ---: | ---: | ---: |
| 1 | Forward | 7,231.037 | 7,178.912 | 151,196 |
| 2 | Reverse | 7,148.548 | 7,093.310 | 151,604 |
| 3 | Forward | 7,520.714 | 7,478.864 | 151,256 |
| 4 | Reverse | 8,491.988 | 8,426.643 | 151,664 |
| 5 | Forward | 7,980.685 | 7,896.635 | 151,024 |

## Individual SDKs

Each time and RSS value is the median of five measurements for that SDK. Package sizes count actual file contents. The median for a complete pass is computed from the five pass totals.

| SDK | Operations | PHP files | Bytes | Elapsed (ms) | CPU (ms) | Peak RSS (KiB) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| [restb-sdk](https://github.com/sdk-generator/restb-sdk/tree/v0.5.0) | 4 | 10 | 6,777 | 38.183 | 37.921 | 31,268 |
| [frankfurter-sdk](https://github.com/sdk-generator/frankfurter-sdk/tree/v0.5.0) | 5 | 26 | 12,780 | 47.098 | 46.841 | 32,520 |
| [nager-date-sdk](https://github.com/sdk-generator/nager-date-sdk/tree/v0.5.0) | 6 | 23 | 12,353 | 38.950 | 38.615 | 31,136 |
| [themealdb-sdk](https://github.com/sdk-generator/themealdb-sdk/tree/v0.5.0) | 6 | 18 | 12,439 | 44.239 | 43.903 | 32,088 |
| [spaceflight-news-sdk](https://github.com/sdk-generator/spaceflight-news-sdk/tree/v0.6.0) | 7 | 34 | 19,113 | 41.734 | 41.541 | 31,640 |
| [rick-and-morty-sdk](https://github.com/sdk-generator/rick-and-morty-sdk/tree/v0.5.0) | 8 | 36 | 16,065 | 45.550 | 45.169 | 31,964 |
| [dog-ceo-sdk](https://github.com/sdk-generator/dog-ceo-sdk/tree/v0.5.0) | 11 | 15 | 10,829 | 45.596 | 45.051 | 32,040 |
| [trustpilot-sdk](https://github.com/sdk-generator/trustpilot-sdk/tree/v0.5.0) | 11 | 50 | 25,432 | 47.761 | 45.728 | 31,440 |
| [catastro-sdk](https://github.com/sdk-generator/catastro-sdk/tree/v0.5.0) | 16 | 56 | 25,507 | 45.917 | 41.764 | 31,544 |
| [uda-sdk](https://github.com/sdk-generator/uda-sdk/tree/v0.7.0) | 17 | 69 | 44,120 | 60.816 | 60.373 | 33,676 |
| [aplazame-sdk](https://github.com/sdk-generator/aplazame-sdk/tree/v0.5.0) | 23 | 71 | 39,853 | 46.794 | 46.317 | 32,036 |
| [floorfy-sdk](https://github.com/sdk-generator/floorfy-sdk/tree/v0.5.0) | 26 | 141 | 58,391 | 59.882 | 59.523 | 32,148 |
| [neutrinoapi-sdk](https://github.com/sdk-generator/neutrinoapi-sdk/tree/v0.5.0) | 27 | 88 | 68,480 | 59.626 | 54.347 | 32,936 |
| [casafari-sdk](https://github.com/sdk-generator/casafari-sdk/tree/v0.12.0) | 46 | 762 | 400,681 | 159.214 | 158.485 | 38,888 |
| [elife-sdk](https://github.com/sdk-generator/elife-sdk/tree/v0.5.0) | 48 | 669 | 383,334 | 363.937 | 361.956 | 56,620 |
| [mollie-sdk](https://github.com/sdk-generator/mollie-sdk/tree/v0.5.0) | 61 | 191 | 106,692 | 96.329 | 93.878 | 35,428 |
| [deepl-sdk](https://github.com/sdk-generator/deepl-sdk/tree/v0.6.0) | 66 | 519 | 295,354 | 283.011 | 281.939 | 45,052 |
| [sendbird-sdk](https://github.com/sdk-generator/sendbird-sdk/tree/v0.6.0) | 92 | 365 | 199,306 | 160.954 | 159.936 | 37,344 |
| [gocardless-sdk](https://github.com/sdk-generator/gocardless-sdk/tree/v0.7.0) | 139 | 1,565 | 683,695 | 239.165 | 237.411 | 46,328 |
| [mailjet-sdk](https://github.com/sdk-generator/mailjet-sdk/tree/v0.5.0) | 151 | 652 | 347,117 | 344.305 | 343.781 | 46,832 |
| [marketo-sdk](https://github.com/sdk-generator/marketo-sdk/tree/v0.5.0) | 381 | 1,342 | 686,086 | 230.264 | 228.181 | 43,744 |
| [sendgrid-sdk](https://github.com/sdk-generator/sendgrid-sdk/tree/v0.6.0) | 391 | 2,327 | 1,053,296 | 466.077 | 461.618 | 53,492 |
| [stripe-sdk](https://github.com/sdk-generator/stripe-sdk/tree/v0.6.0) | 612 | 7,329 | 3,881,030 | 1,311.004 | 1,305.116 | 106,596 |
| [commercetools-sdk](https://github.com/sdk-generator/commercetools-sdk/tree/v0.6.0) | 834 | 4,618 | 4,152,405 | 1,627.329 | 1,622.592 | 96,152 |
| [infobip-sdk](https://github.com/sdk-generator/infobip-sdk/tree/v0.7.0) | 1,001 | 6,631 | 4,133,827 | 1,620.881 | 1,595.629 | 151,256 |

## What the measurements cover

The [25 selected contracts](https://github.com/sdk-generator/sdk-generator/blob/v6.0.0/docs/CAPABILITIES.md#contracts-used-for-the-25-package-comparison) use OpenAPI, Swagger, RAML, Postman and HAR. Each generated package matched the expected HTTP methods and paths. The [coverage inventory](https://github.com/sdk-generator/sdk-generator/blob/v6.0.0/docs/OPERATION_COVERAGE.md) lists additional routes in provider references. These checks cover generation and route identity. Service responses, authentication, installed size and runtime performance need separate tests.

The [environment](environment.json) used PHP 8.5.13 on Linux in Docker, with two logical CPUs available on an Intel Core Ultra 9 275HX. Each command started a new PHP process with CLI OPcache and JIT disabled. We ran the [manifest](contracts.json) in ascending operation count on odd passes and in reverse order on even passes. The host filesystem cache remained available across runs.

Elapsed time includes process startup, parsing, generation, PHP syntax checks and the final rename. The parent measured wall time with a monotonic clock and CPU time from user and system time reported by Linux `wait4`. GNU time reported each process's maximum resident set size, including PHP and native memory. Inputs and dependencies were staged before timing. Output checks, cleanup and dependency installation were outside the timed interval.

The measured CLI identified itself as version 6.0.0. Its `src` and `bin` directory fingerprints are in the environment record. Five passes describe this machine and workload. Earlier comparisons used different builds and measurement protocols, so these numbers alone cannot establish a speedup or regression.
