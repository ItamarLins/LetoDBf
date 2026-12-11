<?php
/*
 * Php client module for LetoDB
 * Copyright 2014 Alexander S. Kresin <alex / at / kresin.ru>
 * adaption for LetoDBf 2019 Rolf 'elch' Beckmann
 * www - http://www.kresin.ru
 */

$leto_debug1 = false;
$leto_dateform = "dd/mm/yy";
$leto_language = "EN";

/* variable type */
const LETOVAR_LOG    = "1";
const LETOVAR_NUM    = "2";
const LETOVAR_STR    = "3";
const LETOVAR_DAT    = "5";

/* variable flags */
const LETO_VCREAT    =  1;
const LETO_VOWN      =  2;
const LETO_VDENYWR   =  4;
const LETO_VDENYRD   =  8;
const LETO_VPREVIOUS = 16;


function letoReadExactly( $socket, $length ) {
  $data = "";
  while( strlen( $data ) < $length ) {
    $chunk = socket_read( $socket, min( 65536, $length - strlen( $data ) ) );
    if( $chunk === false || $chunk === "" )
      return false;
    $data .= $chunk;
  }
  return $data;
}

function letoReadFrame( $socket, $header ) {
  if( $header === false || strlen( $header ) != 4 )
    return false;
  $size = unpack( "V", $header )[1];
  if( $size <= 0 || $size > 0x7FFFFFFF )
    return false;
  return letoReadExactly( $socket, $size );
}

function letoRead( $conn ) {
  if( $conn["proto"] == 1 ) {
    $awr = socket_read( $conn["sock"], 1024 );
  }
  else {
    $awr = letoReadFrame( $conn["sock"], letoReadExactly( $conn["sock"], 4 ) );
  }
  if( $GLOBALS['leto_debug1'] )
    echo $awr."<br />";
  return $awr;
}

function letoDataSend( $conn, $data, $datalen ) {
  if( $GLOBALS['leto_debug1'] )
    echo "Send to server: ".$data."<br />";
  $data = substr( $data, 0, $datalen );
  if( $conn["proto"] != 1 )
    $data = pack( "V", $datalen ).$data;

  $length = strlen( $data );
  for( $offset = 0; $offset < $length; $offset += $sent ) {
    $sent = socket_write( $conn["sock"], substr( $data, $offset, 65536 ) );
    if( $sent === false || $sent === 0 )
      return false;
  }
  return letoRead( $conn );
}

function letoConnect( $addr, $port, $user, $passwd ) {
  global $leto_language, $leto_dateform;

  $socket = socket_create( AF_INET, SOCK_STREAM, SOL_TCP );
  if( $socket === false ) {
    echo "Error : ".socket_strerror( socket_last_error() )."<br />";
    return NULL;
  }
  if( ! socket_connect( $socket, $addr ?? "127.0.0.1", $port ?? 2812 ) ) {
    socket_close( $socket );
    return NULL;
  }
  $user = $user ?? "";
  $passwd = $passwd ?? "";

  if( $GLOBALS['leto_debug1'] )
    echo "OK: ";
  $conn = array( 'sock' => $socket, 'proto' => 1, 'ver' => '', 'dbf' => (object) ['nextArea' => 1, 'areas' => []] );
  $awr = letoReadExactly( $socket, 4 );
  if( strcmp( $awr, "Leto" ) == 0 )
    $awr = $awr.socket_read( $socket, 1024 );
  else {
    $conn["proto"] = 3;
    $awr = letoReadFrame( $socket, $awr );
  }
  if( $awr === false || $awr === "" ) {
    socket_close( $socket );
    return NULL;
  }
  $a1 = explode( ";",$awr );
  $conn["ver"] = $a1[0];
  if( $GLOBALS['leto_debug1'] )
    echo $awr."<br />";

  $msg = "J;3.00;WWW;PHPClient;".$user.";".$passwd.";".$leto_language.";TFT0;".$leto_dateform.";1900;;";
  /* LETOCMD_intro */
  $awr = letoDataSend( $conn, $msg, strlen($msg) );
  if( substr( $awr, 0, 1 ) == "+" ) {
    $conn["dbfWritable"] = $conn["proto"] === 3 && substr( $awr, 3, 2 ) === "Y;";
    return $conn;
  }
  else {
    socket_close( $socket );
    return NULL;
  }
}

function letoMgInfo( $conn ) {
  $msg = "M;00;";
  $awr = letoDataSend( $conn, $msg, strlen( $msg ) );
  if( substr( $awr, 0, 1 ) == "+" ) {
    return explode( ";", substr( $awr, 1 ) );
  }
  else
    return NULL;
}

