<?php
require __DIR__.'/../../source/phpclient/letocl.php';

function checkSeek( $condition, $message ) {
  if( !$condition ) {
    fwrite( STDERR, "FAIL: ".$message.PHP_EOL );
    exit( 1 );
  }
}
$conn = letoConnect( "127.0.0.1", (int) ($argv[1] ?? 2812), "", "" );
checkSeek( $conn && $conn["proto"] === 3, "Connect using 3.00" );
$table = letoDbOpenTable( $conn, "seektest.dbf" );
checkSeek( $table !== null, "Open indexed DBF" );
checkSeek( letoDbOrderFocus( $table, "bylabel" ), "Select production tag case-insensitively" );
checkSeek( letoDbSeek( $table, "Alpha" ) && letoDbFound( $table ) &&
           letoDbRecNo( $table ) === 1, "Exact seek" );
checkSeek( letoDbSeek( $table, "Alpha", 0, false, true ) && letoDbFound( $table ) &&
           letoDbRecNo( $table ) === 2 && letoDbDeleted( $table ), "Last duplicate" );
checkSeek( letoDbSeek( $table, "Alpha", 0, false, true, true ) &&
           letoDbFound( $table ) && letoDbRecNo( $table ) === 1, "Find last excluding deleted" );
checkSeek( letoDbSeek( $table, "Beta;key" ) && letoDbFound( $table ) &&
           letoDbRecNo( $table ) === 3, "Delimiter inside a length-prefixed key" );
checkSeek( letoDbSeek( $table, "Beta;key", 3 ) && letoDbFound( $table ), "Character prefix seek" );
checkSeek( letoDbSeek( $table, "Az" ) && !letoDbFound( $table ) && letoDbEof( $table ), "Missing exact seek" );
checkSeek( letoDbSeek( $table, "Az", 0, true ) && !letoDbFound( $table ) &&
           !letoDbEof( $table ) && letoDbRecNo( $table ) === 3, "Soft seek positions on next key" );
checkSeek( !letoDbOrderFocus( $table, "missing" ) &&
           letoDbSeek( $table, "Alpha" ) && letoDbFound( $table ), "Unknown tag leaves active order" );
checkSeek( !letoDbOrderListAdd( $table, "missing.cdx" ), "Missing index bag" );
checkSeek( letoDbOrderListAdd( $table, "seek-extra.cdx" ), "Open a non-production index bag" );
checkSeek( letoDbOrderFocus( $table, "byprice" ) &&
           letoDbSeek( $table, -5.75 ) && letoDbFound( $table ) &&
           letoDbRecNo( $table ) === 3, "Negative decimal key" );
checkSeek( letoDbSeek( $table, "1.05e1" ) && letoDbFound( $table ) &&
           letoDbRecNo( $table ) === 1, "Numeric exponent input encoded as decimal" );
checkSeek( letoDbOrderFocus( $table, "byday" ) &&
           !letoDbSeek( $table, "202402291234" ) &&
           letoDbSeek( $table, new DateTimeImmutable( "2024-02-29" ) ) &&
           letoDbFound( $table ) && letoDbRecNo( $table ) === 1, "Date key and length validation" );
checkSeek( letoDbOrderFocus( $table, "byactive" ) &&
           letoDbSeek( $table, true ) && letoDbFound( $table ) &&
           letoDbRecNo( $table ) === 1, "Logical key" );
checkSeek( letoDbOrderFocus( $table, "bystamp" ) &&
           letoDbSeek( $table, new DateTimeImmutable( "2024-02-29 12:34:56.123" ) ) &&
           letoDbFound( $table ) && letoDbRecNo( $table ) === 1, "Timestamp key" );
checkSeek( letoDbOrderFocus( $table ) && !letoDbSeek( $table, "Alpha" ),
           "Clear order and reject seek without one" );
checkSeek( letoDbCloseTable( $table ), "Close indexed table" );
socket_close( $conn["sock"] );
echo "PHP index and Seek tests passed".PHP_EOL;
