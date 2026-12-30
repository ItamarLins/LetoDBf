# SQL predicate pushdown

For queries containing only INNER JOINs, the local SQL planner evaluates
table-specific WHERE predicates before visiting subsequent join sources.
AND clauses are separated. An OR expression is pushed only when all its
fields belong to the same table. Cross-table expressions remain at the
original evaluation point.

The full WHERE expression is still checked before emitting a result.
Queries containing LEFT, RIGHT or FULL JOIN retain their previous
evaluation order to preserve null extension semantics.

The existing SQLQuery statistics report seeks, scans and visited records.
Run `tests/test_sql_filter_pushdown.prg` in an empty disposable directory
with `--disposable` to check the result and visited-record reduction.

## Remote aggregate execution

For a remote LETO source, `leto_SQLQuery()` now pushes ungrouped `COUNT(*)`,
`SUM` and `AVG` without `WHERE`, `GROUP BY`, `ORDER BY` or `HAVING` through
`LETO_DBEVAL()`. The aggregate is calculated on the server and only one
result row comes back to the client. Local DBFCDX keeps its existing path.

Grouped aggregates, predicates, `COUNT(field)`, `MIN` and `MAX` still use
the Harbour client path. In particular, a remote grouped query can still
read many rows over the connection; the existing `GROUP BY` feature is not
yet server-side pushdown.

For a report that needs server-side work today, use `LETO_DBEVAL()` with a
permanent order and a bounded `WHILE` range, and return only the aggregate
results. Preserve a local DBFCDX path and compare every grouped count and sum
against the existing report before replacing it. Never remove a conditional
temporary order or change seek semantics until that comparison passes.

The next LetoDBf improvement is pushdown for single-table `WHERE` and
`GROUP BY`, followed by null-compatible `COUNT(field)`, `MIN` and `MAX`.
Keep local DBFCDX behavior and the existing fallback for unsupported
expressions. The implementation must return aggregates rather than moving
the full matching row set to the client.
