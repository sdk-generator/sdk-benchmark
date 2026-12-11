#!/usr/bin/env python3
"""Summarize paired commercial benchmark samples from replay.sh."""
import argparse
import json
from pathlib import Path
import random
from statistics import median, quantiles


def read_blocks(paths):
    blocks = {}
    for series, path in enumerate(paths):
        for line in path.read_text(encoding="utf-8").splitlines():
            row = json.loads(line)
            block = blocks.setdefault((series, row["block"]), {})
            variant = row["variant"]
            if variant in block:
                raise ValueError(f"{path}: unexpected or repeated sample {variant}")
            block[variant] = row
    variants = set(next(iter(blocks.values()), {}))
    if len(variants) < 2 or any(set(block) != variants for block in blocks.values()):
        raise ValueError(f"Incomplete paired blocks: {paths}")
    return list(blocks.values())


def elapsed(row):
    return sum(row[key] for key in ("init_ms", "first_ms"))


def estimate(blocks, metric, before="released", after="candidate"):
    readings = {
        variant: [metric(block[variant]) for block in blocks] for variant in blocks[0]
    }
    observed = {variant: median(samples) for variant, samples in readings.items()}
    reference, treatment = readings[before], readings[after]

    rng = random.Random(20261211)
    changes = []
    for _ in range(10_000):
        indices = rng.choices(range(len(blocks)), k=len(blocks))
        old = median(reference[i] for i in indices)
        new = median(treatment[i] for i in indices)
        changes.append(100 * (new / old - 1))
    limits = quantiles(changes, n=1000, method="inclusive")
    return {
        "medians": observed,
        f"percent_vs_{before}": 100 * (observed[after] / observed[before] - 1),
        "percent_interval_95": [limits[24], limits[974]],
    }


def summarize(paths, before, after):
    blocks = read_blocks(paths)
    if not {before, after} <= blocks[0].keys():
        raise ValueError(f"{before} and {after} are required in each block: {paths}")
    row = blocks[0][after]
    comparison = {"paired_blocks": len(blocks), "before": before, "after": after}
    if "us_per_call" in row:
        comparison["warm_wall_us"] = estimate(blocks, lambda row: row["us_per_call"], before, after)
        comparison["warm_cpu_us"] = estimate(blocks, lambda row: row["cpu_us_per_call"], before, after)
        comparison["client_first_ms"] = estimate(blocks, lambda row: row["init_ms"] + row["first_call_ms"], before, after)
    elif "wall_s" in row:
        for field in ("wall_s", "cpu_s"):
            comparison[field] = estimate(blocks, lambda row: row[field], before, after)
    else:
        comparison["client_first_ms"] = estimate(blocks, elapsed, before, after)
    for field in ("first_call_ms", "php_peak_kib", "rss_peak_kib", "mem_kb", "peak_kb",
                  "files_init", "files_first", "files_loaded", "files"):
        if field in row:
            comparison[field] = {
                variant: median(block[variant][field] for block in blocks) for variant in blocks[0]
            }
    return comparison


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("series_directory", nargs="+", type=Path)
    parser.add_argument("--compare", nargs=2, default=("released", "candidate"), metavar=("BEFORE", "AFTER"))
    args = parser.parse_args()
    scenarios = {}
    for directory in args.series_directory:
        for path in sorted(directory.glob("*.jsonl")):
            if not path.name.startswith("preflight-"):
                scenarios.setdefault(path.stem, []).append(path)
    print(json.dumps({scenario: summarize(paths, *args.compare) for scenario, paths in scenarios.items()}, indent=2))


if __name__ == "__main__":
    main()
