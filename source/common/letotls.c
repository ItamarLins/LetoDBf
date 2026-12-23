#include "hbapi.h"
#include "funcleto.h"
#include "letotls.h"

#if defined( LETO_TLS )
#include <openssl/ssl.h>
#include <openssl/err.h>
#include <openssl/x509v3.h>
#include <openssl/crypto.h>
#include <sys/stat.h>
#if defined( HB_OS_WIN )
#include <winsock2.h>
#include <ws2tcpip.h>
#else
#include <errno.h>
#include <fcntl.h>
#include <sys/select.h>
#include <sys/socket.h>
#include <arpa/inet.h>
#endif

int leto_tlsStopToken( void * tls, unsigned char token[ 32 ] )
{
   static const char label[] = "EXPORTER-LetoDBf-local-shutdown-v1";
   static const unsigned char context[] = LETO_PASSWORD;
   return tls && SSL_export_keying_material( ( SSL * ) tls, token, 32,
      label, sizeof( label ) - 1, context, sizeof( context ) - 1, 1 ) == 1;
}

int leto_tlsCheckStopToken( void * tls, const unsigned char token[ 32 ] )
{
   unsigned char expected[ 32 ];
   int ok = leto_tlsStopToken( tls, expected ) &&
            CRYPTO_memcmp( expected, token, sizeof( expected ) ) == 0;
   OPENSSL_cleanse( expected, sizeof( expected ) );
   return ok;
}

/* OpenSSL's socket BIO may raise SIGPIPE on Unix when a peer disconnects. */
#if ! defined( HB_OS_WIN ) && defined( MSG_NOSIGNAL )
#include <stdint.h>
static BIO_METHOD * s_socketMethod;
static CRYPTO_ONCE s_socketOnce = CRYPTO_ONCE_STATIC_INIT;

static int leto_bioCreate( BIO * bio )
{
   BIO_set_init( bio, 1 );
   return 1;
}

static int leto_bioDestroy( BIO * bio )
{
   if( bio )
      BIO_set_data( bio, NULL );
   return 1;
}

static int leto_bioRead( BIO * bio, char * buffer, int size )
{
   int rc;
   BIO_clear_retry_flags( bio );
   rc = ( int ) recv( ( HB_SOCKET ) ( intptr_t ) BIO_get_data( bio ), buffer, size, 0 );
   if( rc < 0 && ( errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR ) )
      BIO_set_retry_read( bio );
   return rc;
}

static int leto_bioWrite( BIO * bio, const char * buffer, int size )
{
   int rc;
   BIO_clear_retry_flags( bio );
   rc = ( int ) send( ( HB_SOCKET ) ( intptr_t ) BIO_get_data( bio ), buffer, size, MSG_NOSIGNAL );
   if( rc < 0 && ( errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR ) )
      BIO_set_retry_write( bio );
   return rc;
}

static long leto_bioControl( BIO * bio, int command, long number, void * pointer )
{
   ( void ) bio;
   ( void ) number;
   ( void ) pointer;
   return command == BIO_CTRL_FLUSH ? 1 : 0;
}

static void leto_bioInit( void )
{
   BIO_METHOD * method = BIO_meth_new( BIO_get_new_index() | BIO_TYPE_SOURCE_SINK, "Leto socket" );
   if( method && BIO_meth_set_create( method, leto_bioCreate ) &&
       BIO_meth_set_destroy( method, leto_bioDestroy ) &&
       BIO_meth_set_read( method, leto_bioRead ) &&
       BIO_meth_set_write( method, leto_bioWrite ) &&
       BIO_meth_set_ctrl( method, leto_bioControl ) )
      s_socketMethod = method;
   else
      BIO_meth_free( method );
}
#endif

static int leto_tlsSocket( SSL * ssl, HB_SOCKET socket )
{
#if ! defined( HB_OS_WIN ) && defined( MSG_NOSIGNAL )
   BIO * bio;
   if( ! CRYPTO_THREAD_run_once( &s_socketOnce, leto_bioInit ) || ! s_socketMethod )
      return 0;
   bio = BIO_new( s_socketMethod );
   if( ! bio )
      return 0;
   BIO_set_data( bio, ( void * ) ( intptr_t ) socket );
   SSL_set_bio( ssl, bio, bio );
   return 1;
#else
   #if defined( SO_NOSIGPIPE )
   int enabled = 1;
   if( setsockopt( socket, SOL_SOCKET, SO_NOSIGPIPE, &enabled, sizeof( enabled ) ) != 0 )
      return 0;
   #endif
   return SSL_set_fd( ssl, ( int ) socket );
#endif
}

int leto_tlsEnabled( void )
{
   const char * mode = getenv( "LETO_TRANSPORT" );
   /* Only the exact legacy value opts out. Unknown values fail closed. */
   return ! mode || strcmp( mode, "legacy" ) != 0;
}

