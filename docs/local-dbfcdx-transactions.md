# Local DBFCDX write transactions

## Status

Local JOIN cursors remain read-only. LETO JOIN transactions and the
server-managed recovery journal do not provide transactions for independently
opened local DBFCDX files.

## Design constraints

A local implementation must establish exclusive ownership of every affected
DBF and its memo and index files, including during recovery. An application
mutex alone cannot coordinate with other processes. The server journal's
directory lock coordinates cooperating LetoDBf instances only.

On POSIX systems, traditional process-associated record locks can be released
when the process closes another descriptor for the same file. A Linux
experiment with `fcntl` confirmed that a second descriptor's close released
the first descriptor's lock. Do not copy open DBF files with an independent
file descriptor while relying on such locks. Verify the actual Harbour RDD
locking behavior on each supported platform before integration.

## Acceptance criteria

1. Define an explicit ownership and exclusion contract for local files.
   Reject shared or unsupported access when exclusion cannot be established.
2. Enumerate and validate DBF, memo and all index files before writing.
   Handle missing companions and reject unsupported index layouts.
3. Persist a checksummed undo journal before applying changes. Flush the
   journal and its publication before touching database files.
4. Flush every modified file before publishing the durable commit decision.
   Restore the entire file set on recovery before allowing access.
5. Preserve the journal and refuse access on ambiguous I/O failures.
   Recovery must be repeatable after interruption.
6. Test independent processes, lock retention, concurrent access, interrupted
   writes, interrupted recovery and committed data on Linux and Windows.

No local write support should be enabled until these criteria are verified.

## Linux lock-retention experiment

The synthetic DBFCDX test confirmed that a second descriptor opened and
closed by the lock-owning process released both record and file locks on
the tested Linux system. An independent DBFCDX process could then acquire
the lock while the original owner still had its work area open.

When the separate coordinator opened and closed the descriptor instead,
both locks remained blocked to the independent DBFCDX process. This
supports investigating a separate snapshot worker, subject to additional
ownership, durability and failure-recovery validation.

Run `python3 tests/run_local_dbf_lock_retention.py` with Harbour available.
The test uses disposable DBFs and independent processes. Windows behavior
was not measured by this experiment. Local write transactions remain disabled.