function letoVarGet( $conn, $group, $var ) {
  /* LETOCMD_var */
  $msg = "V;g;".$group.";".$var.";";
  $awr = letoDataSend( $conn, $msg, strlen( $msg ) );
  if( substr( $awr, 0, 1 ) == "+" ) {
    $type = substr( $awr, 1, 1 );  /* TYPE character -- followed by ';' */
    if( $type == LETOVAR_STR or $type == LETOVAR_DAT )
      return substr( $awr, 3 );
    elseif( $type == LETOVAR_LOG ) {
       if( substr( $awr, 3, 1 ) == "1" )
          return true;
       else
          return false;
    }
    elseif( $type == LETOVAR_NUM ) {
       return strval( substr( $awr, 3 ) );
    }
    else {
      return NULL;
    }
  }
  else
    return NULL;
}

function addLen( $len ) {
  $size = "";
  do {
    $size .= chr( $len & 255 );
    $len >>= 8;
  } while( $len > 0 );

  return chr( strlen( $size ) ).$size;
}

function letoVarFlag( $flags, $nflag ) {
 if( $nflag == 1 )
   $flag = 32 | ( $flags & ( LETO_VCREAT | LETO_VOWN | LETO_VDENYWR | LETO_VDENYRD ) );
 else
   $flag = 32 | ( $flags & LETO_VPREVIOUS );
 return chr( $flag );
}

function letoVarSet( $conn, $group, $var, $type, $value, $flags ) {
  $fl1 = letoVarFlag( $flags, 1 );
  $fl2 = letoVarFlag( $flags, 2 );
  $addlen = addLen( strlen( $value ) );
  $msg = "V;s;".$group.";".$var.";".$type.$fl1.$fl2.";".$addlen.$value;
  $awr = letoDataSend( $conn, $msg, strlen( $msg ) );
  if( substr( $awr, 0, 1 ) == "+" ) {
    return true;
  }
  else
    return false;
}

function letoVarSum( $conn, $group, $var, $flags, $incr ) {
  $fl1 = letoVarFlag( $flags, 1 );
  $fl2 = letoVarFlag( $flags, 2 );
  $msg = "V;i;".$group.";".$var.";2".$fl1.$fl2.";".$incr.";";
  $awr = letoDataSend( $conn, $msg, strlen( $msg ) );
  if( substr( $awr, 0, 1 ) == "+" ) {
    $pos = strpos( $awr, ';' );
    if( $pos === false )
      return NULL;
    else
      return intval( substr( $awr, 1, $pos - 1 ) );
  }
  else
    return NULL;
}

function letoVarIncr( $conn, $group, $var, $flags ) {
  $fl1 = letoVarFlag( $flags, 1 );
  $fl2 = letoVarFlag( $flags, 2 );
  $msg = "V;i;".$group.";".$var.";2".$fl1.$fl2.";1;";
  $awr = letoDataSend( $conn, $msg, strlen( $msg ) );
  if( substr( $awr, 0, 1 ) == "+" ) {
    $pos = strpos( $awr, ';' );
    if( $pos === false )
      return NULL;
    else
      return intval( substr( $awr, 1, $pos - 1 ) );
  }
  else
    return NULL;
}

function letoVarDecr( $conn, $group, $var, $flags ) {
  $fl1 = letoVarFlag( $flags, 1 );
  $fl2 = letoVarFlag( $flags, 2 );
  $msg = "V;d;".$group.";".$var.";2".$fl1.$fl2.";1;";
  $awr = letoDataSend( $conn, $msg, strlen( $msg ) );
  if( substr( $awr, 0, 1 ) == "+" ) {
    $pos = strpos( $awr, ';' );
    if( $pos === false )
      return NULL;
    else
      return intval( substr( $awr, 1, $pos-1 ) );
  }
  else
    return NULL;
}

function letoVarDel( $conn, $group, $var ) {
  $msg = "V;r;".$group.";".$var.";";
  $awr = letoDataSend( $conn, $msg, strlen( $msg ) );
  if( substr( $awr, 0, 1 ) == "+" )
      return true;
  else
    return NULL;
}

function letoUdfExist( $conn, $func ) {
  $msg = "U;3;;;".$func.";";
  /* LETOCMD_udf_fun */
  $awr = letoDataSend( $conn, $msg, strlen( $msg ) );
  if( substr( $awr, 0, 1 ) == "+" )
    return true;
  else
    return false;
}

function letoUdf( $conn, $func, $ldeleted, $lexclusive ) {
  $fl1 = $ldeleted ? 'A' : '@';
  $fl2 = $lexclusive ? 'T' : 'F';
  $msg = "U;2;".$fl1.";0;".$func.";".$fl2.";0;";
  /* LETOCMD_udf_fun */
  $awr = letoDataSend( $conn, $msg, strlen( $msg ) );
  if( substr( $awr, 0, 1 ) == "+" )
    return true;
  else
    return false;
}

/* File commands use the framed 3.00 protocol and semicolon-delimited names. */
function letoFileRequest( $conn, $command, $filename, $suffix = "" ) {
  if( $conn["proto"] !== 3 || $filename === "" || strpos( $filename, ";" ) !== false ||
      strpos( $filename, "\0" ) !== false )
    return false;

  $msg = "F;".$command.";".$filename.";".$suffix;
  return letoDataSend( $conn, $msg, strlen( $msg ) );
}