static int leto_tlsNonblocking( HB_SOCKET socket, int enable
#if ! defined( HB_OS_WIN )
                               , int * original
#endif
                               )
{
#if defined( HB_OS_WIN )
   u_long mode = enable ? 1 : 0;
   return ioctlsocket( socket, FIONBIO, &mode ) == 0;
#else
   if( enable )
   {
      *original = fcntl( socket, F_GETFL, 0 );
      return *original >= 0 && fcntl( socket, F_SETFL, *original | O_NONBLOCK ) == 0;
   }
   return fcntl( socket, F_SETFL, *original ) == 0;
#endif
}

static int leto_tlsHandshake( SSL * ssl, HB_SOCKET socket, int server, int timeout )
{
   int result = 0;
#if ! defined( HB_OS_WIN )
   int original = 0;
   if( socket >= FD_SETSIZE )
      return 0;
#endif
   if( ! leto_tlsNonblocking( socket, 1
#if ! defined( HB_OS_WIN )
                              , &original
#endif
                              ) )
      return 0;
   for( ;; )
   {
      int rc;
      ERR_clear_error();
      rc = server ? SSL_accept( ssl ) : SSL_connect( ssl );
      int err;
      fd_set reads, writes;
      struct timeval tv;
      if( rc == 1 )
      {
         result = 1;
         break;
      }
      err = SSL_get_error( ssl, rc );
      if( err != SSL_ERROR_WANT_READ && err != SSL_ERROR_WANT_WRITE )
         break;
      FD_ZERO( &reads );
      FD_ZERO( &writes );
      if( err == SSL_ERROR_WANT_READ )
         FD_SET( socket, &reads );
      else
         FD_SET( socket, &writes );
      tv.tv_sec = timeout / 1000;
      tv.tv_usec = ( timeout % 1000 ) * 1000;
      if( select( ( int ) socket + 1, &reads, &writes, NULL, &tv ) <= 0 )
         break;
   }
   if( ! leto_tlsNonblocking( socket, 0
#if ! defined( HB_OS_WIN )
                               , &original
#endif
                               ) )
      result = 0;
   return result;
}

static SSL_CTX * leto_tlsContextCreate( int server )
{
   SSL_CTX * ctx = SSL_CTX_new( server ? TLS_server_method() : TLS_client_method() );
   if( ! ctx )
      return NULL;
   if( ! SSL_CTX_set_min_proto_version( ctx, TLS1_3_VERSION ) ||
       ! SSL_CTX_set_max_proto_version( ctx, TLS1_3_VERSION ) ||
       ! SSL_CTX_set_ciphersuites( ctx, "TLS_CHACHA20_POLY1305_SHA256" ) )
      goto fail;
   if( server )
   {
      const char * cert = getenv( "LETO_TLS_CERT" );
      const char * key = getenv( "LETO_TLS_KEY" );
      if( ! cert || ! *cert || ! key || ! *key ||
          ! SSL_CTX_use_certificate_chain_file( ctx, cert ) ||
          ! SSL_CTX_use_PrivateKey_file( ctx, key, SSL_FILETYPE_PEM ) ||
          ! SSL_CTX_check_private_key( ctx ) )
         goto fail;
      SSL_CTX_set_num_tickets( ctx, 0 );
   }
   else
   {
      const char * ca = getenv( "LETO_TLS_CA" );
      SSL_CTX_set_verify( ctx, SSL_VERIFY_PEER, NULL );
      if( ca && *ca ? ! SSL_CTX_load_verify_locations( ctx, ca, NULL ) :
                      ! SSL_CTX_set_default_verify_paths( ctx ) )
         goto fail;
   }
   return ctx;
fail:
   SSL_CTX_free( ctx );
   return NULL;
}

typedef struct
{
   SSL_CTX * ctx;
   char * firstPath;
   char * secondPath;
   struct stat firstStat;
   struct stat secondStat;
} LETO_TLS_CONTEXT_CACHE;

static CRYPTO_ONCE s_contextOnce = CRYPTO_ONCE_STATIC_INIT;
static CRYPTO_RWLOCK * s_contextLock;
static LETO_TLS_CONTEXT_CACHE s_contextCache[ 2 ];

static void leto_tlsContextInit( void )
{
   s_contextLock = CRYPTO_THREAD_lock_new();
}

static int leto_tlsSameFile( const struct stat * a, const struct stat * b )
{
   return a->st_dev == b->st_dev && a->st_ino == b->st_ino &&
          a->st_mode == b->st_mode && a->st_size == b->st_size &&
          a->st_mtime == b->st_mtime
#if defined( __linux__ )
          && a->st_mtim.tv_nsec == b->st_mtim.tv_nsec
#endif
          ;
}

/* Share immutable contexts. Each caller receives its own reference.
 * System trust stores are loaded per connection because their paths and
 * contents are controlled outside LetoDBf.
 */
