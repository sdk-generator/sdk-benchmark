import json
from pathlib import Path
import random
from statistics import median, quantiles
import sys

sets = {}
observed = set()
for filename in sys.argv[1:]:
    for raw in Path(filename).read_text(encoding="utf-8-sig").splitlines():
        row = json.loads(raw)
        sample = row["sample"]
        observed.add((json.dumps(sample["request"], sort_keys=True), sample["response_sha256"]))
        block = sets.setdefault(row["mode"], {}).setdefault((row["series"], row["block"]), {})
        key = (row["stack"], sample["path_mode"])
        assert key not in block
        block[key] = sample["ns"]
assert len(observed) == 1, "The request or hydrated response changed."

def report(blocks, key, baseline=("released", "compat")):
    def elapsed(row):
        return sum(row[name] for name in ("client setup", "path parameters", "first call")) / 1e6
    base = [elapsed(block[baseline]) for block in blocks]
    case = [elapsed(block[key]) for block in blocks]
    rng = random.Random(20261211)
    boot = []
    for _ in range(10_000):
        indices = rng.choices(range(len(blocks)), k=len(blocks))
        boot.append(100 * (median(case[i] for i in indices) / median(base[i] for i in indices) - 1))
    low, *_, high = quantiles(boot, n=40, method="inclusive")
    phases = {str(variant): {name: median(block[variant][name] for block in blocks) / 1e6
                for name in ("client setup", "path parameters", "first call")} for variant in (baseline, key)}
    return {"series_blocks": len(blocks), "base_ms": median(base), "candidate_ms": median(case),
            "delta_percent": 100 * (median(case) / median(base) - 1), "interval_percent": [low, high],
            "phases_ms": phases}

result = {}
for mode, samples in sets.items():
    expected = set(next(iter(samples.values())))
    assert all(set(block) == expected for block in samples.values())
    result[mode] = {}
    for series, _ in sorted(samples):
        if str(series) not in result[mode]:
            group = [block for (run, _), block in samples.items() if run == series]
            result[mode][str(series)] = {str(pair): report(group, pair) for pair in sorted(expected) if pair[0] == "candidate"}
    result[mode]["pooled"] = {str(pair): report(list(samples.values()), pair) for pair in sorted(expected) if pair[0] == "candidate"}
print(json.dumps({"identity": next(iter(observed)), "comparison": result}, indent=2))
