# Final Casafari and Wikimedia runtime control

The control reused the historical generated SDKs, mocked HTTP workers and fixtures. The final variant starts from the corrected SDK and replaces its runtime and typed-array source trees with the verified release-build copies, runtime `db8c1ba` and typed-array `3f03502`. The original Composer lockfiles record dependency resolution for the historical SDKs. [Source revisions](source-revisions.txt) · [Earlier follow-up](https://github.com/sdk-generator/sdk-benchmark/blob/8e0e98650d5328fe4657568e0929b2c196d766e6/benchmark/commercial/results/2026-12-11-regression-followup/REPORT.md)

| Workload | Paired blocks | Published stack | Final runtime | Change and 95% interval |
| --- | ---: | ---: | ---: | ---: |
| Casafari types, warm call | 32 | 101.70 µs | 102.35 µs | +0.64% [−1.57%, +2.56%] |
| Wikimedia article history, client setup and first call, OPcache off | 72 | 3.6186 ms | 3.5786 ms | −1.10% [−2.35%, −0.03%] |
| Wikimedia article history, client setup and first call, warmed file cache | 72 | 1.5474 ms | 1.4981 ms | −3.19% [−5.20%, −2.00%] |

Casafari used two series of 16 paired blocks with 100 timed calls per process. The previous corrected build measured 101.05 µs and OpenAPI Generator 7.26 measured 129.50 µs in the same blocks. The difference between the corrected build and the final runtime was +1.29% (95% interval −0.74% to +2.91%). The parity check confirmed the same fixture, request and hydrated values for the three project SDK builds. [Published comparison](casafari-vs-released.json) · [Corrected comparison](casafari-vs-corrected.json) · [Casafari parity](casafari-parity.json)

Wikimedia used two 36-block native-constructor series per cache mode. The comparison matched the complete request and the hydrated response across all samples. These measurements cover the local PHP client and mock transport for the archived workloads. [Wikimedia comparison](wikimedia-native.json) · [Raw sample hashes](raw-evidence.sha256) · [Fixture and worker hashes](fixtures-and-workers.sha256)

## Replay

Run the [wrapper](run-control.sh) in `sdk-stripe-release-replay:8.4.28` with `--network none --cpuset-cpus=6`. Mount the historical comparison volume `codex-sdk-regression-final-20261211` at `/bench` and the release-build volume `codex-sdk-release-20261211` at `/release`. Mount the benchmark checkout at `/suite`, the verified runtime and typed-array checkouts at `/runtime` and `/typed-array`, and a writable evidence directory at `/evidence`. The wrapper checks the release sources against the attached checkouts, copies the installed SDKs into container storage and invokes the original [public replay](https://github.com/sdk-generator/sdk-benchmark/blob/8e0e98650d5328fe4657568e0929b2c196d766e6/benchmark/commercial/replay.sh) and [Wikimedia probe](https://github.com/sdk-generator/sdk-benchmark/blob/8e0e98650d5328fe4657568e0929b2c196d766e6/benchmark/commercial/wikimedia-probe/run-control.sh).

```sh
PUBLIC_CONTROL_OUT=/evidence/replay \
  TYPED_REVISION=3f035023ebf6cb2c6e088e2f141b23e526914408 \
  BENCHMARK_REVISION=8e0e98650d5328fe4657568e0929b2c196d766e6 \
  bash /path/to/run-control.sh
```

Run the summaries on the host with Python 3. Set `SUITE` and `EVIDENCE` to the host paths of the benchmark checkout and output mount.

```sh
python "$SUITE/benchmark/commercial/summarize.py" --compare released final \
  "$EVIDENCE/replay/casafari-1" "$EVIDENCE/replay/casafari-2"
python "$SUITE/benchmark/commercial/wikimedia-probe/summarize-control.py" \
  "$EVIDENCE/replay/wikimedia-1.jsonl" "$EVIDENCE/replay/wikimedia-2.jsonl"
```
