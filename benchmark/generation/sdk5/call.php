<?php

declare(strict_types=1);

use GuzzleHttp\Psr7\Response;
use Psr\Http\Client\ClientInterface;
use Psr\Http\Message\{RequestInterface, ResponseInterface};
use SDKClient\Transport\Transport;
use SDKRuntime\{Connector, Request\Headers};
use FrankfurterSDK\{Configuration, Latest, FrankfurterAPISDK, Resources\Latest as Resource};
use FrankfurterSDK\Api\LatestApi;

function verify(bool $condition, string $test): void
{
    if (!$condition) {
        throw new RuntimeException($test);
    }
}

function fixture(RequestInterface $request): ResponseInterface
{
    verify($request->getMethod() === 'GET', 'verb');
    verify((string)$request->getUri() === 'https://rates.example.test/v1/latest', (string)$request->getUri());
    $amount = match ($request->getHeaderLine('X-Account')) {
        'A' => '1.04',
        'B' => '1.07',
    };
    return new Response(
        200,
        ['Content-Type' => 'application/json'],
        '{"amount":1,"base":"EUR","date":"2026-01-08","rates":{"USD":'.$amount.',"GBP":0.83}}'
    );
}

function cpu(): int
{
    $r = getrusage();
    return ($r['ru_utime.tv_sec'] + $r['ru_stime.tv_sec']) * 1000000 + $r['ru_utime.tv_usec'] + $r['ru_stime.tv_usec'];
}

function connect(string $account, bool $current, bool $alt): object
{
    $url = 'https://rates.example.test/v1';
    if ($current) {
        $transport = new class () implements Transport {
            public function send(RequestInterface $request, bool $stream = false): ResponseInterface
            {
                return fixture($request);
            }
        };
        $conn = new Connector($url, http_errors:true, headers:new Headers(['X-Account' => $account]), transport:$transport);
        if (!$alt) {
            FrankfurterSDK\FrankfurterSDK::connect($conn);
        }
        return $conn;
    }
    $config = new Configuration();
    $config->baseUrl = $url;
    $config->headers = ['X-Account' => $account];
    $config->httpClient = new class () implements ClientInterface {
        public function sendRequest(RequestInterface $request): ResponseInterface
        {
            return fixture($request);
        }
    };
    if (!$alt) {
        FrankfurterAPISDK::configure($config);
        return $config;
    }
    return Resource::connect($config);
}

function measure(string $version, bool $alt, int $iterations, int $opcache): array
{
    $current = $version === 'v5';
    $runtime = $current ? 'rt4' : 'rt3';
    $dir = __DIR__."/$version";
    $expected = [1.04,1.07];
    $clients = [];
    verify((int)ini_get('opcache.enable') === $opcache && ini_get('opcache.jit') === 'disable', 'configuration');
    verify(!class_exists('FrankfurterSDK\\Configuration', false) && !class_exists('SDKRuntime\\Connector', false), 'isolation');
    $result = [];
    foreach (['cold' => 1 + (int)$alt,'prime' => 8,'warm' => $iterations] as $phase => $count) {
        gc_collect_cycles();
        $memory = memory_get_usage(false);
        $startCpu = cpu();
        memory_reset_peak_usage();
        $now = hrtime(true);
        if ($phase === 'cold') {
            $loader = require __DIR__."/$runtime/vendor/autoload.php";
            $loader->addPsr4("FrankfurterSDK\\", $dir.'/src');
            $clients[0] = connect('A', $current, $alt);
            if ($alt) {
                $clients[1] = connect('B', $current, $alt);
            }
        }
        for ($i = 0;$i < $count;++$i) {
            $index = (int)$alt & $i;
            $rates = $current ? ($alt ? LatestApi::get(connector:$clients[$index]) : LatestApi::get())
                : ($alt ? $clients[$index]->get() : Latest::get());
            verify($rates->date === '2026-01-08' && $rates->base->value === 'EUR'
                && $rates->rates['USD'] === $expected[$index] && $rates->rates['GBP'] === 0.83, 'response mismatch');
            unset($rates);
        }
        $stop = hrtime(true);
        $peak = memory_get_peak_usage(false);
        $usec = cpu() - $startCpu;
        if ($phase === 'prime') {
            continue;
        }
        $div = $phase === 'cold' ? 1 : $count;
        $result[$phase] = ['elapsed_us' => ($stop - $now) / (1000 * $div),'cpu_us' => $usec / $div,'peak_bytes' => $peak - $memory];
    }
    $class = $current ? LatestApi::class : Latest::class;
    $file = (new ReflectionClass($class))->getFileName();
    verify(str_starts_with($file, $dir.'/src/'), 'source');
    verify(opcache_is_script_cached($file) === (bool)$opcache, 'bytecode cache');
    return $result;
}
try {
    if (isset($_GET['ready'])) {
        echo 'ready';
        exit;
    }
    echo json_encode(measure($_GET['version'], (bool)$_GET['alt'], (int)$_GET['iterations'], (int)$_GET['opcache']), JSON_THROW_ON_ERROR);
} catch (Throwable $e) {
    http_response_code(500);
    echo (string)$e;
}
