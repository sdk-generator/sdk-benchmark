# Follow-up on PokeAPI, Casafari and Wikimedia

11 December 2026 · PHP 8.4.28 CLI · simulated HTTP with networking disabled

The [commercial rerun](../2026-12-11/REPORT.md) found warm slowdowns in PokeAPI and Casafari and a higher cold median for Wikimedia. This follow-up compares the published versions (generator 3.0.0, runtime 2.1.0, typed-array 1.4.1), the previous local candidate and the corrected local candidate. New and previous candidates have the same typed-array implementation, 78b2122. The corrected sources are generator 51a3f4a and runtime a94d9e3. The original branch integration used generator 7cc11bb and runtime acd66a1. The copied typed-array file uses CRLF. Its byte hash after normalizing line endings matches the published Git object of the candidate revision. [Measured source hashes](sources.sha256)

Each timed sample starts a new process. Docker was pinned to Linux CPU 6 on an Intel Core Ultra 9 275HX. Warm samples exclude startup and warm-up. Cold samples include setting up the client and path arguments and executing the first request. The same pinned contracts and response bodies were used. The order of variants rotates in paired blocks. Intervals are bootstrapped from 10,000 resampled blocks.

## PokeAPI

The Pokémon fixture has 1,189 move-version entries. Each has two nested object fields described by inline allOf schemas. The previous generator emitted a typed property but dispatched each JSON member through the generic property lookup and hydrator. That happened 2,378 times per response. The corrected emitter recognizes a concrete allOf DTO without a discriminator and emits the same constructor used for other plain named DTOs.

```php
'move_learn_method' => $value instanceof \stdClass
    ? $this->move_learn_method = new LearnMethodDTO($value)
    : parent::assignMember($name, $value),
```

The property setter and DTO constructor retain their validation. A value that is already an instance takes the existing fallback and retains its identity. Unsupported shapes still take the fallback, where they can be rejected.

| Warm per call, 40 paired blocks | Median |
| --- | ---: |
| Published | 3,428.4 µs |
| Previous candidate | 3,676.5 µs |
| Change model-list construction only | 3,587.9 µs |
| Direct allOf DTO assignment only | 2,556.7 µs |
| Both changes | 2,485.9 µs |

The selected direct assignment reduced warm wall time by 30.5% (95% interval 28.4–32.3%) versus the previous candidate. Changing list construction alone gave −2.4% with an interval of −5.4% to +0.8%. [Paired series 1](ablations/pokeapi-ablations-1/) · [Paired series 2](ablations/pokeapi-ablations-2/)

## Casafari

Each types response has 20 lists of names and 40 lists of countries, with 220 strings in total. The previous scalar fast path used array_all() with a PHP callback for each item. The runtime now checks each item in one loop using its exact PHP type.

```php
foreach ($value as $item) {
    if (get_debug_type($item) !== $type) {
        return null;
    }
}
```

The same shape check and fallback apply. The normal constructor still checks its rules on input. Response hydration still uses the trusted constructor once the types have been checked. In particular, an integer continues to be distinct from a float in this fast path.

| Warm per call, 50 paired blocks | Median |
| --- | ---: |
| Published | 108.0 µs |
| Previous candidate | 117.2 µs |
| Scalar loop | 107.7 µs |
| Reflection cache only | 114.1 µs |
| Scalar loop and reflection cache | 106.8 µs |

The scalar loop recovered 8.1% versus the previous candidate (95% interval 6.2–10.2%). The reflection cache alone gave −2.6%, with an interval of −4.9% to +1.5%. [Paired series](ablations/casafari-ablations-1/)

## Wikimedia

The previous commercial worker constructed candidate path arguments by reflecting on every constructor parameter and finding its enum type. The corrected worker uses the enum classes declared in the pinned SDK.

```php
$path = new ByEnd(
    access: AccessEnum::from('all-access'),
    agent: ArticleByGranularityByStartByEndEnum::from('user'),
    article: 'Albert_Einstein',
    end: '20240131',
    granularity: TypeByGranularityByStartByEndEnum::from('daily'),
    project: 'en.wikipedia',
    start: '20240101',
);
```

The instrumented probe located an initialization shift. In the previous candidate, the first request loads and compiles Hydrator, DTO and TypedArray during response decoding. In the published SDK, making the input DTO already loads part of that stack. The candidate therefore took about 0.48 ms more in the first call without OPcache and about 0.39 ms less to build path parameters, in the uninstrumented native control. Request preparation and the simulated transport have the same result.

