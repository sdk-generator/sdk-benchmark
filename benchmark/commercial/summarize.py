#!/usr/bin/env python3
"""Summarize paired commercial benchmark samples from replay.sh."""
import argparse
import json
from pathlib import Path
import random
from statistics import median, quantiles

VARIANTS = ("released", "candidate", "oag")


def read_blocks(paths):
    blocks = {}
    for series, path in enumerate(paths):
        for line in path.read_text(encoding="utf-8").splitlines():
            row = json.loads(line)
            block = blocks.setdefault((series, row["block"]), {})
            variant = row["variant"]
            if variant not in VARIANTS or variant in block:
                raise ValueError(f"{path}: unexpected or repeated sample {variant}")
            block[variant] = row
    if not blocks or any(set(block) != set(VARIANTS) for block in blocks.values()):
        raise ValueError(f"Incomplete paired blocks: {paths}")
    return list(blocks.values())


def elapsed(row):
    return sum(row[key] for key in ("init_ms", "first_ms"))


def estimate(blocks, metric):
    readings = [[metric(block[variant]) for block in blocks] for variant in VARIANTS]
    observed = [median(samples) for samples in readings]

    rng = random.Random(20261211)
    changes = []
    for _ in range(10_000):
        indices = rng.choices(range(len(blocks)), k=len(blocks))
        released, candidate = [median(samples[i] for i in indices) for samples in readings[:2]]
        changes.append(100 * (candidate / released - 1))
    limits = quantiles(changes, n=1000, method="inclusive")
    return {
        "medians": dict(zip(VARIANTS, observed)),
        "percent_vs_released": 100 * (observed[1] / observed[0] - 1),
        "percent_interval_95": [limits[24], limits[974]],
    }


def summarize(paths):
    blocks = read_blocks(paths)
    comparison = {"paired_blocks": len(blocks)}
    if "us_per_call" in blocks[0]["candidate"]:
        comparison["warm_wall_us"] = estimate(blocks, lambda row: row["us_per_call"])
        comparison["warm_cpu_us"] = estimate(blocks, lambda row: row["cpu_us_per_call"])
        comparison["client_first_ms"] = estimate(blocks, lambda row: row["init_ms"] + row["first_call_ms"])
    elif "wall_s" in blocks[0]["candidate"]:
        for field in ("wall_s", "cpu_s"):
            comparison[field] = estimate(blocks, lambda row: row[field])
    else:
        comparison["client_first_ms"] = estimate(blocks, elapsed)
    for field in ("first_call_ms", "php_peak_kib", "rss_peak_kib", "mem_kb", "peak_kb",
                  "files_init", "files_first", "files_loaded", "files"):
        if field in blocks[0]["candidate"]:
            comparison[field] = {
                variant: median(block[variant][field] for block in blocks) for variant in VARIANTS
            }
    return comparison


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("series_directory", nargs="+", type=Path)
    args = parser.parse_args()
    scenarios = {}
    for directory in args.series_directory:
        for path in sorted(directory.glob("*.jsonl")):
            if not path.name.startswith("preflight-"):
                scenarios.setdefault(path.stem, []).append(path)
    print(json.dumps({scenario: summarize(paths) for scenario, paths in scenarios.items()}, indent=2))


if __name__ == "__main__":
    main()
