<?php

declare(strict_types=1);

[$script,$package,$runtime] = $argv;
$loader = require "$runtime/vendor/autoload.php";
$meta = json_decode(file_get_contents("$package/composer.json"), true, flags: JSON_THROW_ON_ERROR);
if (str_ends_with($runtime, 'rt4')) {
    if ($meta['require']['sdk-generator/sdk-runtime'] !== '^4.0'
        || $meta['require']['sdk-generator/typed-array'] !== '^2.0'
        || $meta['require']['sdk-generator/sdk-client'] !== '^0.2.0'
        || isset($meta['require']['sdk-generator/sdk-generator'])
        || str_contains(json_encode($meta['require']), 'dev-')) {
        throw new RuntimeException("Unexpected production dependencies");
    }
}
foreach ($meta['autoload']['psr-4'] as $prefix => $dir) {
    $base = "$package/".rtrim($dir, '/').'/';
    $loader->addPsr4($prefix, $base);
    $count = 0;
    foreach (new RecursiveIteratorIterator(new RecursiveDirectoryIterator($base)) as $file) {
        if (!$file->isFile() || $file->getExtension() !== 'php') {
            continue;
        }
        $fqcn = $prefix . str_replace('/', '\\', substr($file->getPathname(), strlen($base), -4));
        if (!class_exists($fqcn) && !interface_exists($fqcn) && !trait_exists($fqcn)) {
            throw new RuntimeException("Expected $fqcn in $file");
        }
        $rc = new ReflectionClass($fqcn);
        if ($rc->getName() !== $fqcn || $rc->getFileName() !== $file->getPathname()) {
            throw new RuntimeException("Mismatched registration for $fqcn");
        }
        if (str_ends_with($runtime, 'rt4')) {
            foreach ($rc->getAttributes() as $a) {
                $a->newInstance();
            }
            foreach ($rc->getProperties() as $field) {
                if ($field->getDeclaringClass()->getName() !== $fqcn) {
                    continue;
                }
                foreach ($field->getAttributes() as $a) {
                    $a->newInstance();
                }
                verifyType($field->getType(), $fqcn);
            }
            foreach ($rc->getMethods(ReflectionMethod::IS_PUBLIC) as $m) {
                if ($m->getDeclaringClass()->getName() !== $fqcn) {
                    continue;
                }
                verifyType($m->getReturnType(), $fqcn);
                foreach ($m->getParameters() as $p) {
                    verifyType($p->getType(), $fqcn);
                }
            }
        }
        ++$count;
    }
    echo "$count classes loaded\n";
}
function verifyType(?ReflectionType $t, string $owner): void
{
    if ($t instanceof ReflectionUnionType || $t instanceof ReflectionIntersectionType) {
        foreach ($t->getTypes() as $item) {
            verifyType($item, $owner);
        }
    } elseif ($t instanceof ReflectionNamedType && !$t->isBuiltin()) {
        $name = $t->getName();
        if (!in_array($name, ['self','parent','static'], true) && !class_exists($name) && !interface_exists($name)) {
            throw new RuntimeException("Unresolved type $name in $owner");
        }
    }
}