function letoFileExist( $conn, $filename ) {
  $reply = letoFileRequest( $conn, "01", $filename, " " );
  return $reply !== false && substr( $reply, 0, 3 ) === "+T;";
}

/* Decode the raw LZ4 block used by the default server build. */
function letoMemoLz4Length( $block, &$offset, $length ) {
  if( $length === 15 ) {
    do {
      if( $offset >= strlen( $block ) )
        return null;
      $extra = ord( $block[$offset++] );
      $length += $extra;
    } while( $extra === 255 );
  }
  return $length;
}

function letoMemoDecodeLz4( $block, $expected ) {
  $result = "";
  $size = strlen( $block );
  $offset = 0;
  while( $offset < $size ) {
    $token = ord( $block[$offset++] );
    $literalLength = letoMemoLz4Length( $block, $offset, $token >> 4 );
    if( $literalLength === null || $literalLength > $size - $offset ||
        $literalLength > $expected - strlen( $result ) )
      return null;

    $result .= substr( $block, $offset, $literalLength );
    $offset += $literalLength;
    if( $offset === $size )
      return strlen( $result ) === $expected ? $result : null;

    if( $size - $offset < 2 )
      return null;
    $distance = unpack( "v", $block, $offset )[1];
    $offset += 2;
    $matchLength = letoMemoLz4Length( $block, $offset, $token & 15 );
    if( $distance === 0 || $distance > strlen( $result ) || $matchLength === null ||
        $matchLength + 4 > $expected - strlen( $result ) )
      return null;

    $matchLength += 4;
    $pattern = substr( $result, -$distance, min( $distance, $matchLength ) );
    $result .= str_repeat( $pattern, intdiv( $matchLength, strlen( $pattern ) ) ).
               substr( $pattern, 0, $matchLength % strlen( $pattern ) );
  }
  return null;
}

function letoMemoRead( $conn, $filename ) {
  $reply = letoFileRequest( $conn, "04", $filename );
  if( $reply === false || strlen( $reply ) < 7 || substr( $reply, 0, 3 ) !== "+T;" )
    return null;

  return letoDecodeMemo( substr( $reply, 3 ) );
}

/* DBF memo fields and standalone files share this length-prefixed payload. */
function letoDecodeMemo( $payload ) {
  if( strlen( $payload ) < 4 )
    return null;

  $encodedLength = unpack( "V", $payload )[1];
  $length = $encodedLength & 0x7fffffff;
  if( $length !== strlen( $payload ) - 4 )
    return null;

  if( ( $encodedLength & 0x80000000 ) === 0 )
    return substr( $payload, 4 );

  if( $length <= 8 )
    return null;
  $sizes = unpack( "Vcompressed/Voriginal", $payload, strlen( $payload ) - 8 );
  if( $sizes["compressed"] !== $length - 8 || $sizes["original"] <= 0 ||
      $sizes["original"] > 0x7fffffff )
    return null;

  $block = substr( $payload, 4, $sizes["compressed"] );
  /* Servers built without LZ4 use zlib instead. */
  if( strlen( $block ) >= 2 && ( ord( $block[0] ) & 15 ) === 8 &&
      ( ( ord( $block[0] ) << 8 ) + ord( $block[1] ) ) % 31 === 0 &&
      function_exists( "gzuncompress" ) ) {
    $decoded = @gzuncompress( $block, $sizes["original"] );
    if( $decoded !== false && strlen( $decoded ) === $sizes["original"] )
      return $decoded;
  }
  return letoMemoDecodeLz4( $block, $sizes["original"] );
}

function letoMemoWrite( $conn, $filename, $data, $datalen = null ) {
  $length = strlen( $data );
  if( $length === 0 || ( $datalen !== null && $datalen !== $length ) ||
      $length > 0x7fffffff - strlen( $filename ) - 13 )
    return false;

  $reply = letoFileRequest( $conn, "13", $filename, ";0;".pack( "V", $length ).$data );
  return $reply !== false && substr( $reply, 0, 3 ) === "+T;";
}

/* The PHP client uses compact (unnegotiated) 3.00 record replies. */
class LetoDbfReply {
  private $data;
  private $offset = 0;

  public function __construct( $data ) {
    $this->data = $data;
  }

  public function take( $length ) {
    if( $length < 0 || $length > strlen( $this->data ) - $this->offset )
      throw new UnexpectedValueException( "Incomplete LetoDBf reply" );
    $value = substr( $this->data, $this->offset, $length );
    $this->offset += $length;
    return $value;
  }

  public function token() {
    $end = strpos( $this->data, ";", $this->offset );
    if( $end === false )
      throw new UnexpectedValueException( "Missing LetoDBf separator" );
    $value = $this->take( $end - $this->offset );
    $this->offset++;
    return $value;
  }

