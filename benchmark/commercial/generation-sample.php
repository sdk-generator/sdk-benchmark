<?php
declare(strict_types=1);

// Run a single generator subprocess and report the Linux resource usage of its children.
[, $variant, $spec, $block] = $argv;
$command = array_slice($argv, 4);
$started = hrtime(true);
$process = proc_open($command, [1 => ['file', '/dev/null', 'w'], 2 => STDERR], $pipes);
if ($process === false || proc_close($process) !== 0) {
    throw new RuntimeException("Generation failed for $variant/$spec.");
}
$usage = getrusage(1);
$cpu = $usage['ru_utime.tv_sec'] + $usage['ru_stime.tv_sec']
    + ($usage['ru_utime.tv_usec'] + $usage['ru_stime.tv_usec']) / 1e6;
echo json_encode([
    'variant' => $variant,
    'spec' => $spec,
    'block' => (int) $block,
    'wall_s' => (hrtime(true) - $started) / 1e9,
    'cpu_s' => $cpu,
    'rss_peak_kib' => $usage['ru_maxrss'],
], JSON_THROW_ON_ERROR), PHP_EOL;
