<?php
declare(strict_types=1);

use GuzzleHttp\Client;
use GuzzleHttp\HandlerStack;
use GuzzleHttp\Promise\Create;
use GuzzleHttp\Psr7\Response;
use PokeApiSDK\Configuration;
use PokeApiSDK\Params\Query\Api\V2\Pokemon\Get;
use PokeApiSDK\Resources\Api\V2\Pokemon;

[, $directory, $fixture, $diagnostic] = $argv;
require "$directory/vendor/autoload.php";
$body = file_get_contents($fixture);
$expected = json_decode($body, true, flags: JSON_THROW_ON_ERROR);
$request = null;
$handler = static function ($outgoing, $options) use (&$request, $body) {
    $request = $outgoing;
    return Create::promiseFor(new Response(200, ['Content-Type' => 'application/json'], $body));
};
$http = new Client(['handler' => HandlerStack::create($handler)]);

$preloadStart = hrtime(true);
if ($diagnostic === 'load-decode') {
    class_exists(TypedArray\TypedArray::class);
    class_exists(SDKGenerator\Runtime\TypedArray::class);
    class_exists(SDKGenerator\Runtime\DTO::class);
    class_exists(SDKGenerator\Runtime\Hydrator::class);
}
$preload = hrtime(true) - $preloadStart;
$before = getrusage();
$start = hrtime(true);
$configuration = new Configuration();
$configuration->httpClient = $http;
$resource = PokeApiSDK\Client::connect($configuration)->resource(Pokemon::class);
$setup = hrtime(true);
$query = new Get(limit: 20);
$queryEnd = hrtime(true);
$result = $resource->get($query);
$end = hrtime(true);
$after = getrusage();
$rulesLoaded = class_exists(\TypedArray\Rules::class, false);
$wireLoaded = class_exists(\SDKGenerator\Runtime\Wire::class, false);

$actual = json_decode((string) $result, true, flags: JSON_THROW_ON_ERROR);
ksort($actual);
ksort($expected);
foreach ($expected['results'] as $index => &$item) {
    if (!isset($actual['results'][$index])) {
        throw new RuntimeException("Missing result at $index.");
    }
    ksort($item);
    ksort($actual['results'][$index]);
}
unset($item);
if ($actual !== $expected) {
    throw new RuntimeException('Unexpected paginated Pokémon response.');
}
$headers = array_change_key_case($request->getHeaders(), CASE_LOWER);
ksort($headers);
$identity = [$request->getMethod(), (string) $request->getUri(), $headers, (string) $request->getBody(), $actual];
if ($identity[0] !== 'GET' || !str_ends_with($identity[1], '/api/v2/pokemon/?limit=20')) {
    throw new RuntimeException('Unexpected list request: ' . $identity[1]);
}
$cpu = static fn (array $usage): int =>
    1_000_000 * ($usage['ru_utime.tv_sec'] + $usage['ru_stime.tv_sec'])
    + $usage['ru_utime.tv_usec'] + $usage['ru_stime.tv_usec'];

$row = [
    'wall_ns' => $end - $start,
    'cpu_us' => $cpu($after) - $cpu($before),
    'setup_ns' => $setup - $start,
    'query_ns' => $queryEnd - $setup,
    'first_ns' => $end - $queryEnd,
    'load_ns' => $preload,
    'identity' => hash('sha256', serialize($identity)),
    'count' => count($actual['results']),
    'rules_loaded' => $rulesLoaded,
    'wire_loaded' => $wireLoaded,
];
if (getenv('RECORD_FILES') === '1') {
    $row['files'] = get_included_files();
}
echo json_encode($row, JSON_THROW_ON_ERROR), PHP_EOL;
