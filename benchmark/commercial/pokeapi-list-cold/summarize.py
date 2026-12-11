#!/usr/bin/env python3
"""Summarize paired cold processes, resampling blocks within each independent session."""
import argparse
import json
from pathlib import Path
import random
from statistics import median, quantiles

METRICS = (
    ("total_us", "wall_ns", 1000),
    ("cpu_us", "cpu_us", 1),
    ("setup_us", "setup_ns", 1000),
    ("query_us", "query_ns", 1000),
    ("first_us", "first_ns", 1000),
    ("explicit_load_us", "load_ns", 1000),
)


def read(path):
    blocks = {}
    identities = set()
    for line in path.read_text(encoding="utf-8").splitlines():
        row = json.loads(line)
        assert row["count"] == 20
        assert row["wall_ns"] == row["setup_ns"] + row["query_ns"] + row["first_ns"]
        identities.add(row["identity"])
        block = blocks.setdefault(row["block"], {})
        assert row["variant"] not in block
        block[row["variant"]] = row
    variants = set(blocks[0])
    assert len(identities) == 1, (path, identities)
    assert list(blocks) == list(range(len(blocks))), path
    assert all(set(block) == variants for block in blocks.values()), path
    return list(blocks.values()), identities.pop()


def summary(sessions, baseline, trials):
    first = sessions[0][0]
    assert baseline in first
    medians = {}
    for variant in first:
        medians[variant] = {
            label: round(median(block[variant][key] / divisor for session in sessions for block in session), 3)
            for label, key, divisor in METRICS
        }
    comparisons = {}
    for variant in first:
        if variant == baseline:
            continue
        metrics = {}
        for label, key, divisor in METRICS[:2]:
            before = [[block[baseline][key] / divisor for block in group] for group in sessions]
            after = [[block[variant][key] / divisor for block in group] for group in sessions]
            old = median(value for group in before for value in group)
            new = median(value for group in after for value in group)
            rng = random.Random(20261211)
            differences = []
            for _ in range(trials):
                picks = [rng.choices(range(len(group)), k=len(group)) for group in before]
                a = median(group[i] for group, indices in zip(before, picks) for i in indices)
                b = median(group[i] for group, indices in zip(after, picks) for i in indices)
                differences.append(100 * (b / a - 1))
            limits = quantiles(differences, n=40, method="inclusive")
            metrics[label] = {
                "delta_us": round(new - old, 3),
                "percent": round(100 * (new / old - 1), 3),
                "interval_95": [round(limits[0], 3), round(limits[-1], 3)],
                "pairs_faster": sum(b < a for first, second in zip(before, after) for a, b in zip(first, second)),
            }
        comparisons[variant] = metrics
    return {"blocks": sum(map(len, sessions)), "medians": medians, "vs_" + baseline: comparisons}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("paths", type=Path, nargs="+")
    parser.add_argument("--baseline", default="released")
    parser.add_argument("--resamples", type=int, default=10_000)
    args = parser.parse_args()
    readings = [read(path) for path in args.paths]
    ids = {identity for _, identity in readings}
    assert len(ids) == 1, ids
    sessions = [data for data, _ in readings]
    print(json.dumps({
        "same_request_and_response_sha256": ids.pop(),
        "total": summary(sessions, args.baseline, args.resamples),
        "series": {str(path.parent.name): summary([s], args.baseline, args.resamples)
                   for path, s in zip(args.paths, sessions)},
    }, indent=2))


if __name__ == "__main__":
    main()
