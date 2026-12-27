# LetoDBf implementation priorities

This checklist tracks the five agreed priorities. Completed evaluations do not
imply that the evaluated features have been enabled.

- [x] 1. Compare performance before and after the PR on Windows with TLS.
  The Windows loopback connection benchmark compared revisions 8efbf85 and
  129ab2a. At 256 connections, median elapsed time was 8.972 s and 1.634 s
  respectively (5.49x). This is a connection burst measurement, not a
  general SQL or WAN speedup. See [connection-burst.md](connection-burst.md).
- [x] 2. Expand transaction recovery checks across supported DBF formats and
  access modes. The Linux and Windows matrix covers CDX/FPT, NTX/DBT,
  CDX/SMT and NTX/SMT, including controlled interruption and recovery.
  Physical recovery requires exclusive server ownership with Share_Tables=0
  and No_Save_WA=1. External writers are outside this guarantee. See
  [transaction-recovery-design.md](transaction-recovery-design.md).
- [x] 3. Implement SQL OR, RIGHT JOIN, FULL JOIN and HAVING.
  OR and AND support parentheses and precedence in WHERE and SQL writes.
  RIGHT/FULL support equality joins in SQLQuery. HAVING supports grouped
  fields, projected aliases and COUNT, SUM, AVG, MIN and MAX in SQLQuery.
  Outer join cursors remain read-only through SQLQuery; SQL cursor APIs
  reject outer joins. See `tests/test_sql_priority3.prg`.
- [x] 4. Evaluate editable LEFT JOIN cursors. The existing JOIN cursor
  commit path assumes a physical source record for each projected field.
  A null-extended row has no record to update. A safe extension would need
  explicit source identity, rejection of writes to missing rows, validation
  of duplicate source references and changes to join keys, and the same
  locked transactional validation used by INNER JOIN. No outer cursor
  writes are enabled by this evaluation.
- [x] 5. Evaluate local DBFCDX SQL writes. Local files lack the server's
  exclusive ownership and recovery guarantees. The Linux lock-retention
  experiment showed that closing another descriptor in the owning process
  can release record and file locks. Local writes remain disabled until the
  ownership, journaling and cross-process recovery requirements are met.
  See [local-dbfcdx-transactions.md](local-dbfcdx-transactions.md).

## Priority 3 validation

Synthetic data passed on Linux with local DBFCDX and an isolated LETO/TLS
server. The focused SQL regression also passed cursor, JOIN, transaction,
aggregate, LEFT JOIN, lock and memo checks. The priority 3 test passed on
Windows with Zig and TLS on 2026-12-27. Peak sampled guest CPU was 52%,
with at least 3336 MiB of free guest memory. No additional Windows matrix
was run for this change.

Run `hbmk2 rddleto.hbp`, then build `tests/test_sql_priority3.prg` with
`letodb.hbc -mt -gtstd`. Run it in an empty temporary directory for local
DBFCDX or use `tests/run_sql_cursor.py` with the built server and client.
On Windows, with Zig, Harbour, Python and OpenSSL available, run
`python tests/run_integrated_regression_windows.py --priority3-only`.
