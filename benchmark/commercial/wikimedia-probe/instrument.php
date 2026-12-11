<?php
declare(strict_types=1);

[, $runtimeSource, $output] = $argv;
$source = file_get_contents("$runtimeSource/src/ApiClient.php");
foreach ([
    'Operation::fromArray($spec);' =>
        '\ColdProbe::time("operation", static fn () => Operation::fromArray($spec));',
    'InputBuilder::separate($path, $body, $query, $headers, $cookies)' =>
        '\ColdProbe::time("input", static fn () => InputBuilder::separate($path, $body, $query, $headers, $cookies))',
    'RequestBuilder::build($spec, $input)' =>
        '\ColdProbe::time("request preparation", static fn () => RequestBuilder::build($spec, $input))',
    '$this->exchange($spec, $url, $request, $security)' =>
        '\ColdProbe::time("transport", fn () => $this->exchange($spec, $url, $request, $security))',
    'return self::outcome($spec, $response);' =>
        'return \ColdProbe::time("response classification", static fn () => self::outcome($spec, $response));',
    'ResponseDecoder::decode($spec, $outcome)' =>
        '\ColdProbe::time("response decoding", static fn () => ResponseDecoder::decode($spec, $outcome))',
] as $anchor => $replace) {
    if ($anchor === 'Operation::fromArray($spec);') {
        $anchor = '??= ' . $anchor;
        $replace = '??= ' . $replace;
    }
    $source = str_replace($anchor, $replace, $source, $count);
    if ($count !== 1) {
        throw new RuntimeException("Expected one anchor: $anchor");
    }
}
file_put_contents($output, $source);
