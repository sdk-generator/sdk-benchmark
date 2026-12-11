<?php
declare(strict_types=1);

[, $cache, $manifest] = $argv;
$result = json_decode(file_get_contents($manifest), true, flags: JSON_THROW_ON_ERROR);
foreach ($result['files'] as $file) {
    if (glob($cache . '/*' . $file . '.bin') === []) {
        throw new RuntimeException("File cache did not warm $file");
    }
}
