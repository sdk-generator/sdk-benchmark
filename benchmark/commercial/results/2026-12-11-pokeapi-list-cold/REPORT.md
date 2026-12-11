# PokeAPI list startup, 2026-12-11

## Measurement

The workload is the first GET /api/v2/pokemon/?limit=20 call, including native client and query construction. The duration excludes PHP startup, Composer bootstrap, preparation of the simulated transport and verification of the full response. The Docker network was disabled. The fixture, request headers and body and all 20 items were checked in each sample. Every sample started a new PHP 8.4.28 CLI process. The CPU was pinned and variant positions balanced within each series. Intervals use 10,000 paired block resamples stratified by series.

| Build label | Source |
| --- | --- |
| Published | generator 3.0.0, runtime 2.1.0, typed-array 1.4.1 |
| Integration | generator 7cc11bb, runtime acd66a1, typed-array 78b2122 |
| Previous candidate | generator dc9b58b, runtime eeb9886, typed-array 78b2122 |
| Rules only | previous candidate with internal lazy validation of rules |
| Final | generator c28cd0f, runtime ba529e9, typed-array 3f13b5f |

## Where the time went

Across two initial series and 324 blocks, the previous candidate took 3.946 ms without OPcache versus 3.867 ms published, +2.04% (95% interval +1.40% to +2.73%). CPU time differed in the same direction. Building native query parameters was faster (318 → 193 µs), while the first call after constructing them was slower (2,977 → 3,199 µs). Phase medians are reported independently. [Raw series 1](native-1/) · [Raw series 2](native-2/) · [Pooled bootstrap](native-plain-summary.json)

Both SDKs directly hydrate the 20 results and construct a typed collection:

```php
$items = Hydrator::models($value, Summary::class);
$this->results = new SummaryArray($items);
```

The response has no collection rules. The first collection load in the previous candidate parsed the optional rule implementation alongside the type and storage code. In a separate test, explicitly autoloading the decode classes before timing moved the difference outside the interval: the candidate took 3.119 ms versus 3.140 ms published after preload. The preload itself cost 770 versus 647 µs. This transfers work and is a diagnostic control. [Paired preload control](loading/) · [Preload summary](loading-load-decode-summary.json)

## The two changes

### Collection rules

The constructor still validates the declared type. The internal rule validator loads when rules are present, including for mutations. The rule logic lives in Rules.php and keeps the existing exceptions and constraints.

```php
if ($this->item_rules !== [] || $this->array_rules !== []) {
    Rules::checkDeclarations($this->item_rules, $this->array_rules);
}
```

Two series with 240 paired blocks measured 3.939 ms for the previous candidate and 3.791 ms for the lazy rule variant (−3.77%, 95% interval −4.52% to −2.86%). A byte-identical clone and an LF-only clone both stayed within the timing variation. The staged source file loaded by all collections shrank from 28,422 to 21,088 bytes in LF form. [Controlled comparison](ablations-summary.json)

### Parameters with identity wire names

The generated class already knows if a field emits the Wire attribute. It marks a query, header or cookie parameter group with no such attributes. The default retains resolution for manually written and older generated classes and for any class with aliases.

```php
protected const bool USES_WIRE_ATTRIBUTES = false;
```

The runtime uses the one set of initialized fields:

```php
$values = static::USES_WIRE_ATTRIBUTES
    ? $this->wireValues()
    : $this->initializedProperties();
```

On top of the rule split, the wire hint reduced 3.853 to 3.791 ms (−1.59%, 95% interval −2.50% to −0.47%) in 240 blocks. The separate type-recheck experiment had a smaller wall-time effect and its CPU interval included zero. [Tail ablations](tail-summary.json)

## Final repeat

| Mode, 324 blocks each | Published | Previous candidate | Final | Final vs published (95% interval) |
| --- | ---: | ---: | ---: | --- |
| OPcache off | 3.845 ms | 3.922 ms | 3.799 ms | −1.21% [−2.03%, −0.53%] |
| Warmed OPcache file cache | 1.587 ms | 1.570 ms | 1.551 ms | −2.23% [−3.16%, −1.14%] |

The final SDK recovered 123 µs versus the previous candidate without OPcache. Across the two modes the 1,944 processes produced the same request and full response. In all 648 final processes, Rules and Wire stayed unloaded through the first result. Verification of the DTO serialization happens after the timed interval. [Final series 1](fixed-1/) · [Final series 2](fixed-2/) · [Plain results](fixed-plain-summary.json) · [File cache results](fixed-file-cache-summary.json) · [Fixed SDK lockfile](fixed-composer.lock)

Typed-array passed 77 tests and 4,296 assertions. The lazy-loading smoke verified that a rule-free collection does not load Rules and that a length-constrained collection still rejects invalid values. Runtime passed 764 tests and 2,761 assertions. The generator passed 841 tests and 4,632 assertions, along with PHPStan and the 50 generated SDK checks.

## Reproduce

Use the [commercial replay setup](../../README.md) to generate and install the pinned PokeAPI SDKs on a Linux-native work volume. The paths used by this probe are /bench/commercial/pokeapi/released, /bench/commercial/pokeapi/corrected and /bench/commercial/pokeapi/fixed. Set COLD_FIXTURE to the archived [PokeAPI list response](../2026-12-11/fixtures/pokeapi/answers/list.json) if it is stored elsewhere. The generator and runtime in the final SDK were installed from local path repositories with production dependencies only.

```sh
COLD_VARIANTS='released corrected fixed' bash benchmark/commercial/pokeapi-list-cold/run.sh /out/series-1 162
COLD_VARIANTS='fixed corrected released' bash benchmark/commercial/pokeapi-list-cold/run.sh /out/series-2 162
python3 benchmark/commercial/pokeapi-list-cold/summarize.py /out/series-1/plain.jsonl /out/series-2/plain.jsonl
```

[Benchmark driver and assertions](../../pokeapi-list-cold/) · [Previous follow-up and fixture provenance](../2026-12-11-regression-followup/REPORT.md)
