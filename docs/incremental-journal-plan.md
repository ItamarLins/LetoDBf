# Incremental journal for local DBFCDX SQL

## Goal and estimate

Replace full-file recovery copies for managed local SQL writes with an undo
journal proportional to the data modified. Keep the existing SQL API and
exclusive-directory contract. This is a proposed implementation, not an
available feature. Estimated effort is 3–6 weeks, depending on the file I/O
coverage and recovery tests.

## Checkpoint 1 — Analysis

The local Harbour sources show that writes occur below field assignment:

- `src/rdd/dbf1.c` in Harbour writes records in `hb_dbfGoCold()` and updates
  headers and file size separately.
- `src/rdd/dbfcdx/dbfcdx1.c` writes index pages and headers, truncates index
  files and commits them separately.
- `src/rdd/dbffpt/dbffpt1.c` writes memo blocks and headers and can truncate
  memo files.
- Harbour's `HB_FILE_FUNCS` provides write, positional write, truncate and
  commit callbacks. `source/client/letovf.c` already demonstrates a custom
  file driver. Whether all companion files and write paths can be routed
  through such a driver remains to be demonstrated.

**Stop here before changing production writes.** The next checkpoint is a
bounded prototype of file interception using disposable DBF/CDX/FPT files.
If any relevant write bypasses interception, record the gap and stop before
enabling the journal.

## Checkpoint 2 — Prove interception (2–4 working days)

Linux prototype results are available in `tests/journal_probe.prg` and
`tests/journal_probe_driver.c`. Run `python3 tests/run_journal_probe.py`.
The probe observed positional writes, truncation and commits for all three
file types during creation, indexed updates, inserts and deletion. A normal
DBFCDX reopen verified the index and memo contents.

The Linux libc observer in `tests/journal_probe_audit.c` independently counted
physical writes. The counts matched the callbacks for all three file types
in this workload. System-call tracing was unavailable because ptrace was
denied. Full interception coverage remains unproven. In particular, opening
with truncate can mutate a file before a write callback, and generated or
reopened companion paths and direct file handles need a production design.
The probe is not a journal and must not be used for production writes.

- Route managed files through a dedicated Harbour file driver or an equally
  complete RDD integration. Confirm that generated companion filenames,
  positional and sequential writes, truncation, flush and close are covered.
- Check file creation, replacement, aliases, canonical paths and any direct
  filesystem I/O. Reject unsupported operations before mutation.
- Stop with a trace showing coverage for one insert, update, delete and indexed
  memo update. Keep the existing snapshot path unchanged.
- Current stop: the bounded callback and libc write probe passed. Before
  enabling durable undo,
  establish how to prevent unjournaled mutations at open and through bypasses.
  Do not enable incremental writes until this is resolved.

## Checkpoint 3 — Implement durable undo (5–8 working days)

- Record original file sizes and checksummed before-images of each affected
  range before the first modification. Deduplicate overlapping ranges within a
  transaction. Appended data is undone by restoring the original length.
- Preserve bytes removed by truncation before truncating. Track newly created
  files and reject unsupported rename or replacement operations initially.
- Make journal records durable before the corresponding data writes. Flush
  data and index files before recording a durable commit. Retire the journal
  only after the commit is durable.
- Stop when ordinary writes and rollback work on disposable DBF/CDX/FPT files.

## Checkpoint 4 — Recovery and locking (6–10 working days)

- Recover incomplete transactions idempotently under the existing managed
  directory exclusion. Validate checksums, paths and journal boundaries before
  applying undo. Keep a failed recovery visible and prevent further writes.
- Account for application transactions and ensure competing processes obey
  the managed-directory gate. Do not promise safety for external writers that
  bypass the gate.
- Stop after targeted interruption tests show consistent records, indexes and
  memos after recovery, including interruption during recovery itself.

## Checkpoint 5 — Release validation (3–5 working days)

- Validate Linux and Windows with the supported DBF formats and access modes.
  Compare bytes journaled and elapsed time for small updates on a large file.
- Enable the incremental path only for verified operations. Preserve the
  snapshot mode for unsupported cases. Document limitations and results.
- Stop after this bounded validation and report remaining issues. Additional
  format support requires a separate decision.