  public function number( $max ) {
    $value = $this->token();
    if( ( $value === "" || strspn( $value, "0123456789" ) !== strlen( $value ) ) || (float) $value > $max )
      throw new UnexpectedValueException( "Invalid LetoDBf number" );
    return (int) $value;
  }

  public function unsigned( $bytes ) {
    if( $bytes < 1 || $bytes > 4 )
      throw new UnexpectedValueException( "Invalid LetoDBf integer length" );
    return unpack( "V", str_pad( $this->take( $bytes ), 4, "\0" ) )[1];
  }

  public function done() {
    return $this->offset === strlen( $this->data );
  }
}

function letoDbfDate( $text ) {
  if( !preg_match( '/^[0-9]{8}$/D', $text ) ||
      !checkdate( (int) substr( $text, 4, 2 ), (int) substr( $text, 6, 2 ), (int) substr( $text, 0, 4 ) ) )
    return null;
  return DateTime::createFromFormat( '!Ymd', $text );
}

function letoDbfNumeric( $text, $decimal = false ) {
  $text = trim( $text );
  if( $text === "" )
    return $decimal ? 0.0 : 0;
  if( !is_numeric( $text ) )
    return null;
  return $decimal || strpbrk( $text, ".eE" ) !== false ? (float) $text : $text + 0;
}

function letoDbfBinaryInt( $raw ) {
  $len = strlen( $raw );
  if( $len < 1 || $len > 8 )
    throw new UnexpectedValueException( "Invalid DBF integer length" );
  $padding = ord( $raw[$len - 1] ) & 128 ? "\xff" : "\0";
  return unpack( "P", str_pad( $raw, 8, $padding ) )[1];
}

function letoDbfReadField( $record, $field ) {
  $type = $field["type"];
  $size = $field["size"];
  switch( $type ) {
    case "C":
    case "N":
    case "F":
      $length = $record->unsigned( 1 );
      if( $type === "C" && $size > 255 )
        $length = $record->unsigned( $length );
      if( $length > $size )
        throw new UnexpectedValueException( "DBF field exceeds its declared width" );
      $value = $record->take( $length );
      return $type === "C" ? $value : letoDbfNumeric( $value, $field["decimals"] > 0 );
    case "D":
      $first = $record->take( 1 );
      return $first === "\0" ? null : letoDbfDate( $first.$record->take( 7 ) );
    case "L":
      return strpos( "TtYy", $record->take( 1 ) ) !== false;
    case "M":
    case "W":
    case "P":
    case "G":
      $record->take( $size === 4 ? 4 : 1 );
      return null;
    case "I":
    case "2":
    case "4":
    case "+":
    case "^":
    case "Y":
      $value = letoDbfBinaryInt( $record->take( $size ) );
      return $field["decimals"] ? $value / 10 ** $field["decimals"] : $value;
    case "8":
    case "B":
    case "Z":
      if( $size !== 8 )
        throw new UnexpectedValueException( "Invalid DBF double length" );
      return unpack( "e", $record->take( 8 ) )[1];
    case "T":
    case "@":
    case "=":
      return $record->take( $size );
    default:
      throw new UnexpectedValueException( "Unsupported DBF field type" );
  }
}

function letoDbfReadRecord( $reader, $table ) {
  $record = new LetoDbfReply( $reader->take( $reader->unsigned( 3 ) ) );
  $flags = $record->unsigned( 1 );
  $recno = $record->unsigned( 4 );
  if( $record->take( 1 ) !== ";" )
    throw new UnexpectedValueException( "Invalid DBF record header" );

  $values = [];
  if( $flags & 2 )
    $record->take( count( $table->fields ) );
  else
    foreach( $table->fields as $field )
      $values[] = letoDbfReadField( $record, $field );

  if( $record->take( 1 ) !== ";" )
    throw new UnexpectedValueException( "Invalid DBF record trailer" );
  $count = $record->unsigned( 4 );
  if( $record->take( 1 ) !== "#" || !$record->done() || !$reader->done() )
    throw new UnexpectedValueException( "Invalid DBF record end" );

  $table->record = $values;
  $table->flags = $flags;
  $table->recno = $recno;
  $table->count = $count;
}

function letoDbfCommand( $table, $command, $params = "" ) {
  if( !$table || !$table->handle )
    return false;
  $request = $command.";".$table->handle.";".$params;
  return letoDataSend( $table->conn, $request, strlen( $request ) );
}

