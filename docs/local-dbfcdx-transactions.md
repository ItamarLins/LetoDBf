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
