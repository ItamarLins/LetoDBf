# SQL JOIN batch benchmark

Three runs per configuration on local Linux with TLS over loopback.
Four independent clients updated disjoint ranges, each processing 100
joined rows twice. Every run passed the final integrity check.

| Rows per commit | Recovery | Median elapsed | Median rows/s | Median batch p95 |
| --- | --- | ---: | ---: | ---: |
| 1 | Off | 2.071 s | 386.20 | 9 ms |
| 1 | On | 2.302 s | 347.52 | 13 ms |
| 25 | Off | 1.269 s | 630.17 | 72 ms |
| 25 | On | 1.376 s | 581.57 | 112 ms |

With recovery enabled, the 25-row batch completed about 1.67 times faster
in this workload. Individual batches took longer. Batch size also affects
lock duration, memory usage and the amount of work retried after a conflict.
These results do not establish a speedup for contended workloads.

Raw measurements are in [sql-join-batch-benchmark.json](sql-join-batch-benchmark.json).

## Reproduction

Build `rddleto.hbp` and `letodb.hbp` with TLS, then compile
`tests/test_sql_join_load.prg` with `letodb.hbc` and `-mt`.
Run the following for each batch size, repeating three times.

```sh
python3 tests/run_sql_join_load.py bin/letodb /path/to/test-client \
  --clients 4 --rows-per-client 100 --rounds 2 --batch 25 \
  --recovery both --timeout 120
```
