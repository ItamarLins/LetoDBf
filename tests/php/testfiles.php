<?php
require __DIR__.'/../../source/phpclient/letocl.php';

function checkFileTest( $condition, $message ) {
  if( !$condition ) {
    fwrite( STDERR, "FAIL: ".$message.PHP_EOL );
    exit( 1 );
  }
}

$conn = letoConnect( "127.0.0.1", (int) ($argv[1] ?? 2812), "", "" );
checkFileTest( $conn && $conn["proto"] === 3, "Connect using protocol 3.00" );

$name = "php_memo_".bin2hex( random_bytes( 8 ) ).".txt";
checkFileTest( !letoFileExist( $conn, $name ), "Missing file" );
checkFileTest( letoMemoRead( $conn, $name ) === null, "Missing memo" );
checkFileTest( !letoMemoWrite( $conn, $name, "" ), "Empty write rejected by memo semantics" );
checkFileTest( !letoMemoWrite( $conn, $name, "abc", 2 ), "Mismatched explicit length rejected" );
checkFileTest( !letoMemoWrite( $conn, $name.";extra", "abc" ), "Delimited filename rejected" );
checkFileTest( !letoFileExist( $conn, $name."\0suffix" ), "NUL in filename rejected" );

if( ($argv[2] ?? "") === "disabled" ) {
  checkFileTest( !letoMemoWrite( $conn, $name, "sample" ), "Server file operations disabled" );
} else {
  $small = "A;\0B\r\n\x1a";
  checkFileTest( letoMemoWrite( $conn, $name, $small, strlen( $small ) ), "Small write" );
  checkFileTest( letoFileExist( $conn, $name ), "File exists after write" );
  checkFileTest( letoMemoRead( $conn, $name ) === $small, "Binary bytes and trailing Ctrl-Z preserved" );

  $large = random_bytes( 128000 ).str_repeat( "A;\0B", 16000 );
  checkFileTest( letoMemoWrite( $conn, $name, $large ), "Large write" );
  checkFileTest( letoMemoRead( $conn, $name ) === $large, "Compressed memo round trip" );
  checkFileTest( letoMemoWrite( $conn, $name, "x" ), "Replace memo with shorter text" );
  checkFileTest( letoMemoRead( $conn, $name ) === "x", "Replacement truncates old contents" );
}

checkFileTest( is_array( letoMgInfo( $conn ) ), "Management request after memo requests" );
socket_close( $conn["sock"] );
echo "PHP file and memo tests passed".PHP_EOL;