function letoDbOpenTable( $conn, $filename, $alias = "", $shared = true, $readOnly = true,
                          $codepage = "", $area = 0 ) {
  if( $conn["proto"] !== 3 || $filename === "" || strlen( $filename ) > 255 ||
      strpos( $filename.$alias.$codepage, ";" ) !== false ||
      strpos( $filename.$alias.$codepage, "\0" ) !== false ||
      !is_int( $area ) || $area < 0 || $area > 65534 )
    return null;

  $areas = $conn["dbf"];
  if( !$area ) {
    $area = $areas->nextArea;
    while( isset( $areas->areas[$area] ) )
      ++$area;
  }
  if( $area > 65534 || isset( $areas->areas[$area] ) )
    return null;

  $flags = ( $shared ? "T" : "F" ).( $readOnly ? "T" : "F" );
  $request = "O;".$filename.";".$alias.";".$flags.";".$codepage.";;".$area.";yyyy-mm-dd;";
  $reply = letoDataSend( $conn, $request, strlen( $request ) );
  if( $reply === false || substr( $reply, 0, 1 ) !== "+" )
    return null;

  $table = (object) ["conn" => $conn, "handle" => 0, "area" => $area, "fields" => [],
                     "shared" => (bool) $shared, "readOnly" => (bool) $readOnly, "pending" => []];
  try {
    $reader = new LetoDbfReply( substr( $reply, 1 ) );
    $table->handle = $reader->number( 0xffffffff );
    if( !$table->handle )
      return null;
    /* Driver, six memo/index settings and last update. */
    for( $i = 0; $i < 8; ++$i )
      $reader->token();

    $count = $reader->number( 65535 );
    for( $i = 0; $i < $count; ++$i ) {
      $name = $reader->token();
      $descriptor = $reader->token();
      $type = substr( $descriptor, 0, 1 );
      $size = $reader->number( 65535 );
      $decimals = $reader->number( 255 );
      if( $name === "" || $type === "" || strpos( "CNFDLMWPGI24+^Y8BZT@=", $type ) === false )
        throw new UnexpectedValueException( "Unsupported DBF field definition" );
      $table->fields[] = ["name" => $name, "type" => $type, "size" => $size, "decimals" => $decimals,
                         "generated" => strpos( substr( $descriptor, 1 ), "+" ) !== false];
    }

    [$table->orders, $table->order] = letoDbfReadOrders( $reader );
    letoDbfReadRecord( $reader, $table );
    $areas->areas[$area] = true;
    if( $areas->nextArea === $area )
      ++$areas->nextArea;
    return $table;
  } catch( UnexpectedValueException $error ) {
    if( $table->handle )
      letoDbCloseTable( $table );
    return null;
  }
}

function letoDbCloseTable( $table ) {
  if( $table && $table->pending )
    return false;
  $reply = letoDbfCommand( $table, "C" );
  if( $reply === false || substr( $reply, 0, 1 ) !== "+" )
    return false;
  $areas = $table->conn["dbf"];
  unset( $areas->areas[$table->area] );
  $areas->nextArea = min( $areas->nextArea, $table->area );
  $table->handle = 0;
  $table->record = [];
  return true;
}

/* Shared by the DBF open and index open replies. */
function letoDbfReadOrders( $reader ) {
  $count = $reader->number( 65535 );
  $active = $count ? $reader->number( $count ) : 0;
  $orders = [];
  for( $index = 1; $index <= $count; ++$index ) {
    $reader->token();  /* Bag path and production marker. */
    $name = $reader->token();
    $reader->token();  /* Key expression. */
    $reader->token();  /* FOR expression. */
    $type = $reader->token();
    $size = $reader->number( 65535 );
    $reader->token();  /* Descending. */
    $reader->token();  /* Unique. */
    $reader->token();  /* Custom. */
    $orders[$index] = ["name" => $name, "type" => $type, "size" => $size];
  }
  return [$orders, $active];
}

function letoDbOrderListAdd( $table, $filename ) {
  if( !$table || $table->pending || !is_string( $filename ) || $filename === "" || strlen( $filename ) > 255 ||
      strpos( $filename, ";" ) !== false || strpos( $filename, "\0" ) !== false )
    return false;

  $reply = letoDbfCommand( $table, "I", $filename.";" );
  if( $reply === false || substr( $reply, 0, 1 ) !== "+" )
    return false;

  try {
    $reader = new LetoDbfReply( substr( $reply, 1 ) );
    [$orders, $active] = letoDbfReadOrders( $reader );
    letoDbfReadRecord( $reader, $table );
    $table->orders = $orders;
    $table->order = $active;
    return true;
  } catch( UnexpectedValueException $error ) {
    return false;
  }
}

function letoDbOrderFocus( $table, $tag = "" ) {
  if( !$table || !$table->handle || !is_string( $tag ) )
    return false;

  $selected = 0;
  if( $tag !== "" ) {
    foreach( $table->orders as $index => $order ) {
      if( strcasecmp( $tag, $order["name"] ) === 0 ) {
        $selected = $index;
        break;
      }
    }
    if( !$selected )
      return false;
    $tag = $table->orders[$selected]["name"];
  }

  if( !letoDbfMove( $table, "o", "11;".$tag.";".$table->recno.";" ) )
    return false;
  $table->order = $selected;
  return true;
}

