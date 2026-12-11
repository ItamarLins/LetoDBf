<?php
require __DIR__.'/../../source/phpclient/letocl.php';

function checkDbf( $condition, $message ) {
  if( !$condition ) {
    fwrite( STDERR, "FAIL: ".$message.PHP_EOL );
    exit( 1 );
  }
}

$conn = letoConnect( "127.0.0.1", (int) ($argv[1] ?? 2812), "", "" );
checkDbf( $conn && $conn["proto"] === 3, "Connect using protocol 3.00" );
checkDbf( letoDbOpenTable( $conn, "missing.dbf" ) === null, "Missing table" );
$table = letoDbOpenTable( $conn, "readtest.dbf" );
checkDbf( $table !== null, "Open indexed table" );
$empty = letoDbOpenTable( $conn, "empty.dbf" );
checkDbf( $empty !== null, "Open a second work area" );
checkDbf( letoDbOpenTable( $conn, "empty.dbf", "", true, true, "", $table->area ) === null, "Reject an occupied work area" );
checkDbf( letoDbBof( $empty ) && letoDbEof( $empty ) && letoDbRecCount( $empty ) === 0, "Empty table flags" );
checkDbf( letoDbFieldCount( $table ) === 7 && letoDbFieldPos( $table, "name" ) === 1 &&
          letoDbFieldName( $table, 1 ) === "NAME" && letoDbFieldType( $table, 3 ) === "N" &&
          letoDbFieldLen( $table, 2 ) === 300 && letoDbFieldDec( $table, 3 ) === 2, "Field metadata" );
checkDbf( letoDbRecCount( $table ) === 3, "Record count" );
checkDbf( letoDbGoTop( $table ) && letoDbRecNo( $table ) === 1, "Go top" );
checkDbf( letoDbGetField( $table, 1 ) === "First; item" &&
          letoDbGetField( $table, "wide" ) === str_repeat( "x", 300 ) &&
          letoDbGetField( $table, "amount" ) === -123.45 &&
          letoDbGetField( $table, "birthday" )->format( 'Y-m-d' ) === '2024-02-29' &&
          letoDbGetField( $table, "active" ) === true &&
          letoDbGetField( $table, "notes" ) === str_repeat( "Leto; memo\0", 150 ) &&
          letoDbGetField( $table, "signed" ) === -723, "Read field types and compressed memo" );
checkDbf( letoDbSkip( $table, 1 ) && letoDbRecNo( $table ) === 2 && letoDbDeleted( $table ), "Read deleted row" );
checkDbf( letoDbGetField( $table, "wide" ) === "" && letoDbGetField( $table, "amount" ) === 0.0 &&
          letoDbGetField( $table, "birthday" ) === null && letoDbGetField( $table, "active" ) === false &&
          letoDbGetField( $table, "notes" ) === "", "Empty field values" );
checkDbf( letoDbGoTop( $table, true ) && letoDbSkip( $table, 1, true ) &&
          letoDbRecNo( $table ) === 3, "Skip deleted row" );
checkDbf( letoDbGoBottom( $table ) && letoDbRecNo( $table ) === 3, "Go bottom" );
checkDbf( letoDbSkip( $table, 1 ) && letoDbEof( $table ) && letoDbGetField( $table, 1 ) === null, "EOF" );
checkDbf( letoDbGoTo( $table, 1 ) && letoDbSkip( $table, -1 ) && letoDbBof( $table ), "BOF" );
checkDbf( letoDbCloseTable( $empty ) && letoDbCloseTable( $table ) && !letoDbGoTop( $table ), "Close areas" );
$reopened = letoDbOpenTable( $conn, "readtest.dbf" );
checkDbf( $reopened !== null && letoDbCloseTable( $reopened ), "Reopen after close" );
checkDbf( is_array( letoMgInfo( $conn ) ), "Connection usable after closes" );
socket_close( $conn["sock"] );
echo "PHP DBF tests passed".PHP_EOL;
