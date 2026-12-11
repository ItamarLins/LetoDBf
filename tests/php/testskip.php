<?php
require __DIR__.'/../../source/phpclient/letocl.php';

function checkSkip( $condition, $message ) {
  if( !$condition ) {
    fwrite( STDERR, "FAIL: ".$message.PHP_EOL );
    exit( 1 );
  }
}

function skipRequestCount( $run ) {
  $GLOBALS["leto_debug1"] = true;
  ob_start();
  $run();
  $trace = ob_get_clean();
  $GLOBALS["leto_debug1"] = false;
  return substr_count( $trace, "Send to server: s;" );
}

function samePosition( $a, $b ) {
  return letoDbRecNo( $a ) === letoDbRecNo( $b ) &&
         letoDbBof( $a ) === letoDbBof( $b ) && letoDbEof( $a ) === letoDbEof( $b ) &&
         letoDbDeleted( $a ) === letoDbDeleted( $b ) &&
         letoDbGetField( $a, "LABEL" ) === letoDbGetField( $b, "LABEL" );
}

$port = (int) ($argv[1] ?? 2812);
$conn = letoConnect( "127.0.0.1", $port, "", "" );
$peer = letoConnect( "127.0.0.1", $port, "", "" );
checkSkip( $conn && $peer && $conn["proto"] === 3, "Connect using 3.00" );
$cached = letoDbOpenTable( $conn, "skiptest.dbf", "", true, false );
$plain = letoDbOpenTable( $peer, "skiptest.dbf", "", true, false );
checkSkip( $cached && $plain && letoSetSkipBuffer( $cached, 10, 30000 ), "Enable read-ahead" );
checkSkip( !letoSetSkipBuffer( $cached, -1 ) && !letoSetSkipBuffer( $cached, 65536 ), "Reject invalid sizes" );

$scan = function( $table ) {
  checkSkip( letoDbOrderFocus( $table ) && letoDbGoTop( $table ), "Start natural order scan" );
  $rows = [];
  while( !letoDbEof( $table ) ) {
    $rows[] = letoDbGetField( $table, "ID" );
    checkSkip( count( $rows ) <= 80 && letoDbSkip( $table ), "Scan step" );
  }
  return $rows;
};
$plainRequests = skipRequestCount( function() use( $plain, $scan, &$plainRows ) { $plainRows = $scan( $plain ); } );
$cachedRequests = skipRequestCount( function() use( $cached, $scan, &$cachedRows ) { $cachedRows = $scan( $cached ); } );
checkSkip( $plainRows === range( 1, 80 ) && $cachedRows === $plainRows, "Full scan matches uncached results" );
checkSkip( $plainRequests === 80 && $cachedRequests === 8, "80 row scan uses exactly 8 SKIP requests with read-ahead" );

foreach( ["", "BYLABEL"] as $order )
  foreach( [false, true] as $hideDeleted ) {
    checkSkip( letoDbOrderFocus( $cached, $order ) && letoDbOrderFocus( $plain, $order ) &&
               letoDbGoBottom( $cached, $hideDeleted ) && letoDbGoBottom( $plain, $hideDeleted ),
               "Start reverse scan" );
    for( $step = 0; $step < 85; ++$step ) {
      checkSkip( letoDbSkip( $cached, -1, $hideDeleted ) && letoDbSkip( $plain, -1, $hideDeleted ) &&
                 samePosition( $cached, $plain ), "Reverse scan with the same BOF and deleted status, step ".$step );
      if( letoDbBof( $cached ) )
        break;
    }
    checkSkip( letoDbBof( $cached ), "Reached BOF" );
    foreach( [1, 1, 1, -1, 1, 2, -3, 0, 1, -1, 1] as $offset )
      checkSkip( letoDbSkip( $cached, $offset, $hideDeleted ) && letoDbSkip( $plain, $offset, $hideDeleted ) &&
                 samePosition( $cached, $plain ), "Mixed navigation from BOF" );
  }

mt_srand( 300 );
foreach( ["", "BYLABEL"] as $order ) {
  checkSkip( letoDbOrderFocus( $cached, $order ) && letoDbOrderFocus( $plain, $order ) &&
             letoDbGoTo( $cached, 5 ) && letoDbGoTo( $plain, 5 ), "Start mixed scan" );
  $offsets = [-1, 1, 1, -1, 0, 3, -2];
  for( $i = 0; $i < 200; ++$i ) {
    $offset = $offsets[mt_rand( 0, count( $offsets ) - 1 )];
    $hideDeleted = $i % 40 < 20;
    checkSkip( letoDbSkip( $cached, $offset, $hideDeleted ) &&
               letoDbSkip( $plain, $offset, $hideDeleted ) && samePosition( $cached, $plain ),
               "Mixed indexed and natural navigation, step ".$i );
  }
}

