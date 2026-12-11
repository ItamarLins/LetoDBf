REQUEST LETO

PROCEDURE Main( cPort, cMode )
   LOCAL cServer := "//127.0.0.1:" + cPort + "/"
   LOCAL pDb, pReadOnly, cBinary := "A" + Chr( 0 ) + "B"
   LOCAL cWide := Replicate( "X", 100000 )

   Check( leto_Connect( cServer ) >= 0, "Connect using protocol 3.00: " + hb_ntos( leto_Connect_Err() ) )
   Check( "3.00" $ leto_GetServerVersion(), "Server still advertises protocol 3.00" )
   IF cMode == "disabled"
      Check( ! leto_sqlt_supported(), "Server reports SQLite disabled" )
      Check( Empty( leto_sqlt_create( "inventory" ) ), "Create disabled" )
      Check( "3.00" $ leto_GetServerVersion(), "Legacy request still works" )
   ELSE
      Check( leto_sqlt_supported(), "Server reports SQLite enabled" )
      Check( Empty( leto_sqlt_create( "unknown" ) ), "Unknown alias rejected" )
      Check( Empty( leto_sqlt_open( "../inventory.sqlite" ) ), "Path rejected" )
      Check( Empty( leto_sqlt_open( "inventory", 70 ) ), "URI mode rejected" )
      pDb := leto_sqlt_create( "inventory" )
      Check( ! Empty( pDb ) .AND. leto_sqlt_db_id( pDb ) > 0, "Configured database opened" )
      Check( leto_sqlt_exec( pDb, "CREATE TABLE items (id INTEGER, price REAL, name TEXT, data BLOB)" ) == 0, "Create table" )
      Check( leto_sqlt_exec( pDb, "INSERT INTO items VALUES (9223372036854775807, 1.25, 'A;B', x'410042');" + ;
                                "INSERT INTO items VALUES (2, 0, NULL, x'');" ) == 0, "Insert rows" )
      Check( leto_sqlt_changes( pDb ) == 1, "SQLite changes" )
      Check( leto_sqlt_exec( pDb, "ATTACH ':memory:' AS other" ) != 0, "ATTACH denied" )
      Check( leto_sqlt_exec( pDb, "VACUUM INTO 'unexpected.db'" ) != 0, "VACUUM INTO denied" )
      Check( leto_sqlt_exec( pDb, "PRAGMA writable_schema=ON" ) != 0, "PRAGMA denied" )
      Check( leto_sqlt_exec( pDb, "SELECT load_extension('missing')" ) != 0, "Extension loading denied" )
      Check( leto_sqlt_select( pDb, "DELETE FROM items RETURNING id" ) == -1, "SELECT cannot write" )
      Check( leto_sqlt_select( pDb, "SELECT id, price, name, data FROM items ORDER BY rowid" ) == 4, "Select columns" )
      Check( leto_sqlt_column_count( pDb ) == 4, "Column count" )
      Check( leto_sqlt_column_int( pDb, 1 ) == 9223372036854775807, "64-bit integer" )
      Check( leto_sqlt_column_double( pDb, 2 ) == 1.25, "Floating point" )
      Check( leto_sqlt_column_text( pDb, 3 ) == "A;B", "Text with delimiter" )
      Check( leto_sqlt_column_type( pDb, 4 ) == 4 .AND. ;
             leto_sqlt_column_text( pDb, 4 ) == cBinary, "Blob with embedded NUL" )
      Check( leto_sqlt_nextrow( pDb ) == 0 .AND. ! leto_sqlt_eof( pDb ), "Advance to second row" )
      Check( leto_sqlt_column_type( pDb, 3 ) == 5, "Per-row NULL type" )
      Check( leto_sqlt_nextrow( pDb ) == 0 .AND. leto_sqlt_eof( pDb ), "End of result" )
      Check( leto_sqlt_select( pDb, "SELECT '" + cWide + "'" ) == 1, "Large SQL request" )
      Check( leto_sqlt_column_text( pDb, 1 ) == cWide, "Large SQL response" )
      pReadOnly := leto_sqlt_open( "inventory", 1 )
      Check( ! Empty( pReadOnly ), "Open read-only handle" )
      Check( leto_sqlt_exec( pReadOnly, "DELETE FROM items" ) != 0, "Read-only handle cannot write" )
      Check( leto_sqlt_close( pReadOnly ) == 0, "Close handle" )
      Check( leto_sqlt_close( pReadOnly ) == -1, "Reject closed handle" )
      leto_Disconnect()
      Check( leto_Connect( cServer ) >= 0, "Reconnect with a statement left open" )
      Check( leto_sqlt_exec( pDb, "DELETE FROM items" ) == -1, "Reject stale server handle" )
      Check( ! Empty( leto_sqlt_open( "inventory", 2 ) ), "Reopen after disconnect" )
   ENDIF

   leto_Disconnect()
   ? "SQLite test passed", cMode
   RETURN

STATIC PROCEDURE Check( lOk, cTest )
   IF ! lOk
      ? "FAIL", cTest
      ErrorLevel( 1 )
      QUIT
   ENDIF
   RETURN