| Native constructor, 72 paired blocks per mode | Published | Previous candidate | Change and 95% interval |
| --- | ---: | ---: | --- |
| OPcache off | 4.020 ms | 4.081 ms | +1.5% [−1.3%, +4.2%] |
| Warmed OPcache file cache | 1.752 ms | 1.719 ms | −1.9% [−5.0%, +1.4%] |

The native control checked the entire PSR-7 request and 31 article-history rows. A further native control with the corrected build produced 3.792 versus 3.841 ms without OPcache (+1.3%, interval −0.6% to +3.9%) and 1.671 versus 1.632 ms with file cache (−2.3%, interval −3.8% to +0.01%). In this control the earlier +7% slowdown is no longer reproduced. An experimental generated shortcut for inline item DTOs improved warm calls but gave an inconclusive cold result (3.930 → 3.855 ms, interval −3.8% to +1.3%). The selected change for this finding is the benchmark's use of the native constructor. [Native controls](wikimedia-native/) · [Inline item experiment](ablations/wikimedia-inline-1/)

## Integrated replay

| Case | Published | Previous candidate | Corrected | Change vs published (95% interval) |
| --- | ---: | ---: | ---: | --- |
| PokeAPI, one Pokémon, warm | 3.293 ms | 3.485 ms | 2.479 ms | -24.7% [-26.1%, -23.7%] |
| Casafari, types, warm | 105.750 µs | 112.000 µs | 105.700 µs | -0.0% [-2.8%, +2.6%] |
| Wikimedia, article history, cold | 4.210 ms | 4.135 ms | 4.200 ms | -0.2% [-8.8%, +6.5%] |
| PokeAPI, list of 20, cold | 3.880 ms | 3.995 ms | 4.080 ms | +5.2% [+1.1%, +7.9%] |

Two series of 16 paired blocks per scenario. The corrected SDK took 8.8% less time for a warm Stripe list of 50 without OPcache and 9.0% less with a warmed file cache. Stripe client plus first call was 4.180 ms versus OpenAPI Generator's 89.626 ms without OPcache, and 1.646 versus 15.172 ms with its cache. [Public samples 1](integrated-1/) · [Public samples 2](integrated-2/) · [Corrected versus published JSON](integrated-vs-released.json) · [Corrected versus previous candidate JSON](integrated-vs-candidate.json) · [Stripe cold samples](stripe-cold-final/) · [Stripe list samples](stripe-list-final/SUMMARY.md)

### PokeAPI list startup control

A [later cold-start study](../2026-12-11-pokeapi-list-cold/REPORT.md) confirmed and corrected the small residual slowdown in this workload.

The integrated run found a +5.2% cold result. The instrumented profile linked most of the extra time in decoding to loading PHP classes. Query construction and request preparation were faster in the candidate. A model-list construction experiment partially reduced that cold median. [Control samples](ablations/pokeapi-list-control/) · [Instrumented traces](ablations/pokeapi-list-instrumented.jsonl)

A separate 40-block native control in each mode reproduced the slowdown of the original integration without OPcache (4.086 → 4.299 ms, +5.2%, interval +0.3% to +8.4%). The corrected build measured 4.113 ms (+0.7%, interval −4.0% to +4.8%). With warmed file cache, the corrected build measured 1.613 ms versus 1.669 ms published. The experiment moving the typed-array rule methods to a lazily loaded class reduced the file parsed during startup by 25.8%. Its preliminary change against the previous candidate was −2.3% with an interval of −8.3% to +2.8%. The corrected build keeps the same typed-array source. [Original integration and native results](ablations/pokeapi-list-attribution/)

### Fern replay

Fern CLI 5.238.1 and PHP generator 2.31.5 reran the same PokeAPI contract and fixtures in 18 interleaved processes per SDK and scenario. For one Pokémon the warm medians were 2.553 ms for the corrected build, 7.845 ms for Fern and 6.733 ms for OpenAPI Generator. For a list of 20 they were 46.2, 63.4 and 54.0 µs. [Raw Fern replay](fern-final/)

## Verification and reproduction

The functional suite covered runtime 763 tests and 2,759 assertions, generator 840 tests and 4,622 assertions, PHPStan and the generated SDK smoke checks. The eight public scenarios also passed PSR-7 request and response-value parity across all three installed project variants. [Parity checks](parity/)

Use the [commercial replay instructions](../../README.md) with the pinned fixtures and package locks. PUBLIC_VARIANTS and PUBLIC_WORKLOADS let the runner alternate a chosen list of builds or operations. Summarize the samples with --compare followed by the baseline and treatment names. The [Wikimedia probe](../../wikimedia-probe/) uses the native public constructor and can split instrumented phases from uninstrumented samples.
