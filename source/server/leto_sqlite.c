/* Optional SQLite support for LetoDBf. */
#include "srvleto.h"
#include "hbapiitm.h"
#include "letosqlt.h"
#include <sqlite3.h>
extern void leto_SendAnswer( PUSERSTRU user, const char * data, HB_ULONG len );

#define LETO_SQLT_MAX_OPEN 64

typedef struct
{
   sqlite3 * db;
   sqlite3_stmt * stmt;
   HB_MAXINT id;
} LETOSQLTDB;

static PHB_ITEM s_databases;
static HB_MAXINT s_nextId;
static HB_CRITICAL_NEW( s_idLock );

HB_FUNC( LETO_SQLT_CONFIG )
{
   PHB_ITEM databases = hb_param( 1, HB_IT_ARRAY );
   HB_SIZE i, count = databases ? hb_arrayLen( databases ) : 0;
   HB_U32 seed;

   /* Called once before accepting connections. */
   sqlite3_randomness( sizeof( seed ), &seed );
   s_nextId = ( HB_MAXINT ) ( seed & 0x3fffffffU ) * 0x100000000ULL;
   s_databases = hb_itemArrayNew( 0 );
   for( i = 1; i <= count; ++i )
   {
      PHB_ITEM entry = hb_arrayGetItemPtr( databases, i );
      const char * alias = hb_arrayGetCPtr( entry, 1 );
      const char * path = hb_arrayGetCPtr( entry, 2 );

#if defined( HB_OS_WIN )
      if( alias[ 0 ] && path[ 0 ] && path[ 1 ] == ':' &&
          ( path[ 2 ] == '\\' || path[ 2 ] == '/' ) )
#else
      if( alias[ 0 ] && path[ 0 ] == '/' && path[ 1 ] )
#endif
         hb_arrayAdd( s_databases, entry );
   }
}

HB_BOOL leto_SqltEnabled( PUSERSTRU user )
{
   return user->szVersion && ! user->bCloseConnection && s_databases &&
          hb_arrayLen( s_databases ) > 0;
}

static void leto_SqltCloseDb( LETOSQLTDB * handle )
{
   sqlite3_finalize( handle->stmt );
   sqlite3_close( handle->db );
   memset( handle, 0, sizeof( *handle ) );
}

void leto_SqltDisconnect( PUSERSTRU user )
{
   LETOSQLTDB * handles = ( LETOSQLTDB * ) user->pSqlite;
   int i;

   if( handles )
   {
      for( i = 0; i < LETO_SQLT_MAX_OPEN; ++i )
         if( handles[ i ].db )
            leto_SqltCloseDb( &handles[ i ] );
      hb_xfree( handles );
      user->pSqlite = NULL;
   }
}

static int leto_SqltAuthorize( void * context, int action, const char * first,
                               const char * second, const char * database,
                               const char * trigger )
{
   HB_SYMBOL_UNUSED( context );
   HB_SYMBOL_UNUSED( first );
   HB_SYMBOL_UNUSED( trigger );

   if( database && strcmp( database, "main" ) && strcmp( database, "temp" ) )
      return SQLITE_DENY;

   switch( action )
   {
      case SQLITE_ATTACH:
      case SQLITE_DETACH:
      case SQLITE_PRAGMA:
      case SQLITE_CREATE_VTABLE:
      case SQLITE_DROP_VTABLE:
         return SQLITE_DENY;
      case SQLITE_FUNCTION:
         if( second && ! hb_stricmp( second, "load_extension" ) )
            return SQLITE_DENY;
   }
   return SQLITE_OK;
}