function letoDbfNumericKey( $key ) {
  if( is_int( $key ) )
    return (string) $key;
  if( is_float( $key ) && is_finite( $key ) )
    $key = json_encode( $key );
  if( !is_string( $key ) || strlen( $key ) > 255 || !is_numeric( $key ) )
    return null;

  $key = trim( $key );
  if( stripos( $key, "e" ) === false )
    return $key;
  /* Harbour's numeric key reader expects decimal text. */
  if( !preg_match( '/^([+-]?)([0-9]*)(?:\.([0-9]*))?[eE]([+-]?[0-9]+)$/D', $key, $parts ) )
    return null;
  $digits = $parts[2].$parts[3];
  $point = strlen( $parts[2] ) + (int) $parts[4];
  if( $point < -253 || $point > 255 )
    return null;
  if( $point <= 0 )
    return $parts[1]."0.".str_repeat( "0", -$point ).$digits;
  if( $point >= strlen( $digits ) )
    return $parts[1].str_pad( $digits, $point, "0" );
  return $parts[1].substr( $digits, 0, $point ).".".substr( $digits, $point );
}

function letoDbSeek( $table, $key, $keyLength = 0, $softSeek = false, $findLast = false,
                     $hideDeleted = false ) {
  if( !$table || !$table->handle || !$table->order || !is_int( $keyLength ) || $keyLength < 0 )
    return false;

  $order = $table->orders[$table->order];
  switch( $order["type"] ) {
    case "C":
      if( !is_string( $key ) )
        return false;
      $max = min( $order["size"], 255 );
      $key = substr( $key, 0, $keyLength ?: $max );
      if( strlen( $key ) > $max )
        return false;
      break;
    case "N":
      $key = letoDbfNumericKey( $key );
      break;
    case "D":
      if( $key instanceof DateTimeInterface )
        $key = $key->format( "Ymd" );
      if( !is_string( $key ) || letoDbfDate( $key ) === null )
        return false;
      break;
    case "L":
      if( is_bool( $key ) )
        $key = $key ? "T" : "F";
      if( $key !== "T" && $key !== "F" )
        return false;
      break;
    case "T":
      if( !( $key instanceof DateTimeInterface ) )
        return false;
      $key = $key->format( "YmdHisv" );
      break;
    default:
      return false;
  }

  if( $key === null || strlen( $key ) > 255 ||
      ( $order["type"] !== "C" && $keyLength && $keyLength !== strlen( $key ) ) )
    return false;

  $flags = 0x40 | ( $hideDeleted ? 1 : 0 ) | ( $softSeek ? 0x10 : 0 ) | ( $findLast ? 0x20 : 0 );
  return letoDbfMove( $table, "e", chr( $flags ).";".chr( strlen( $key ) ).$key );
}

function letoDbFound( $table ) { return $table && $table->handle && (bool) ( $table->flags & 0x10 ); }

function letoDbfMove( $table, $command, $params ) {
  if( !$table || $table->pending )
    return false;
  $reply = letoDbfCommand( $table, $command, $params );
  if( $reply === false || substr( $reply, 0, 1 ) !== "+" )
    return false;
  try {
    letoDbfReadRecord( new LetoDbfReply( substr( $reply, 1 ) ), $table );
    return true;
  } catch( UnexpectedValueException $error ) {
    return false;
  }
}

function letoDbGoTo( $table, $recno ) {
  return is_int( $recno ) && $recno >= 0 && $recno <= 0xffffffff &&
         letoDbfMove( $table, "g", $recno.";@;" );
}

function letoDbGoTop( $table, $hideDeleted = false ) {
  return letoDbfMove( $table, "g", "-1;".( $hideDeleted ? "A" : "@" ).";" );
}

function letoDbGoBottom( $table, $hideDeleted = false ) {
  return letoDbfMove( $table, "g", "-2;".( $hideDeleted ? "A" : "@" ).";" );
}

function letoDbSkip( $table, $offset = 1, $hideDeleted = false ) {
  return $table && is_int( $offset ) && $offset >= -2147483648 && $offset <= 2147483647 &&
         letoDbfMove( $table, "s", $offset.";".$table->recno.";".( $hideDeleted ? "A" : "@" ).";F;" );
}

function letoDbBof( $table ) { return (bool) ($table->flags & 1); }
function letoDbEof( $table ) { return (bool) ($table->flags & 2); }
function letoDbDeleted( $table ) { return (bool) ($table->flags & 8); }
function letoDbRecNo( $table ) { return $table->recno; }

function letoDbRecCount( $table ) {
  $reply = letoDbfCommand( $table, "y" );
  if( $reply === false || !preg_match( '/^\+([0-9]+);?$/D', $reply, $matches ) )
    return false;
  return $table->count = (int) $matches[1];
}

