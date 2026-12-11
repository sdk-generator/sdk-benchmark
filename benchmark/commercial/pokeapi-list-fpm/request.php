<?php
declare(strict_types=1);

$variant = $_GET['variant'] ?? '';
if (!in_array($variant, ['released', 'release-build'], true)) {
    http_response_code(400);
    exit;
}
$sdkPath = $_SERVER['BENCH_SDKS'] . "/$variant";
$fixture = $_SERVER['BENCH_FIXTURE'];
$preflight = ($_GET['preflight'] ?? '') === '1';

$opcacheBefore = opcache_get_status(false);
putenv('RECORD_FILES=' . (int) $preflight);
$argv = [__FILE__, $sdkPath, $fixture, 'none'];
ob_start();
require __DIR__ . '/../pokeapi-list-cold/cold.php';
$row = json_decode(ob_get_clean(), true, flags: JSON_THROW_ON_ERROR);
$opcacheAfter = opcache_get_status($preflight);

$row['sapi'] = PHP_SAPI;
$row['pid'] = getmypid();
$row['opcache'] = $opcacheAfter === false ? false : [
    'hits' => $opcacheAfter['opcache_statistics']['hits'] - $opcacheBefore['opcache_statistics']['hits'],
    'misses' => $opcacheAfter['opcache_statistics']['misses'] - $opcacheBefore['opcache_statistics']['misses'],
    'cached_scripts' => $opcacheAfter['opcache_statistics']['num_cached_scripts'],
    'cache_full' => $opcacheAfter['cache_full'],
    'restart_pending' => $opcacheAfter['restart_pending'],
];
if ($preflight) {
    $row['settings'] = array_intersect_key(ini_get_all(null, false), array_flip([
        'opcache.enable', 'opcache.jit', 'opcache.preload', 'opcache.file_cache', 'opcache.file_cache_only',
    ]));
}
if ($preflight && $opcacheAfter !== false) {
    $sdkFiles = array_filter($row['files'], static fn (string $file): bool => str_starts_with($file, "$sdkPath/"));
    $row['sdk_files'] = count($sdkFiles);
    $row['uncached_sdk_files'] = array_values(array_diff($sdkFiles, array_keys($opcacheAfter['scripts'])));
}

header('Content-Type: application/json');
echo json_encode($row, JSON_THROW_ON_ERROR), PHP_EOL;