static SSL_CTX * leto_tlsContext( int server )
{
   const char * first = getenv( server ? "LETO_TLS_CERT" : "LETO_TLS_CA" );
   const char * second = server ? getenv( "LETO_TLS_KEY" ) : NULL;
   LETO_TLS_CONTEXT_CACHE * cache;
   struct stat firstStat, secondStat, checkFirst, checkSecond;
   SSL_CTX * result = NULL;

   if( ! first || ! *first || ( server && ( ! second || ! *second ) ) )
      return leto_tlsContextCreate( server );
   if( ! CRYPTO_THREAD_run_once( &s_contextOnce, leto_tlsContextInit ) ||
       ! s_contextLock || ! CRYPTO_THREAD_write_lock( s_contextLock ) )
      return NULL;

   cache = &s_contextCache[ server ? 1 : 0 ];
   if( stat( first, &firstStat ) != 0 || ( server && stat( second, &secondStat ) != 0 ) )
      goto invalidate;
   if( cache->ctx && strcmp( cache->firstPath, first ) == 0 &&
       ( ! server || strcmp( cache->secondPath, second ) == 0 ) &&
       leto_tlsSameFile( &cache->firstStat, &firstStat ) &&
       ( ! server || leto_tlsSameFile( &cache->secondStat, &secondStat ) ) )
   {
      if( SSL_CTX_up_ref( cache->ctx ) )
         result = cache->ctx;
      goto done;
   }

invalidate:
   SSL_CTX_free( cache->ctx );
   cache->ctx = NULL;
   if( cache->firstPath )
      hb_xfree( cache->firstPath );
   if( cache->secondPath )
      hb_xfree( cache->secondPath );
   cache->firstPath = cache->secondPath = NULL;

   if( stat( first, &firstStat ) != 0 || ( server && stat( second, &secondStat ) != 0 ) )
      goto done;
   result = leto_tlsContextCreate( server );
   if( ! result )
      goto done;
   if( stat( first, &checkFirst ) != 0 || ! leto_tlsSameFile( &firstStat, &checkFirst ) ||
       ( server && ( stat( second, &checkSecond ) != 0 ||
                     ! leto_tlsSameFile( &secondStat, &checkSecond ) ) ) ||
       ! SSL_CTX_up_ref( result ) )
   {
      SSL_CTX_free( result );
      result = NULL;
      goto done;
   }
   cache->ctx = result;
   cache->firstPath = hb_strdup( first );
   cache->firstStat = firstStat;
   if( server )
   {
      cache->secondPath = hb_strdup( second );
      cache->secondStat = secondStat;
   }
done:
   CRYPTO_THREAD_unlock( s_contextLock );
   return result;
}

void * leto_tlsConnect( HB_SOCKET socket, const char * host, int timeout )
{
   SSL_CTX * ctx = leto_tlsContext( 0 );
   SSL * ssl = ctx ? SSL_new( ctx ) : NULL;
   unsigned char addr[ 16 ];
   int ip;
   if( ctx )
      SSL_CTX_free( ctx );
   if( ! ssl )
      return NULL;
   if( ! host || ! *host )
      goto fail;
   ip = inet_pton( AF_INET, host, addr ) == 1 || inet_pton( AF_INET6, host, addr ) == 1;
   if( ip )
   {
      if( ! X509_VERIFY_PARAM_set1_ip_asc( SSL_get0_param( ssl ), host ) )
         goto fail;
   }
   else if( ! X509_VERIFY_PARAM_set1_host( SSL_get0_param( ssl ), host, 0 ) || ! SSL_set_tlsext_host_name( ssl, host ) )
      goto fail;
   if( ! leto_tlsSocket( ssl, socket ) ||
       ! leto_tlsHandshake( ssl, socket, 0, timeout > 0 ? timeout : 10000 ) ||
       SSL_get_verify_result( ssl ) != X509_V_OK )
      goto fail;
   return ssl;
fail:
   SSL_free( ssl );
   return NULL;
}

void * leto_tlsAccept( HB_SOCKET socket, int timeout )
{
   SSL_CTX * ctx = leto_tlsContext( 1 );
   SSL * ssl = ctx ? SSL_new( ctx ) : NULL;
   if( ctx )
      SSL_CTX_free( ctx );
   if( ! ssl )
      return NULL;
   if( ! leto_tlsSocket( ssl, socket ) ||
       ! leto_tlsHandshake( ssl, socket, 1, timeout > 0 ? timeout : 10000 ) )
   {
      SSL_free( ssl );
      return NULL;
   }
   return ssl;
}

long leto_tlsRead( void * tls, void * buffer, unsigned long size )
{
   ERR_clear_error();
   int rc = SSL_read( ( SSL * ) tls, buffer, ( int ) ( size > 16384 ? 16384 : size ) );
   if( rc > 0 )
      return rc;
#if defined( HB_OS_WIN )
   WSASetLastError( WSAECONNRESET );
#else
   errno = EIO;
#endif
   return -1;
}

long leto_tlsWrite( void * tls, const void * buffer, unsigned long size )
{
   ERR_clear_error();
   int rc = SSL_write( ( SSL * ) tls, buffer, ( int ) ( size > 16384 ? 16384 : size ) );
   if( rc > 0 )
      return rc;
#if defined( HB_OS_WIN )
   WSASetLastError( WSAECONNRESET );
#else
   errno = EIO;
#endif
   return -1;
}

int leto_tlsPending( void * tls )
{
   return tls && SSL_pending( ( SSL * ) tls ) > 0;
}

void leto_tlsClose( void * tls )
{
   if( tls )
      SSL_free( ( SSL * ) tls );
}
#endif