checkSkip( letoDbOrderFocus( $cached ) && letoDbGoTo( $cached, 5 ) &&
           letoDbSkip( $cached, 1, false ) && letoDbRecNo( $cached ) === 6 &&
           letoDbSkip( $cached, 1, true ) && letoDbRecNo( $cached ) === 8,
           "Changing deleted visibility invalidates the batch" );
checkSkip( letoDbGetField( $cached, "NOTES" ) === "Memo 8", "Memo uses the logical cursor" );
checkSkip( letoDbOrderListAdd( $plain, "skip-extra.cdx" ) &&
           letoDbOrderListAdd( $cached, "skip-extra.cdx" ), "Open an external index on both connections" );
checkSkip( letoDbOrderFocus( $cached ) && letoDbGoTo( $cached, 5 ) &&
           letoDbSkip( $cached, 1, true ) && letoDbRecNo( $cached ) === 6 &&
           letoDbOrderFocus( $plain ) && letoDbGoTo( $plain, 5 ) &&
           letoDbSkip( $plain, 1, true ) &&
           letoDbOrderListAdd( $plain, "skip-extra.cdx" ) &&
           letoDbOrderListAdd( $cached, "skip-extra.cdx" ) && samePosition( $cached, $plain ),
           "Reopening an index after prefetch matches the uncached cursor" );
checkSkip( letoDbOrderFocus( $cached, "BYID" ) && letoDbSeek( $cached, 20 ) && letoDbFound( $cached ),
           "Seek in the newly selected tag" );
checkSkip( letoDbSkip( $cached ) && letoDbRecNo( $cached ) === 21, "Skip after Seek" );

checkSkip( letoSetSkipBuffer( $cached, 10, 10 ) && letoDbGoTo( $cached, 1 ) &&
           letoDbSkip( $cached ) && letoDbGoTo( $plain, 3 ) && letoDbRecLock( $plain ) &&
           letoDbPutField( $plain, "LABEL", "Peer edit" ) && letoDbPutRecord( $plain, true ) &&
           letoDbRecUnlock( $plain ), "Peer updates a prefetched row" );
usleep( 25000 );
checkSkip( letoDbSkip( $cached ) && letoDbRecNo( $cached ) === 3 &&
           letoDbGetField( $cached, "LABEL" ) === "Peer edit", "Expired buffer fetches fresh records" );
checkSkip( letoSetSkipBuffer( $cached, 10, 30000 ) && letoDbGoTo( $cached, 1 ) &&
           letoDbSkip( $cached ), "Fill the buffer before same-session edit" );
$alias = letoDbOpenTable( $conn, "skiptest.dbf", "editarea", true, false );
checkSkip( $alias && letoDbGoTo( $alias, 3 ) && letoDbRecLock( $alias ) &&
           letoDbPutField( $alias, "LABEL", "Local edit" ) && letoDbPutRecord( $alias, true ) &&
           letoDbRecUnlock( $alias ) && letoDbSkip( $cached ) &&
           letoDbGetField( $cached, "LABEL" ) === "Local edit", "Same-session writes invalidate other areas" );

checkSkip( letoDbGoTo( $cached, 1 ) && letoDbSkip( $cached ) &&
           letoBeginTransaction( $conn ) && skipRequestCount( function() use( $cached ) {
             checkSkip( letoDbSkip( $cached ) && letoDbSkip( $cached ), "Transactional navigation" );
           } ) === 2 && letoRollback( $conn ), "Transaction uses server navigation" );
checkSkip( letoSetSkipBuffer( $cached, 0 ), "Disable read-ahead" );
checkSkip( skipRequestCount( function() use( $cached ) {
             checkSkip( letoDbSkip( $cached ) && letoDbSkip( $cached ), "Uncached navigation" );
           } ) === 2, "Disabled cache uses one request per skip" );
checkSkip( letoDbCloseTable( $alias ) && letoDbCloseTable( $cached ) &&
           letoDbCloseTable( $plain ), "Close areas" );
socket_close( $conn["sock"] );
socket_close( $peer["sock"] );
echo "PHP skip buffer tests passed (".$plainRequests." -> ".$cachedRequests." requests for 80 rows)".PHP_EOL;