function letoDbFieldCount( $table ) { return count( $table->fields ); }
function letoDbFieldName( $table, $index ) { return $table->fields[$index - 1]["name"] ?? null; }
function letoDbFieldType( $table, $index ) { return $table->fields[$index - 1]["type"] ?? null; }
function letoDbFieldLen( $table, $index ) { return $table->fields[$index - 1]["size"] ?? null; }
function letoDbFieldDec( $table, $index ) { return $table->fields[$index - 1]["decimals"] ?? null; }

function letoDbFieldPos( $table, $name ) {
  foreach( $table->fields as $index => $field )
    if( strcasecmp( $field["name"], $name ) === 0 )
      return $index + 1;
  return 0;
}

function letoDbGetField( $table, $index ) {
  if( is_string( $index ) )
    $index = letoDbFieldPos( $table, $index );
  if( !$table->handle || letoDbEof( $table ) || !is_int( $index ) ||
      !isset( $table->fields[$index - 1] ) )
    return null;

  if( strpos( "MWPG", $table->fields[$index - 1]["type"] ) !== false ) {
    $reply = letoDbfCommand( $table, "m", "g;".$table->recno.";".$index.";" );
    return $reply === false ? null : letoDecodeMemo( $reply );
  }
  return $table->record[$index - 1];
}

/* Length-prefixed integer used inside 3.00 field and memo writes. */
function letoDbfPackedLength( $length ) {
  $bytes = rtrim( pack( "V", $length ), "\0" );
  if( $bytes === "" )
    $bytes = "\0";
  return chr( strlen( $bytes ) ).$bytes;
}

function letoDbfWritable( $table ) {
  return $table && $table->handle && !$table->readOnly && $table->conn["dbfWritable"];
}

function letoDbfFieldIndex( $table, $index ) {
  if( is_string( $index ) )
    $index = letoDbFieldPos( $table, $index );
  return is_int( $index ) && $index > 0 && isset( $table->fields[$index - 1] ) ? $index : 0;
}

/* Normalize decimal text and rule out width/scale overflow before sending. */
function letoDbfWriteDecimal( $value, $scale ) {
  $text = letoDbfNumericKey( $value );
  if( $text === null ||
      !preg_match( '/^([+-]?)([0-9]*)(?:\.([0-9]*))?$/D', $text, $parts ) )
    return null;

  $whole = ltrim( $parts[2], "0" );
  $fraction = rtrim( $parts[3] ?? "", "0" );
  if( strlen( $fraction ) > $scale )
    return null;

  $negative = $parts[1] === "-" && ( $whole !== "" || $fraction !== "" );
  return ( $negative ? "-" : "" ).( $whole === "" ? "0" : $whole ).
         ( $fraction === "" ? "" : ".".$fraction );
}

function letoDbfEncodeField( $field, $value, $length = null ) {
  $size = $field["size"];
  if( $field["generated"] ||
      ( $length !== null && ( $field["type"] !== "C" || !is_int( $length ) ||
                             $length < 0 || $length > $size ) ) )
    return null;

  switch( $field["type"] ) {
    case "C":
      if( !is_string( $value ) || ( $length !== null && $length > strlen( $value ) ) )
        return null;
      if( $length !== null )
        $value = substr( $value, 0, $length );
      $length = strlen( $value );
      if( $length > $size )
        return null;
      return ( $size > 255 ? letoDbfPackedLength( $length ) : chr( $length ) ).$value;

    case "N":
    case "F":
      $value = letoDbfWriteDecimal( $value, $field["decimals"] );
      if( $value === null )
        return null;
      $dot = strpos( $value, "." );
      $integerWidth = $dot === false ? strlen( $value ) : $dot;
      $decimals = $field["decimals"];
      if( strlen( $value ) > 255 || $integerWidth + ( $decimals ? $decimals + 1 : 0 ) > $size )
        return null;
      return chr( strlen( $value ) ).$value;

    case "L":
      return is_bool( $value ) ? ( $value ? "T" : "F" ) : null;

    case "D":
      if( $size !== 8 )
        return null;
      if( $value === null )
        return "        ";
      if( $value instanceof DateTimeInterface )
        $value = $value->format( "Ymd" );
      return is_string( $value ) && letoDbfDate( $value ) !== null ? $value : null;

    case "I":
    case "2":
    case "4":
    case "Y":
      if( !in_array( $size, [1, 2, 3, 4, 8], true ) )
        return null;
      $scale = $field["decimals"];
      $text = letoDbfWriteDecimal( $value, $scale );
      if( $text === null )
        return null;
      $parts = explode( ".", $text, 2 );
      $digits = ltrim( ltrim( $parts[0], "-" ).str_pad( $parts[1] ?? "", $scale, "0" ), "0" );
      $text = $digits === "" ? "0" : ( $text[0] === "-" ? "-" : "" ).$digits;
      $integer = (int) $text;
      if( (string) $integer !== $text )
        return null;
      if( $size < 8 ) {
        $limit = 1 << ( $size * 8 - 1 );
        if( $integer < -$limit || $integer >= $limit )
          return null;
      }
      return substr( pack( "P", $integer ), 0, $size );

    case "8":
    case "B":
    case "Z":
      return $size === 8 && is_numeric( $value ) && is_finite( (float) $value ) ?
             pack( "e", (float) $value ) : null;
  }
  return null;
}

