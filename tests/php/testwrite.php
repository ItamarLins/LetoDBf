<?php
require __DIR__.'/../../source/phpclient/letocl.php';

function checkWrite( $condition, $message ) {
  if( !$condition ) {
    fwrite( STDERR, "FAIL: ".$message.PHP_EOL );
    exit( 1 );
  }
}

$port = (int) ($argv[1] ?? 2812);
$conn = letoConnect( "127.0.0.1", $port, "", "" );
$peer = letoConnect( "127.0.0.1", $port, "", "" );
checkWrite( $conn && $peer && $conn["proto"] === 3 && $peer["proto"] === 3, "Connect with two 3.00 clients" );
$table = letoDbOpenTable( $conn, "writetest.dbf", "", true, false );
checkWrite( $table !== null, "Open shared writable DBF" );
checkWrite( !letoDbAppend( $table, true, ["NAME" => "Invalid", "AMOUNT" => 1.234] ) &&
            letoDbRecCount( $table ) === 0, "Reject over-precision before appending" );
checkWrite( !letoDbAppend( $table, true, ["NAME" => "Invalid", "SIGNED" => 2147483648] ) &&
            letoDbRecCount( $table ) === 0, "Reject integer overflow before appending" );
$text = str_repeat( "X;Y", 100 );
checkWrite( letoDbAppend( $table, true, ["NAME" => "First", "WIDE" => $text,
            "AMOUNT" => -123.45, "BIRTHDAY" => new DateTimeImmutable( "2024-02-29" ),
            "ACTIVE" => true, "SIGNED" => -2147483648] ), "Append populated record" );
checkWrite( letoDbRecNo( $table ) === 1 && letoDbGetField( $table, "wide" ) === $text &&
            letoDbGetField( $table, "amount" ) === -123.45 &&
            letoDbGetField( $table, "birthday" )->format( "Ymd" ) === "20240229" &&
            letoDbGetField( $table, "active" ) === true &&
            letoDbGetField( $table, "signed" ) === -2147483648, "Append reply reflects stored values" );
$other = letoDbOpenTable( $peer, "writetest.dbf", "", true, false );
checkWrite( $other !== null && letoDbGoTo( $other, 1 ) &&
            !letoDbRecLock( $other ) && !letoDbPutField( $other, "name", "Unsafe" ), "Append lock excludes another client" );
$memo = str_repeat( "memo;\0", 3000 );
checkWrite( letoDbPutMemo( $table, "notes", $memo ) &&
            letoDbCommit( $table ) && letoDbRecUnlock( $table ), "Write memo, flush and unlock" );
checkWrite( letoDbRecLock( $other ) && letoDbGetField( $other, "notes" ) === $memo, "Peer acquires lock and reads memo" );
checkWrite( letoDbPutField( $other, "name", "Updated" ) &&
            letoDbPutField( $other, "amount", "0.50" ) &&
            letoDbPutField( $other, "birthday", null ) &&
            letoDbPutField( $other, "active", false ) &&
            letoDbPutField( $other, "signed", 20 ), "Stage changes" );
checkWrite( !letoDbSkip( $other ) && !letoDbCloseTable( $other ) && !letoDbRecUnlock( $other ),
            "Protect pending changes from movement, close or unlock" );
checkWrite( letoDbPutRecord( $other, true ) && !letoDbRecLock( $table ) &&
            letoDbRecUnlock( $other ), "Flush keeps the lock until explicit unlock" );
checkWrite( letoDbOrderFocus( $table, "byname" ) && letoDbSeek( $table, "Updated" ) &&
            letoDbFound( $table ) && letoDbGetField( $table, "amount" ) === 0.5 &&
            letoDbGetField( $table, "birthday" ) === null &&
            letoDbGetField( $table, "active" ) === false &&
            letoDbGetField( $table, "signed" ) === 20 &&
            letoDbGetField( $table, "wide" ) === $text, "Peer reads changes through updated CDX" );
checkWrite( letoDbRecLock( $table ) && letoDbPutField( $table, "name", "Discarded" ) &&
            letoDbDiscardChanges( $table ) && letoDbPutMemo( $table, "notes", "" ) &&
            letoDbCommit( $table ) && letoDbRecUnlock( $table ) &&
            letoDbGetField( $table, "name" ) === "Updated" &&
            letoDbGetField( $table, "notes" ) === "", "Discard pending edits and clear memo" );
checkWrite( letoDbAppend( $table ) && letoDbRecNo( $table ) === 2 &&
            letoDbPutField( $table, 1, "Second" ) &&
            letoDbCommit( $table ) && letoDbRecUnlock( $table ), "Append a blank record then fill it" );
checkWrite( letoDbCloseTable( $table ) && letoDbCloseTable( $other ), "Close writable areas" );
$readOnly = letoDbOpenTable( $conn, "writetest.dbf" );
checkWrite( $readOnly !== null && letoDbRecCount( $readOnly ) === 2 &&
            !letoDbAppend( $readOnly ) && !letoDbRecLock( $readOnly ) &&
            !letoDbPutField( $readOnly, 1, "Denied" ) && letoDbCloseTable( $readOnly ), "Read-only is the default" );
$wide = letoDbOpenTable( $conn, "writewide.dbf", "", true, false );
checkWrite( $wide !== null && letoDbFieldCount( $wide ) === 256 &&
            letoDbAppend( $wide, true, ["F256" => "X"] ) &&
            letoDbGetField( $wide, 256 ) === "X" &&
            letoDbPutField( $wide, 256, "Y" ) && letoDbPutRecord( $wide, true ) &&
            letoDbGetField( $wide, "F256" ) === "Y" && letoDbCloseTable( $wide ),
            "Two-byte field index in append and update" );
socket_close( $conn["sock"] );
socket_close( $peer["sock"] );
echo "PHP DBF write tests passed".PHP_EOL;
