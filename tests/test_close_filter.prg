REQUEST LETO

PROCEDURE Main( cPort, cMode )
   LOCAL cServer := "//127.0.0.1:" + cPort + "/"
   LOCAL cTable := cServer + "close_filter.dbf"
   LOCAL i

   Check( leto_Connect( cServer ) >= 0, "connect" )
   Check( "3.00" $ leto_GetServerVersion(), "protocol 3.00" )
   dbCreate( cTable, { { "ID", "N", 4, 0 } }, "LETO" )
   USE ( cTable ) NEW ALIAS FILLTEST EXCLUSIVE VIA "LETO"
   FOR i := 1 TO 6
      APPEND BLANK
      REPLACE ID WITH i
   NEXT
   dbCommit()
   dbCloseArea()

   FOR i := 1 TO 5
      USE ( cTable ) NEW ALIAS KEEPFILTER SHARED VIA "LETO"
      dbSetFilter( {|| ID >= 5 }, "ID >= 5" )
      Check( leto_IsFltOptim(), "server-side filter on the remaining area" )
      dbGoTop()
      Check( FIELD->ID == 5, "remaining area's first filtered record" )

      USE ( cTable ) NEW ALIAS CLOSEFILTER SHARED VIA "LETO"
      IF cMode == "bitmap"
         SetBitmapFilter()
      ELSE
         dbSetFilter( {|| ID % 2 == 0 }, "ID % 2 == 0" )
         Check( leto_IsFltOptim(), "server-side filter on the area to close" )
      ENDIF
      dbGoTop()
      Check( FIELD->ID == 2, "filtered area returns its own records" )

      /* Closing a nonselected area must leave the other area's filter usable. */
      SELECT KEEPFILTER
      CLOSE CLOSEFILTER
      dbGoTop()
      Check( FIELD->ID == 5, "other area keeps its filter after close" )
      dbCloseArea()

      USE ( cTable ) NEW ALIAS REOPENFILTER SHARED VIA "LETO"
      dbGoTop()
      Check( FIELD->ID == 1, "reopened table starts without a filter" )
      dbCloseArea()
   NEXT

   /* Disconnect while the last area still owns an installed filter. */
   USE ( cTable ) NEW ALIAS DISCFILTER SHARED VIA "LETO"
   IF cMode == "bitmap"
      SetBitmapFilter()
   ELSE
      dbSetFilter( {|| ID >= 5 }, "ID >= 5" )
   ENDIF
   leto_Disconnect()
   Check( leto_Connect( cServer ) >= 0, "reconnect after closing filtered area" )
   USE ( cTable ) NEW ALIAS FINALFILTER SHARED VIA "LETO"
   dbGoTop()
   Check( FIELD->ID == 1, "table usable after disconnect" )
   dbCloseArea()
   leto_Disconnect()
   ? "Close filter test passed", cMode
   RETURN

STATIC PROCEDURE SetBitmapFilter()
#ifdef __BM
   Check( leto_Udf( "LBM_DBSETFILTERARRAY", { 2, 4 } ) == .T., "install server bitmap" )
   leto_SetBM()
#else
   Check( .F., "compile the test with -D__BM and the bitmap-enabled client library" )
#endif
   RETURN

STATIC PROCEDURE Check( lOk, cTest )
   IF ! lOk
      ? "FAIL", cTest
      ErrorLevel( 1 )
      QUIT
   ENDIF
   RETURN