static HB_MAXINT leto_SqltOpen( PUSERSTRU user, const char * alias, int mode, HB_BOOL canWrite )
{
   HB_SIZE i, count = hb_arrayLen( s_databases );
   const char * path = NULL;
   LETOSQLTDB * handles;
   sqlite3 * db = NULL;
   int slot;

   if( mode == 0 )
      mode = canWrite ? LETO_SQLT_READWRITE : LETO_SQLT_READONLY;
   if( mode != LETO_SQLT_READONLY &&
       ( ! canWrite || ( mode != LETO_SQLT_READWRITE &&
                         mode != ( LETO_SQLT_READWRITE | LETO_SQLT_CREATE ) ) ) )
      return -1;

   for( i = 1; i <= count; ++i )
   {
      PHB_ITEM entry = hb_arrayGetItemPtr( s_databases, i );
      if( ! hb_stricmp( alias, hb_arrayGetCPtr( entry, 1 ) ) )
      {
         path = hb_arrayGetCPtr( entry, 2 );
         break;
      }
   }
   if( ! path )
      return -1;

   if( ! user->pSqlite )
      user->pSqlite = hb_xgrabz( LETO_SQLT_MAX_OPEN * sizeof( LETOSQLTDB ) );
   handles = ( LETOSQLTDB * ) user->pSqlite;
   for( slot = 0; slot < LETO_SQLT_MAX_OPEN && handles[ slot ].db; ++slot )
      ;
   if( slot == LETO_SQLT_MAX_OPEN )
      return -1;

   /* Never pass client flags or a client filename to SQLite. */
   mode = mode == LETO_SQLT_READONLY ? SQLITE_OPEN_READONLY :
          SQLITE_OPEN_READWRITE | ( mode & LETO_SQLT_CREATE ? SQLITE_OPEN_CREATE : 0 );
#ifdef SQLITE_OPEN_NOFOLLOW
   mode |= SQLITE_OPEN_NOFOLLOW;
#endif
   if( sqlite3_open_v2( path, &db, mode, NULL ) != SQLITE_OK )
   {
      sqlite3_close( db );
      return -1;
   }

   if( sqlite3_db_config( db, SQLITE_DBCONFIG_DEFENSIVE, 1, NULL ) != SQLITE_OK ||
       sqlite3_db_config( db, SQLITE_DBCONFIG_TRUSTED_SCHEMA, 0, NULL ) != SQLITE_OK ||
       sqlite3_drop_modules( db, NULL ) != SQLITE_OK ||
       sqlite3_set_authorizer( db, leto_SqltAuthorize, NULL ) != SQLITE_OK )
   {
      sqlite3_close( db );
      return -1;
   }
   sqlite3_limit( db, SQLITE_LIMIT_LENGTH, LETO_SQLT_LIMIT );
   sqlite3_limit( db, SQLITE_LIMIT_SQL_LENGTH, LETO_SQLT_LIMIT );
   sqlite3_limit( db, SQLITE_LIMIT_ATTACHED, 0 );

   hb_threadEnterCriticalSection( &s_idLock );
   handles[ slot ].id = ++s_nextId;
   hb_threadLeaveCriticalSection( &s_idLock );
   handles[ slot ].db = db;
   return handles[ slot ].id;
}

static void leto_SqltRow( LETOSQLTDB * handle, PHB_ITEM result )
{
   sqlite3_stmt * stmt = handle->stmt;
   int status = sqlite3_step( stmt );

   if( status == SQLITE_ROW )
   {
      int column, count = sqlite3_column_count( stmt );
      PHB_ITEM cell = hb_itemNew( NULL );
      HB_SIZE bytes = 0;

      hb_arrayNew( result, count );
      for( column = 0; column < count; ++column )
      {
         int type = sqlite3_column_type( stmt, column );
         hb_arrayNew( cell, 2 );
         hb_arraySetNI( cell, 1, type );

         switch( type )
         {
            case SQLITE_INTEGER:
               hb_arraySetNInt( cell, 2, sqlite3_column_int64( stmt, column ) );
               break;
            case SQLITE_FLOAT:
               hb_arraySetND( cell, 2, sqlite3_column_double( stmt, column ) );
               break;
            case SQLITE_TEXT:
            case SQLITE_BLOB:
            {
               const void * value = type == SQLITE_TEXT
                                    ? ( const void * ) sqlite3_column_text( stmt, column )
                                    : sqlite3_column_blob( stmt, column );
               int size = sqlite3_column_bytes( stmt, column );
               bytes += size;
               if( bytes > LETO_SQLT_LIMIT )
               {
                  hb_itemPutNI( result, -1 );
                  break;
               }
               hb_arraySetCL( cell, 2, value ? ( const char * ) value : "", size );
               break;
            }
         }
         if( ! HB_IS_ARRAY( result ) )
            break;
         hb_arraySetForward( result, column + 1, cell );
      }
      hb_itemRelease( cell );
      if( HB_IS_ARRAY( result ) )
         return;
   }
   hb_itemPutNI( result, status == SQLITE_DONE ? 0 : -1 );
   sqlite3_finalize( stmt );
   handle->stmt = NULL;
}

