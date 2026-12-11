<?php
declare(strict_types=1);

use GuzzleHttp\Client;
use GuzzleHttp\HandlerStack;
use GuzzleHttp\Promise\Create;
use GuzzleHttp\Psr7\Response;
use WikimediaSDK\Configuration;
use WikimediaSDK\Enums\AccessEnum;
use WikimediaSDK\Enums\Agent\ArticleByGranularityByStartByEndEnum;
use WikimediaSDK\Enums\Granularity\TypeByGranularityByStartByEndEnum;
use WikimediaSDK\PathParams\Metrics\Pageviews\PerArticle\ByProject\ByAccess\ByAgent\ByArticle\ByGranularity\ByStart\ByEnd;
use WikimediaSDK\Resources\Metrics\Pageviews\PerArticle\ByProject\ByAccess\ByAgent\ByArticle\ByGranularity\ByStart;

final class ColdProbe
{
    /** @var array<string, int> */
    public static array $phases = [];
    /** @var list<array{phase:string,class:string,ns:int,self_ns:int}> */
    public static array $autoloads = [];
    private static string $phase = 'other';
    private static array $children = [];

    public static function time(string $phase, Closure $work): mixed
    {
        $previous = self::$phase;
        self::$phase = $phase;
        $start = hrtime(true);
        try {
            return $work();
        } finally {
            self::$phases[$phase] = hrtime(true) - $start;
            self::$phase = $previous;
        }
    }

    public static function watch(Composer\Autoload\ClassLoader $loader): void
    {
        $loader->unregister();
        spl_autoload_register(static function (string $class) use ($loader): void {
            $depth = count(self::$children);
            self::$children[$depth] = 0;
            $phase = self::$phase;
            $start = hrtime(true);
            try {
                $loader->loadClass($class);
            } finally {
                $ns = hrtime(true) - $start;
                self::$autoloads[] = ['phase' => $phase, 'class' => $class, 'ns' => $ns, 'self_ns' => $ns - self::$children[$depth]];
                array_pop(self::$children);
                if ($depth > 0) {
                    self::$children[$depth - 1] += $ns;
                }
            }
        }, true, true);
    }
}

[, $directory, $responsePath, $pathMode, $profile] = $argv;
$loader = require "$directory/vendor/autoload.php";
if ($profile !== 'none') {
    if ($profile !== 'autoload') {
        $loader->addClassMap([SDKGenerator\Runtime\ApiClient::class => $profile]);
    }
    ColdProbe::watch($loader);
}
$responseBody = file_get_contents($responsePath);
$sent = json_decode($responseBody, true, flags: JSON_THROW_ON_ERROR);
$req = null;
$handler = static function ($request, $options) use (&$req, $responseBody) {
    $req = $request;
    return Create::promiseFor(new Response(200, ['Content-Type' => 'application/json'], $responseBody));
};
$http = new Client(['handler' => HandlerStack::create($handler)]);

$resource = ColdProbe::time('client setup', static function () use ($http): ByStart {
    $configuration = new Configuration();
    $configuration->httpClient = $http;
    return WikimediaSDK\Client::connect($configuration)->resource(ByStart::class);
});
$values = ['project' => 'en.wikipedia', 'access' => 'all-access', 'agent' => 'user', 'article' => 'Albert_Einstein',
            'granularity' => 'daily', 'start' => '20240101', 'end' => '20240131'];
$identifiers = ColdProbe::time('path parameters', static function () use ($values, $pathMode): ByEnd {
    if (is_subclass_of(ByEnd::class, SDKGenerator\Runtime\DTO::class)) {
        return new ByEnd((object) $values);
    }
    if ($pathMode === 'native') {
        return new ByEnd(
            access: AccessEnum::from($values['access']),
            agent: ArticleByGranularityByStartByEndEnum::from($values['agent']),
            article: $values['article'],
            end: $values['end'],
            granularity: TypeByGranularityByStartByEndEnum::from($values['granularity']),
            project: $values['project'],
            start: $values['start'],
        );
    }
    foreach ((new ReflectionMethod(ByEnd::class, '__construct'))->getParameters() as $parameter) {
        $type = $parameter->getType();
        foreach ($type instanceof ReflectionUnionType ? $type->getTypes() : [$type] as $option) {
            $name = $parameter->getName();
            if ($option instanceof ReflectionNamedType && enum_exists($option->getName()) && is_string($values[$name] ?? null)) {
                $values[$name] = $option->getName()::from($values[$name]);
            }
        }
    }
    return new ByEnd(...$values);
});
$answer = ColdProbe::time('first call', static fn () => $resource->getByEnd($identifiers));
$reading = json_decode((string) $answer, true, flags: JSON_THROW_ON_ERROR);
$headers = array_change_key_case($req->getHeaders(), CASE_LOWER);
ksort($headers);
$normalizedItems = array_map(static function (array $item): array {
    ksort($item);
    return $item;
}, $reading['items']);
$normalizedSent = array_map(static function (array $item): array {
    ksort($item);
    return $item;
}, $sent['items']);
if ($normalizedItems !== $normalizedSent) {
    throw new RuntimeException('Unexpected hydrated Wikimedia article-history fields.');
}
echo json_encode([
    'variant' => basename($directory), 'path_mode' => $pathMode, 'ns' => ColdProbe::$phases,
    'request' => [$req->getMethod(), (string) $req->getUri(), $headers, (string) $req->getBody()],
    'response_sha256' => hash('sha256', serialize($normalizedItems)),
    'autoload' => ColdProbe::$autoloads,
], JSON_THROW_ON_ERROR | JSON_UNESCAPED_SLASHES), PHP_EOL;
