<?php
require __DIR__.'/../../source/phpclient/letocl.php';
require_once __DIR__.'/../../source/phpclient/encrypt.php';

function checkCrypto( $condition, $message ) {
  if( !$condition ) {
    fwrite( STDERR, "FAIL: ".$message.PHP_EOL );
    exit( 1 );
  }
}

$cipher = new LetoBlowfish( str_repeat( "\0", 8 ) );
checkCrypto( bin2hex( $cipher->ecb( str_repeat( "\0", 8 ) ) ) === "4ef997456198dd78" &&
             $cipher->ecb( hex2bin( "4ef997456198dd78" ), true ) === str_repeat( "\0", 8 ),
             "Standard Blowfish vector" );
checkCrypto( letoUnpadTraffic( letoPadTraffic( "x\0" ) ) === "x\0" &&
             letoUnpadTraffic( "1234567\x09" ) === false, "Traffic padding" );

$port = (int) ($argv[1] ?? 2812);
$mode = $argv[2] ?? "lz4";
$expectEncrypted = ($argv[3] ?? "encrypted") === "encrypted";
$require = ($argv[4] ?? "") === "require";
$options = ["cryptoMode" => $mode, "requireEncryption" => $require];
$passwd = "php-test-pass;2026";
checkCrypto( letoConnect( "127.0.0.1", $port, "cryptotest", "wrong", $options ) === null,
             "Reject wrong password" );
checkCrypto( letoConnect( "127.0.0.1", $port, "cryptotest", $passwd,
                         $options + ["protocolKey" => "deliberately-wrong"] ) === null,
             "Reject wrong protocol key" );
$conn = letoConnect( "127.0.0.1", $port, "cryptotest", $passwd, $options );
checkCrypto( $conn && $conn["proto"] === 3 && isset( $conn["crypto"] ) === $expectEncrypted,
             "Connect and negotiate intended transport" );
checkCrypto( is_array( letoMgInfo( $conn ) ), "Management request" );
$name = "php_crypto_".bin2hex( random_bytes( 8 ) ).".txt";
$data = random_bytes( 85000 ).str_repeat( "compressed;\0", 7000 );
checkCrypto( letoMemoWrite( $conn, $name, $data ) && letoMemoRead( $conn, $name ) === $data,
             "Large binary file round trip" );
$table = letoDbOpenTable( $conn, "readtest.dbf" );
checkCrypto( $table && letoDbGoTo( $table, 1 ) && letoDbGetField( $table, "NAME" ) === "First; item" &&
             letoDbGetField( $table, "WIDE" ) === str_repeat( "x", 300 ) &&
             letoDbGetField( $table, "SIGNED" ) === -723 &&
             letoDbGetField( $table, "NOTES" ) === str_repeat( "Leto; memo\0", 150 ),
             "Read records and memo fields" );
checkCrypto( letoDbGoTo( $table, 0 ) && letoDbEof( $table ) &&
             letoDbGetField( $table, "NAME" ) === null && letoDbCloseTable( $table ), "Read EOF record" );
socket_close( $conn["sock"] );
echo "PHP crypto test passed (".$mode.", ".($expectEncrypted ? "encrypted" : "plain transport").")".PHP_EOL;