static void leto_SqltSelect( LETOSQLTDB * handle, const char * sql, PHB_ITEM result )
{
   const char * tail;
   sqlite3_stmt * stmt = NULL;
   int status;

   sqlite3_finalize( handle->stmt );
   handle->stmt = NULL;
   status = sqlite3_prepare_v2( handle->db, sql, -1, &stmt, &tail );
   if( status == SQLITE_OK && stmt && sqlite3_stmt_readonly( stmt ) &&
       sqlite3_column_count( stmt ) )
   {
      /* Only one statement may be evaluated by SELECT. */
      sqlite3_stmt * extra = NULL;
      status = sqlite3_prepare_v2( handle->db, tail, -1, &extra, NULL );
      if( status == SQLITE_OK && ! extra )
      {
         handle->stmt = stmt;
         leto_SqltRow( handle, result );
         return;
      }
      sqlite3_finalize( extra );
   }
   sqlite3_finalize( stmt );
}

void leto_SqltCommand( PUSERSTRU user, const char * data, HB_BOOL canWrite )
{
   PHB_ITEM result = hb_itemPutNI( NULL, -1 );
   HB_SIZE len;
   char * serialized, * answer;

   if( leto_SqltEnabled( user ) && user->ulDataLen >= LETO_SQLT_HEADER &&
       user->ulDataLen <= LETO_SQLT_HEADER + LETO_SQLT_LIMIT )
   {
      const char action = data[ 0 ];
      const char * payload = data + LETO_SQLT_HEADER - 2;
      HB_SIZE size = user->ulDataLen - LETO_SQLT_HEADER;

      if( ! memchr( payload, '\0', size ) )
      {
         char * arg = hb_strndup( payload, size );
         if( action == 'O' )
            hb_itemPutNInt( result, leto_SqltOpen( user, arg, ( unsigned char ) data[ 1 ], canWrite ) );
         else if( user->pSqlite )
         {
            LETOSQLTDB * handles = ( LETOSQLTDB * ) user->pSqlite;
            HB_MAXINT id = ( HB_MAXINT ) HB_GET_LE_UINT64( data + 2 );
            int slot;

            for( slot = 0; slot < LETO_SQLT_MAX_OPEN; ++slot )
            {
               LETOSQLTDB * handle = &handles[ slot ];
               if( ! handle->db || handle->id != id )
                  continue;

               switch( action )
               {
                  case 'C':
                     leto_SqltCloseDb( handle );
                     hb_itemPutNI( result, 0 );
                     break;
                  case 'E':
                     hb_itemPutNI( result, sqlite3_exec( handle->db, arg, NULL, NULL, NULL ) );
                     break;
                  case 'S':
                     leto_SqltSelect( handle, arg, result );
                     break;
                  case 'N':
                     if( handle->stmt )
                        leto_SqltRow( handle, result );
                     else
                        hb_itemPutNI( result, 0 );
                     break;
                  case 'H':
                     hb_itemPutNI( result, sqlite3_changes( handle->db ) );
                     break;
               }
               break;
            }
         }
         hb_xfree( arg );
      }
   }

   serialized = hb_itemSerialize( result, HB_SERIALIZE_NUMSIZE, &len );
   answer = ( char * ) hb_xgrab( len + 1 );
   answer[ 0 ] = '+';
   memcpy( answer + 1, serialized, len );
   leto_SendAnswer( user, answer, ( HB_ULONG ) len + 1 );
   hb_xfree( answer );
   hb_xfree( serialized );
   hb_itemRelease( result );
}
