<?php
declare(strict_types=1);

// Same Stripe call, response and PSR-18/Guzzle path as competitors/stripe-call.php.
$entry = hrtime(true);
[, $autoload, $verify, $iterations] = $argv;
$verify = $verify === 'verify';
$iterations = (int) $iterations;

$composerStart = hrtime(true);
require $autoload;
$composer = hrtime(true) - $composerStart;
$counts = ['composer' => count(get_included_files())];

$mockStart = hrtime(true);
$body = json_encode([
    'object' => 'list', 'has_more' => false, 'url' => '/v1/customers',
    'data' => array_map(static fn (int $id): array => [
        'id' => "cus_$id", 'object' => 'customer', 'created' => 1700000000, 'livemode' => false,
        'email' => "client$id@example.test", 'name' => "Customer $id", 'metadata' => (object) ['a' => 'b'], 'balance' => 0,
    ], range(1, 50)),
], JSON_THROW_ON_ERROR);
$requests = [];
$handler = static function ($request, $options) use ($body, $verify, &$requests) {
    if ($verify) {
        $headers = array_change_key_case($request->getHeaders(), CASE_LOWER);
        ksort($headers);
        $requests[] = [
            'method' => $request->getMethod(),
            'uri' => (string) $request->getUri(),
            'protocol' => $request->getProtocolVersion(),
            'headers' => $headers,
            'body' => (string) $request->getBody(),
        ];
    }
    return GuzzleHttp\Promise\Create::promiseFor(
        new GuzzleHttp\Psr7\Response(200, ['Content-Type' => 'application/json'], $body)
    );
};
$http = new GuzzleHttp\Client(['handler' => GuzzleHttp\HandlerStack::create($handler)]);
$mock = hrtime(true) - $mockStart;
$counts['mock'] = count(get_included_files());
$beforeClientMemory = memory_get_usage();

$clientStart = hrtime(true);
$config = new StripeSDK\Configuration();
$config->baseUrl = 'https://api.stripe.test';
$config->httpClient = $http;
$config->securityCredentials = new SDKGenerator\Runtime\Security\SecurityCredentials(['bearerAuth' => 'sk_test_x']);
$api = StripeSDK\Client::connect($config)->resource(StripeSDK\Resources\V1\Customers::class);
$client = hrtime(true) - $clientStart;
$counts['client'] = count(get_included_files());
$clientMemory = memory_get_usage();

$call = str_contains($autoload, '/sdk/A/')
    ? static fn () => $api->get(new StripeSDK\GetParams\V1\Customers((object) ['limit' => 50]))
    : static fn () => $api->get(query: new StripeSDK\Params\Query\V1\Customers\Get(limit: 50));
$firstStart = hrtime(true);
$first = $call();
$firstEnd = hrtime(true);
$firstTime = $firstEnd - $firstStart;
$counts['first'] = count(get_included_files());
$firstMemory = memory_get_usage();

$secondStart = hrtime(true);
$second = $call();
$secondTime = hrtime(true) - $secondStart;
$counts['second'] = count(get_included_files());

$warmStart = hrtime(true);
for ($i = 0; $i < $iterations; $i++) {
    $last = $call();
}
$warm = hrtime(true) - $warmStart;
$counts['warm'] = count(get_included_files());
$peak = memory_get_peak_usage();
$peakAllocated = memory_get_peak_usage(true);
$rss = getrusage()['ru_maxrss'];

function inspectCustomer(object $result): array
{
    if (count($result->data) !== 50 || $result->has_more !== false || $result->url !== '/v1/customers') {
        throw new RuntimeException('Unexpected customer list');
    }
    $values = [];
    foreach ($result->data as $index => $customer) {
        $id = $index + 1;
        if ($customer->id !== "cus_$id" || $customer->email !== "client$id@example.test"
            || $customer->name !== "Customer $id" || $customer->livemode !== false
            || $customer->created !== 1700000000 || $customer->balance !== 0
            || $customer->metadata->getArrayCopy() !== ['a' => 'b']) {
            throw new RuntimeException('Unexpected customer at index ' . $index);
        }
        $values[] = [$customer->id, $customer->email, $customer->name, $customer->livemode];
    }
    return ['rows' => $values, 'url' => $result->url];
}

$hydrated = inspectCustomer($first);
inspectCustomer($second);
inspectCustomer($last);
$result = [
    'entry_ns' => $entry,
    'first_end_ns' => $firstEnd,
    'composer_ns' => $composer,
    'mock_ns' => $mock,
    'client_ns' => $client,
    'first_ns' => $firstTime,
    'second_ns' => $secondTime,
    'warm_ns' => $warm,
    'warm_calls' => $iterations,
    'client_retained_bytes' => $clientMemory - $beforeClientMemory,
    'first_retained_bytes' => $firstMemory - $clientMemory,
    'peak_php_bytes' => $peak,
    'peak_php_allocated_bytes' => $peakAllocated,
    'max_rss_kib' => $rss,
    'included_files' => $counts,
];
if ($verify) {
    if (count($requests) !== $iterations + 2 || count(array_unique(array_map(serialize(...), $requests))) !== 1) {
        throw new RuntimeException('Expected an identical request on every call.');
    }
    $request = $requests[0];
    if ($request['method'] !== 'GET' || $request['uri'] !== 'https://api.stripe.test/v1/customers?limit=50'
        || $request['body'] !== '' || ($request['headers']['authorization'] ?? []) !== ['Bearer sk_test_x']) {
        throw new RuntimeException('Unexpected HTTP request: ' . json_encode($request, JSON_THROW_ON_ERROR));
    }
    $result += [
        'request' => $request,
        'hydrated' => $hydrated,
        'fixture_sha256' => hash('sha256', $body),
        'files' => get_included_files(),
    ];
}
echo json_encode($result, JSON_THROW_ON_ERROR), PHP_EOL;
