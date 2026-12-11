REQUEST DBFCDX

PROCEDURE Main( cDirectory )
   LOCAL aFields := { { "NAME", "C", 20, 0 }, { "WIDE", "C", 300, 0 }, ;
                      { "AMOUNT", "N", 12, 2 }, { "BIRTHDAY", "D", 8, 0 }, ;
                      { "ACTIVE", "L", 1, 0 }, { "NOTES", "M", 10, 0 }, ;
                      { "SIGNED", "I", 4, 0 } }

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
   RETURN
