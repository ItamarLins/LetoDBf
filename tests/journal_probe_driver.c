/* Disposable interception probe. Never use this driver for production writes. */
#define _HB_FILE_IMPLEMENTATION_
#include "hbapi.h"
#include "hbapifs.h"
#include "hbapiitm.h"
#include <stdio.h>
#include <string.h>

typedef struct
{
   const HB_FILE_FUNCS * funcs;
   PHB_FILE inner;
   char name[ HB_PATH_MAX ];
} PROBE_FILE;

static HB_FILE_FUNCS probeFuncs;
static const char * physical( const char * name )
{
   return strncmp( name, "jprobe:", 7 ) == 0 ? name + 7 : name;
}
static HB_BOOL acceptFile( PHB_FILE_FUNCS funcs, const char * name )
{
   HB_SYMBOL_UNUSED( funcs );
   return physical( name ) != name;
}
static HB_BOOL existsFile( PHB_FILE_FUNCS funcs, const char * name, char * result )
{
   HB_SYMBOL_UNUSED( funcs );
   return hb_fileExists( physical( name ), result );
}
static HB_BOOL deleteFile( PHB_FILE_FUNCS funcs, const char * name )
{
   HB_SYMBOL_UNUSED( funcs );
   fprintf( stderr, "DELETE %s\n", physical( name ) );
   return hb_fileDelete( physical( name ) );
}
static PHB_FILE openFile( PHB_FILE_FUNCS funcs, const char * name, const char * ext,
                         HB_FATTR flags, const char * paths, PHB_ITEM error )
{
   PHB_FILE inner = hb_fileExtOpen( physical( name ), ext, flags & ~FXO_COPYNAME, paths, error );
   PROBE_FILE * file;
   if( ! inner )
      return NULL;
   file = ( PROBE_FILE * ) hb_xgrab( sizeof( PROBE_FILE ) );
   file->funcs = funcs;
   file->inner = inner;
   hb_strncpy( file->name, physical( name ), sizeof( file->name ) - 1 );
   fprintf( stderr, "OPEN %s\n", file->name );
   return ( PHB_FILE ) file;
}
#define INNER(f) ( ( ( PROBE_FILE * ) ( f ) )->inner )
#define NAME(f) ( ( ( PROBE_FILE * ) ( f ) )->name )
static void closeFile( PHB_FILE f ) { hb_fileClose( INNER( f ) ); hb_xfree( f ); }
static HB_BOOL lockFile( PHB_FILE f, HB_FOFFSET a, HB_FOFFSET b, int t ) { return hb_fileLock( INNER( f ), a, b, t ); }
static int lockTestFile( PHB_FILE f, HB_FOFFSET a, HB_FOFFSET b, int t ) { return hb_fileLockTest( INNER( f ), a, b, t ); }
static HB_SIZE readFile( PHB_FILE f, void * b, HB_SIZE n, HB_MAXINT t ) { return hb_fileRead( INNER( f ), b, n, t ); }
static HB_SIZE readAtFile( PHB_FILE f, void * b, HB_SIZE n, HB_FOFFSET o ) { return hb_fileReadAt( INNER( f ), b, n, o ); }
static HB_SIZE writeFile( PHB_FILE f, const void * b, HB_SIZE n, HB_MAXINT t )
{
   fprintf( stderr, "WRITE %s %zu\n", NAME( f ), ( size_t ) n );
   return hb_fileWrite( INNER( f ), b, n, t );
}
static HB_SIZE writeAtFile( PHB_FILE f, const void * b, HB_SIZE n, HB_FOFFSET o )
{
   fprintf( stderr, "WRITEAT %s %lld %zu\n", NAME( f ), ( long long ) o, ( size_t ) n );
   return hb_fileWriteAt( INNER( f ), b, n, o );
}
static HB_BOOL truncFile( PHB_FILE f, HB_FOFFSET o )
{
   fprintf( stderr, "TRUNC %s %lld\n", NAME( f ), ( long long ) o );
   return hb_fileTruncAt( INNER( f ), o );
}
static HB_FOFFSET seekFile( PHB_FILE f, HB_FOFFSET o, HB_USHORT t ) { return hb_fileSeek( INNER( f ), o, t ); }
static HB_FOFFSET sizeFile( PHB_FILE f ) { return hb_fileSize( INNER( f ) ); }
static HB_BOOL eofFile( PHB_FILE f ) { return hb_fileEof( INNER( f ) ); }
static void flushFile( PHB_FILE f, HB_BOOL dirty ) { hb_fileFlush( INNER( f ), dirty ); }
static void commitFile( PHB_FILE f )
{
   fprintf( stderr, "COMMIT %s\n", NAME( f ) );
   hb_fileCommit( INNER( f ) );
}
static HB_BOOL configureFile( PHB_FILE f, int i, PHB_ITEM v ) { return hb_fileConfigure( INNER( f ), i, v ); }
static HB_FHANDLE handleFile( PHB_FILE f ) { return hb_fileHandle( INNER( f ) ); }

HB_FUNC( JOURNALPROBEREGISTER )
{
   static HB_BOOL registered = HB_FALSE;
   if( ! registered )
   {
      probeFuncs.Accept = acceptFile;
      probeFuncs.Exists = existsFile;
      probeFuncs.Delete = deleteFile;
      probeFuncs.Open = openFile;
      probeFuncs.Close = closeFile;
      probeFuncs.Lock = lockFile;
      probeFuncs.LockTest = lockTestFile;
      probeFuncs.Read = readFile;
      probeFuncs.Write = writeFile;
      probeFuncs.ReadAt = readAtFile;
      probeFuncs.WriteAt = writeAtFile;
      probeFuncs.TruncAt = truncFile;
      probeFuncs.Seek = seekFile;
      probeFuncs.Size = sizeFile;
      probeFuncs.Eof = eofFile;
      probeFuncs.Flush = flushFile;
      probeFuncs.Commit = commitFile;
      probeFuncs.Configure = configureFile;
      probeFuncs.Handle = handleFile;
      registered = hb_fileRegisterPart( &probeFuncs );
   }
   hb_retl( registered );
}
