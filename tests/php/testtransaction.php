<?php
require __DIR__.'/../../source/phpclient/letocl.php';

function checkTransaction( $condition, $message ) {
  if( !$condition ) {
    fwrite( STDERR, "FAIL: ".$message.PHP_EOL );
    exit( 1 );
  }
}

$port = (int) ($argv[1] ?? 2812);
$conn = letoConnect( "127.0.0.1", $port, "", "" );
$peer = letoConnect( "127.0.0.1", $port, "", "" );
checkTransaction( $conn && $peer && $conn["proto"] === 3, "Connect" );
$a = letoDbOpenTable( $conn, "transa.dbf", "", true, false );
$b = letoDbOpenTable( $conn, "transb.dbf", "", true, false );
$pa = letoDbOpenTable( $peer, "transa.dbf", "", true, false );
$pb = letoDbOpenTable( $peer, "transb.dbf", "", true, false );
checkTransaction( $a && $b && $pa && $pb, "Open two tables with two connections" );

checkTransaction( !letoRollback( $conn ) && !letoCommitTransaction( $conn ) &&
                  letoBeginTransaction( $conn ) && !letoBeginTransaction( $conn ) &&
                  letoCommitTransaction( $conn ) && !letoInTransaction( $conn ), "Transaction lifecycle" );

checkTransaction( letoBeginTransaction( $conn ) && letoDbAppend( $a, true, ["NAME" => "Discard A"] ) &&
                  letoDbAppend( $b, true, ["NAME" => "Discard B"] ) &&
                  letoDbPutField( $a, "AMOUNT", "1.25" ) && letoDbPutRecord( $a ) &&
                  letoDbPutMemo( $a, "NOTES", "Discard" ) && !letoDbCloseTable( $b ) &&
                  !letoDbCommit( $a ) && letoDbRecCount( $pa ) === 0 && letoDbRecCount( $pb ) === 0 &&
                  letoRollback( $conn ) && letoDbEof( $a ) && letoDbRecCount( $pa ) === 0 &&
                  letoDbRecCount( $pb ) === 0, "Rollback drops appends, updates and memos on both tables" );

$memo = str_repeat( "transaction;\0", 1500 );
checkTransaction( letoBeginTransaction( $conn ) &&
                  letoDbAppend( $a, true, ["NAME" => "First"] ) &&
                  letoDbPutMemo( $a, "NOTES", $memo ) &&
                  letoDbAppend( $b, true, ["NAME" => "Other"] ) &&
                  letoDbAppend( $a, true, ["NAME" => "Second"] ) &&
                  letoDbPutField( $a, "AMOUNT", -2.5 ) && letoDbRecNo( $a ) === 0 &&
                  letoDbRecCount( $pa ) === 0 && letoDbRecCount( $pb ) === 0 &&
                  letoCommitTransaction( $conn ), "Commit appends and pending update across two tables" );
checkTransaction( letoDbRecNo( $a ) === 2 && letoDbRecNo( $b ) === 1 &&
                  letoDbGetField( $a, "AMOUNT" ) === -2.5 &&
                  letoDbRecCount( $pa ) === 2 && letoDbRecCount( $pb ) === 1 &&
                  letoDbGoTo( $pa, 1 ) && letoDbGetField( $pa, "NOTES" ) === $memo,
                  "Read back assigned record numbers and memo without duplicate appends" );

checkTransaction( letoBeginTransaction( $conn ) && letoDbGoTo( $a, 1 ) &&
                  letoDbRecLock( $a ) && letoDbPutField( $a, "NAME", "Edited" ) &&
                  letoDbPutRecord( $a ) && !letoDbRecUnlock( $a ) &&
                  letoDbGoTo( $pa, 1 ) && letoDbGetField( $pa, "NAME" ) === "First" &&
                  letoCommitTransaction( $conn, false ) && !letoDbRecLock( $pa ) &&
                  letoDbRecUnlock( $a ) && letoDbRecLock( $pa ) &&
                  letoDbGetField( $pa, "NAME" ) === "Edited", "Commit can retain a record lock" );

checkTransaction( letoBeginTransaction( $conn ) && letoDbAppend( $b, true, ["NAME" => "Blocked B"] ) &&
                  letoDbAppend( $a, true, ["NAME" => "Blocked A"] ) &&
                  !letoCommitTransaction( $conn ) && letoInTransaction( $conn ) &&
                  letoDbRecCount( $pa ) === 2 && letoDbRecCount( $pb ) === 1 &&
                  letoDbGoTo( $pb, 1 ) && letoDbRecLock( $pb ) && letoDbRecUnlock( $pb ) &&
                  letoRollback( $conn ) && letoDbRecUnlock( $pa ),
                  "Lock conflict sends no batch and releases earlier temporary locks" );

checkTransaction( letoDbGoTo( $a, 1 ) && letoDbFileLock( $a ) && letoBeginTransaction( $conn ) &&
                  letoDbPutField( $a, "NAME", "Mixed update" ) && letoDbPutRecord( $a ) &&
                  letoDbAppend( $a, true, ["NAME" => "Mixed append"] ) &&
                  letoCommitTransaction( $conn ) && letoDbRecNo( $a ) === 3 &&
                  letoDbGoTo( $pa, 1 ) && letoDbRecLock( $pa ) &&
                  letoDbGetField( $pa, "NAME" ) === "Mixed update" && letoDbRecUnlock( $pa ),
                  "File lock permits mixed update and append on the same table" );

checkTransaction( letoBeginTransaction( $conn ) && letoDbGoTo( $a, 1 ) && letoDbRecLock( $a ) &&
                  letoDbPutField( $a, "NAME", "Rolled back" ) && letoDbPutRecord( $a ) &&
                  letoRollback( $conn ) && letoDbGoTo( $pa, 1 ) && letoDbRecLock( $pa ) &&
                  letoDbGetField( $pa, "NAME" ) === "Mixed update" && letoDbRecUnlock( $pa ),
                  "Rollback of update releases record lock" );

checkTransaction( letoBeginTransaction( $conn ) && letoDbGoTo( $a, 1 ) && letoDbRecLock( $a ) &&
                  letoDbPutField( $a, "NAME", "Unsent pending edit" ) &&
                  letoRollback( $conn, false ) && !letoDbRecLock( $pa ) &&
                  letoDbRecUnlock( $a ) && letoDbGoTo( $pa, 1 ) &&
                  letoDbGetField( $pa, "NAME" ) === "Mixed update",
                  "Rollback can retain locks and clears unqueued edits" );

checkTransaction( letoBeginTransaction( $conn ) && letoDbAppend( $b, true, ["NAME" => "Retained lock"] ) &&
                  letoCommitTransaction( $conn, false ) && letoDbRecNo( $b ) === 2 &&
                  letoDbGoTo( $pb, 2 ) && !letoDbRecLock( $pb ) &&
                  letoDbFileUnlock( $b ) && letoDbRecLock( $pb ) && letoDbRecUnlock( $pb ),
                  "A retained transaction append lock can be released explicitly" );

checkTransaction( letoDbCloseTable( $a ) && letoDbCloseTable( $b ) &&
                  letoDbCloseTable( $pa ) && letoDbCloseTable( $pb ), "Close areas" );
socket_close( $conn["sock"] );
socket_close( $peer["sock"] );
echo "PHP DBF transaction tests passed".PHP_EOL;
