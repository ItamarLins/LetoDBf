REQUEST DBFCDX

PROCEDURE Main( cDirectory )
   LOCAL aFields := { { "NAME", "C", 20, 0 }, { "WIDE", "C", 300, 0 }, ;
                      { "AMOUNT", "N", 12, 2 }, { "BIRTHDAY", "D", 8, 0 }, ;
                      { "ACTIVE", "L", 1, 0 }, { "NOTES", "M", 10, 0 }, ;
                      { "SIGNED", "I", 4, 0 } }

   LOCAL i, aWide := {}

   dbCreate( cDirectory + "/empty.dbf", aFields, "DBFCDX" )
   dbCreate( cDirectory + "/readtest.dbf", aFields, "DBFCDX" )
   USE ( cDirectory + "/readtest.dbf" ) EXCLUSIVE VIA "DBFCDX"
   APPEND BLANK
   REPLACE NAME WITH "First; item", WIDE WITH Replicate( "x", 300 ), ;
           AMOUNT WITH -123.45, BIRTHDAY WITH hb_SToD( "20240229" ), ;
           ACTIVE WITH .T., NOTES WITH Replicate( "Leto; memo" + Chr( 0 ), 150 ), ;
           SIGNED WITH -723
   APPEND BLANK
   REPLACE NAME WITH "Second"
   DELETE
   APPEND BLANK
   REPLACE NAME WITH "Third"
   INDEX ON NAME TAG BYNAME
   USE
   dbCreate( cDirectory + "/seektest.dbf", ;
             { { "LABEL", "C", 24, 0 }, { "PRICE", "N", 10, 2 }, ;
               { "DAY", "D", 8, 0 }, { "ACTIVE", "L", 1, 0 }, { "STAMP", "@", 8, 0 } }, "DBFCDX" )
   USE ( cDirectory + "/seektest.dbf" ) EXCLUSIVE VIA "DBFCDX"
   APPEND BLANK
   REPLACE LABEL WITH "Alpha", PRICE WITH 10.50, DAY WITH hb_SToD( "20240229" ), ;
           ACTIVE WITH .T., STAMP WITH hb_SToT( "20240229123456123" )
   APPEND BLANK
   REPLACE LABEL WITH "Alpha", PRICE WITH 11.25
   DELETE
   APPEND BLANK
   REPLACE LABEL WITH "Beta;key", PRICE WITH -5.75
   INDEX ON LABEL TAG BYLABEL
   INDEX ON PRICE TAG BYPRICE TO ( cDirectory + "/seek-extra.cdx" )
   INDEX ON DAY TAG BYDAY TO ( cDirectory + "/seek-extra.cdx" )
   INDEX ON ACTIVE TAG BYACTIVE TO ( cDirectory + "/seek-extra.cdx" )
   INDEX ON STAMP TAG BYSTAMP TO ( cDirectory + "/seek-extra.cdx" )
   USE
   dbCreate( cDirectory + "/writetest.dbf", aFields, "DBFCDX" )
   USE ( cDirectory + "/writetest.dbf" ) EXCLUSIVE VIA "DBFCDX"
   INDEX ON NAME TAG BYNAME
   USE
   FOR i := 1 TO 256
      AAdd( aWide, { "F" + hb_ntos( i ), "C", 1, 0 } )
   NEXT
   dbCreate( cDirectory + "/writewide.dbf", aWide, "DBFCDX" )
   dbCreate( cDirectory + "/transa.dbf", aFields, "DBFCDX" )
   dbCreate( cDirectory + "/transb.dbf", aFields, "DBFCDX" )
   dbCreate( cDirectory + "/skiptest.dbf", ;
             { { "LABEL", "C", 10, 0 }, { "ID", "N", 6, 0 }, { "NOTES", "M", 10, 0 } }, "DBFCDX" )
   USE ( cDirectory + "/skiptest.dbf" ) EXCLUSIVE VIA "DBFCDX"
   FOR i := 1 TO 80
      APPEND BLANK
      REPLACE LABEL WITH StrZero( 81 - i, 3 ), ID WITH i, NOTES WITH "Memo " + hb_ntos( i )
      IF i % 7 == 0
         DELETE
      ENDIF
   NEXT
   INDEX ON LABEL TAG BYLABEL
   INDEX ON ID TAG BYID TO ( cDirectory + "/skip-extra.cdx" )
   USE
   RETURN
