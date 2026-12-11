#!/usr/bin/env python3
"""Check interleaving and OPcache state for each recorded FPM session."""
import argparse
import json
from pathlib import Path
from statistics import median


def cache_ok(row):
    cache = row["opcache"]
    return (
        cache["hits"] > 0
        and cache["misses"] == 0
        and not cache["cache_full"]
        and not cache["restart_pending"]
    )


def measure(session, mode):
    rows = [json.loads(line) for line in (session / f"{mode}.jsonl").read_text().splitlines()]
    first_pair = [row["variant"] for row in rows[:2]]
    assert set(first_pair) == {"released", "release-build"}, (session, mode)
    assert len(rows) % 4 == 0, (session, mode)
    workers = {row["pid"] for row in rows}
    assert len(workers) == 2, (session, mode, workers)
    for index, row in enumerate(rows):
        block, position = divmod(index, 2)
        assert row["block"] == block and row["position"] == position, row
        assert row["variant"] == first_pair[(block + position) % 2], row
        assert row["sapi"] == "fpm-fcgi", row
        assert row["identity"] == rows[0]["identity"], row
        if mode == "off":
            assert row["opcache"] is False, row
        else:
            assert cache_ok(row), row

    preflights = {}
    for variant in first_pair:
        variant_rows = [row for row in rows if row["variant"] == variant]
        assert {row["pid"] for row in variant_rows} == workers, (session, mode, variant)
        preflight = json.loads((session / f"preflight-{mode}-{variant}.json").read_text())
        assert preflight["sapi"] == "fpm-fcgi", preflight
        assert preflight["identity"] == rows[0]["identity"], preflight
        assert preflight["settings"] == {
            "opcache.enable": "0" if mode == "off" else "1",
            "opcache.jit": "disable",
            "opcache.preload": "",
            "opcache.file_cache": "",
            "opcache.file_cache_only": "0",
        }, preflight["settings"]
        if mode == "off":
            assert preflight["opcache"] is False, preflight
            preflights[variant] = {"opcache": False}
        else:
            assert preflight["sdk_files"] > 0 and not preflight["uncached_sdk_files"], preflight
            assert cache_ok(preflight), preflight
            preflights[variant] = {
                "sdk_files_cached": preflight["sdk_files"],
                "median_cache_hits_per_request": median(row["opcache"]["hits"] for row in variant_rows),
                "total_cache_misses": sum(row["opcache"]["misses"] for row in variant_rows),
            }
    return {
        "paired_blocks": len(rows) // 2,
        "workers": sorted(workers),
        "first_pair": first_pair,
        "same_request_and_response_sha256": rows[0]["identity"],
        "preflight": preflights,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("sessions", type=Path, nargs="+")
    args = parser.parse_args()
    evidence = {session.name: {mode: measure(session, mode) for mode in ("off", "shared")}
                for session in args.sessions}
    hashes = {mode["same_request_and_response_sha256"]
              for session in evidence.values() for mode in session.values()}
    assert len(hashes) == 1, hashes
    print(json.dumps(evidence, indent=2))


if __name__ == "__main__":
    main()
