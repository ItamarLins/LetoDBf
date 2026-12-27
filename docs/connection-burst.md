# Connection burst benchmark

The benchmark starts isolated TLS servers on loopback with synthetic data.
Each worker process starts multiple Harbour threads. All threads connect
after a barrier, read the same synthetic record and disconnect. The runner
checks every read and records connection and session latency plus elapsed
wall time. Build the client and server from the same revision.

## Linux comparison

Baseline: 8efbf85. Candidate: e27aef3. Both use TLS and the same compiler
and host. Three runs per build were interleaved in alternating order.

| Connections | Baseline elapsed | Candidate elapsed | Speedup | Baseline connect median | Candidate connect median |
| --- | ---: | ---: | ---: | ---: | ---: |
| 128 (16 × 8) | 2.848 s | 0.534 s | 5.33× | 1293.5 ms | 171.5 ms |
| 256 (32 × 8) | 5.635 s | 0.967 s | 5.83× | 2653 ms | 320 ms |

Values are medians of three runs. All synthetic reads passed. The timing
covers connection establishment, three table opens and reads per connection,
and disconnects. It does not measure sustained query throughput or WAN latency.
The results compare complete revisions, so individual changes cannot be
credited with a precise share of the gain.

Raw results are in `connection-burst-linux-128.json` and
`connection-burst-linux-256.json`.

## Reproduction

Build `rddleto.hbp` and `letodb.hbp` in each revision, then build the
client against its matching library with `-mt`, `-lrddleto`, `-lssl`
and `-lcrypto`. Run:

```sh
python3 tests/run_connection_burst.py \\
  --build before /path/to/before/letodb /path/to/before/client \\
  --build after /path/to/after/letodb /path/to/after/client \\
  --programs 32 --threads 8 --rounds 3 --repeats 3 --output results.json
```

The Windows PowerShell runner builds a candidate in a temporary directory
and increases load in steps up to 256 connections. It samples guest CPU and
free physical memory and stops its own test process tree if CPU remains at
90% for three samples, free memory falls below 1500 MiB, or the time limit is
exceeded. It does not change existing services. Prepare
`tests/.burst-validation.zip` from the source and the two benchmark files
before running `tests/Executar-ConnectionBurst-Windows.ps1`.

## Windows validation

The Zig-built candidate passed TLS runs at 8, 16, 32, 64, 128 and 256
simultaneous connections. Each load was run once. At 256 connections
(32 programs × 8 threads), elapsed time was 2.045 s and median connection
time was 682 ms. The highest sampled guest CPU was 51%, and the minimum
sampled free guest memory was 3,065 MiB. Linux host available memory stayed
above 10 GiB during monitoring. No safety stop was triggered.

Windows uses two reads per connection, so these elapsed times are not
directly comparable to the Linux runs. A Windows baseline comparison remains
unmeasured. See the JSON and report files under `tests/ConnectionBurst-Windows-*`
and `tests/ConnectionBurst-Windows-report.txt`.

To prepare the Windows archive after committing, run from the repository root

```sh
git archive --format=zip -o tests/.burst-validation.zip HEAD source include '*.hbp' '*.hbc' tests/test_connection_burst.prg tests/run_connection_burst.py
```
