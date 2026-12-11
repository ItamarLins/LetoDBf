/* Optional SQLite extension to the LetoDBf 3.00 protocol. */
#ifndef LETOSQLT_H_
#define LETOSQLT_H_

#define LETO_SQLT_PROBE "Y;SQLite;0;"
#define LETO_SQLT_REPLY "+SQLT1;"
#define LETO_SQLT_HEADER 12  /* command, separator, action, open mode, 64-bit handle */
#define LETO_SQLT_LIMIT ( 1024 * 1024 )
#define LETO_SQLT_READONLY 1
#define LETO_SQLT_READWRITE 2
#define LETO_SQLT_CREATE 4

#endif
