# Typed-array benchmark

This microbenchmark measures how long [typed-array](https://github.com/sdk-generator/typed-array) takes to build collections and to call `append()`, `offsetSet()` and `accepts()`. It includes a native `ArrayObject` and a hand-written integer check for comparison. Construction runs at 5, 100 and 10,000 elements. Each operation reports the fastest of five warmed runs in microseconds per call.

## Run locally

Use PHP 8.0 or later and Composer. In the typed-array checkout at the revision you want to measure, run `composer install --no-dev` to create its autoloader. From the root of this repository, run:

```sh
php typed-array/bench.php /path/to/typed-array/vendor/autoload.php
```

For the historical comparison reported in the [typed-array changelog](https://github.com/sdk-generator/typed-array/blob/master/CHANGELOG.md#130--2026-11-23), prepare separate typed-array checkouts at tags `1.2.0` and `1.3.0`. Run the command once per checkout with the same PHP binary, options and machine, passing the corresponding autoloader each time. The `IntegerArray` construction rows give the comparison for each input size.
