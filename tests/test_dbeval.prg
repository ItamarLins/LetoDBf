REQUEST LETO

PROCEDURE Main()
   LOCAL cServer := "//127.0.0.1:2812/"
   LOCAL i

   IF leto_Connect( cServer ) == -1
      ? "ERROR connecting:", leto_Connect_Err()
      QUIT
   ENDIF

   leto_VarSet( "myvar", "calc_cutof", Date() + 10 )

   dbCreate( cServer + "sltype.dbf", { ;
      { "BAL_TYPE", "N", 2, 0 } }, "LETO" )
   USE ( cServer + "sltype.dbf" ) ALIAS sltype SHARED NEW VIA "LETO"
   APPEND BLANK
   REPLACE BAL_TYPE WITH 1
   dbUnlock()

   dbCreate( cServer + "slhdr.dbf", { ;
      { "STORE_CODE", "C", 4, 0 }, ;
      { "ACCT_SRC",   "C", 4, 0 }, ;
      { "ACCT_NO",    "C", 6, 0 }, ;
      { "TOT_DEBIT",  "N", 12, 2 }, ;
      { "TOT_CREDIT", "N", 12, 2 }, ;
      { "TOT_BAL",    "N", 12, 2 } }, "LETO" )
   USE ( cServer + "slhdr.dbf" ) ALIAS slhdr SHARED NEW VIA "LETO"
   APPEND BLANK
   REPLACE STORE_CODE WITH "0001", ACCT_SRC WITH "AR  ", ACCT_NO WITH "000001"
   dbUnlock()

   dbCreate( cServer + "sltran.dbf", { ;
      { "STORE_CODE", "C", 4, 0 }, ;
      { "ACCT_SRC",   "C", 4, 0 }, ;
      { "ACCT_NO",    "C", 6, 0 }, ;
      { "TR_DATE",    "D", 8, 0 }, ;
      { "DEBIT",      "N", 12, 2 }, ;
      { "CREDIT",     "N", 12, 2 }, ;
      { "BALANCE",    "N", 12, 2 } }, "LETO" )
   USE ( cServer + "sltran.dbf" ) ALIAS sltran SHARED NEW VIA "LETO"

   FOR i := 1 TO 10
      APPEND BLANK
      REPLACE STORE_CODE WITH "0001", ACCT_SRC WITH "AR  ", ACCT_NO WITH "000001", ;
              TR_DATE WITH Date(), DEBIT WITH 100.00, CREDIT WITH 25.00
   NEXT
   dbUnlock()
   dbGoTop()

   IF ! slhdr->( dbRLock() ) .OR. ! sltran->( FLock() )
      ? "ERROR: could not lock the test records"
      ErrorLevel( 1 )
      dbCloseAll()
      leto_Disconnect()
      RETURN
   ENDIF

   ? "Running multi-alias leto_DbEval with explicit locks..."
   sltran->( leto_DbEval( "{||" + ;
                          " " + ;
                          "slhdr->tot_debit+=sltran->debit," + ;
                          "slhdr->tot_credit+=sltran->credit," + ;
                          "slhdr->tot_bal:=(slhdr->tot_debit-slhdr->tot_credit)*sltype->bal_type," + ;
                          "sltran->balance:=(slhdr->tot_debit-slhdr->tot_credit)*sltype->bal_type" + ;
                          " }", ;
                          , ;
                          "{||slhdr->store_code+slhdr->acct_src+slhdr->acct_no==sltran->store_code+sltran->acct_src+sltran->acct_no" + ;
                          " .and. sltran->tr_date<=leto_VarGet('myvar','calc_cutof') }", ;
                          NIL, NIL, NIL, NIL, .F., NIL, NIL ) )

   slhdr->( dbUnlock() )
   sltran->( dbUnlock() )
   slhdr->( dbGoTop() )
   sltran->( dbGoBottom() )
   ? "Done! TOT_BAL:", slhdr->tot_bal
   IF slhdr->tot_bal != 750 .OR. sltran->balance != 750
      ? "ERROR: unexpected balances:", slhdr->tot_bal, sltran->balance
      ErrorLevel( 1 )
   ENDIF
   dbCloseAll()
   leto_Disconnect()
RETURN