function letoDbfCanUpdate( $table ) {
  return letoDbfWritable( $table ) && !letoDbEof( $table ) &&
         ( !$table->shared || ( $table->flags & 4 ) );
}

function letoDbRecLock( $table ) {
  if( !letoDbfWritable( $table ) || letoDbEof( $table ) )
    return false;
  if( letoDbfCanUpdate( $table ) )
    return true;
  return letoDbfMove( $table, "l", "r;".$table->recno.";0;" ) && letoDbfCanUpdate( $table );
}

function letoDbfWriteReply( $table, $reply ) {
  if( $reply === "++++" )
    return true;
  if( $reply === false || substr( $reply, 0, 1 ) !== "+" )
    return false;
  try {
    letoDbfReadRecord( new LetoDbfReply( substr( $reply, 1 ) ), $table );
    return true;
  } catch( UnexpectedValueException $error ) {
    return false;
  }
}

function letoDbRecUnlock( $table ) {
  if( !letoDbfWritable( $table ) || $table->pending || !$table->recno )
    return false;
  if( !$table->shared || !( $table->flags & 4 ) )
    return true;
  if( !letoDbfWriteReply( $table, letoDbfCommand( $table, "k", "r;".$table->recno.";" ) ) )
    return false;
  $table->flags &= ~4;
  return true;
}

function letoDbPutField( $table, $index, $value, $length = null ) {
  if( !letoDbfCanUpdate( $table ) || !( $index = letoDbfFieldIndex( $table, $index ) ) )
    return false;
  $data = letoDbfEncodeField( $table->fields[$index - 1], $value, $length );
  if( $data === null )
    return false;
  $table->pending[$index] = $data;
  return true;
}

function letoDbDiscardChanges( $table ) {
  if( !$table || !$table->handle )
    return false;
  $table->pending = [];
  return true;
}

function letoDbfFieldUpdates( $table, $fields ) {
  $data = count( $fields ).";0;";
  $wide = count( $table->fields ) > 255;
  foreach( $fields as $index => $value )
    $data .= ( $wide ? pack( "v", $index ) : chr( $index ) ).$value;
  return $data;
}

function letoDbPutRecord( $table, $commit = false ) {
  if( !letoDbfCanUpdate( $table ) )
    return false;
  if( !$table->pending )
    return !$commit || letoDbCommit( $table );

  $reply = letoDbfCommand( $table, "u",
                          " ".$table->recno.";".letoDbfFieldUpdates( $table, $table->pending ) );
  if( $reply !== "++++" )
    return false;

  $table->pending = [];
  /* Use a separate flush: the combined command also unlocks the row and
     can send a second acknowledgement to a single-socket client. */
  $flushed = !$commit || letoDbCommit( $table );
  /* A confirmed write must not be repeated if the read-back fails. */
  if( !letoDbGoTo( $table, $table->recno ) ) {
    $table->record = [];
    $table->flags |= 2;
  }
  return $flushed;
}

function letoDbAppend( $table, $unlockAll = true, $fields = [] ) {
  if( !letoDbfWritable( $table ) || $table->pending || !is_array( $fields ) )
    return false;

  $updates = [];
  foreach( $fields as $index => $value ) {
    if( !( $index = letoDbfFieldIndex( $table, $index ) ) )
      return false;
    $data = letoDbfEncodeField( $table->fields[$index - 1], $value );
    if( $data === null )
      return false;
    $updates[$index] = $data;
  }

  /* A leading zero requests the complete appended record, including generated fields. */
  return letoDbfMove( $table, "a", "0".( $unlockAll ? "1" : "0" ).";".
                     letoDbfFieldUpdates( $table, $updates ) );
}

function letoDbPutMemo( $table, $index, $value, $length = null ) {
  if( !letoDbfCanUpdate( $table ) || $table->pending || !is_string( $value ) ||
      !( $index = letoDbfFieldIndex( $table, $index ) ) ||
      strpos( "MWPG", $table->fields[$index - 1]["type"] ) === false )
    return false;

  $size = strlen( $value );
  if( $size > 0x7fffffff - 64 || ( $length !== null && $length !== $size ) )
    return false;
  return letoDbfCommand( $table, "m", "p;".$table->recno.";".$index.";".
                        letoDbfPackedLength( $size ).$value ) === "++++";
}

function letoDbCommit( $table ) {
  if( !letoDbfWritable( $table ) )
    return false;
  if( $table->pending )
    return letoDbPutRecord( $table, true );
  return letoDbfWriteReply( $table, letoDbfCommand( $table, "f", $table->recno.";" ) );
}

?>
