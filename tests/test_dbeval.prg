REQUEST LETO

PROCEDURE Main()
   LOCAL cServer := "//127.0.0.1:2812/"
   LOCAL cFile   := "test_dbeval.dbf"
   LOCAL nTotal  := 0
   LOCAL i

   PUBLIC nPubVal := 50

   ? "1. Connecting to LetoDBf server at:", cServer
   IF leto_Connect( cServer ) == -1
      ? "ERROR: Could not connect to server:", leto_Connect_Err()
      QUIT
   ENDIF

   ? "2. Creating test table:", cFile
   dbCreate( cServer + cFile, { ;
      { "CODIGO", "N",  6, 0 }, ;
      { "NOME",   "C", 30, 0 }, ;
      { "VALOR",  "N", 10, 2 } }, "LETO" )

   USE ( cServer + cFile ) ALIAS TST NEW VIA "LETO"

   FOR i := 1 TO 100
      APPEND BLANK
      REPLACE CODIGO WITH i, ;
              NOME   WITH "TEST RECORD " + hb_ntos( i ), ;
              VALOR  WITH i * 10.50
   NEXT
   dbCommit()

   /* --- SCENARIO 1: Simple Leto_DBEval with CodeBlock only --- */
   ? "3. Test 1: Simple CodeBlock (no FOR/WHILE)..."
   nTotal := 0
   Leto_DBEval( {|| nTotal += FIELD->VALOR } )
   ? "   OK - Total:", nTotal

   /* --- SCENARIO 2: CodeBlock with FOR clause --- */
   ? "4. Test 2: CodeBlock + FOR..."
   nTotal := 0
   Leto_DBEval( {|| nTotal += FIELD->VALOR }, {|| FIELD->CODIGO <= 50 } )
   ? "   OK - Total:", nTotal

   /* --- SCENARIO 3: CodeBlock with FOR + WHILE + NEXT + REST --- */
   ? "5. Test 3: CodeBlock + FOR + WHILE + NEXT + REST..."
   dbGoTop()
   nTotal := 0
   Leto_DBEval( {|| nTotal += FIELD->VALOR }, ;
                {|| FIELD->CODIGO > 10 }, ;
                {|| FIELD->CODIGO <= 80 }, ;
                30, NIL, .T. )
   ? "   OK - Total:", nTotal

   /* --- SCENARIO 4: Passing String Expressions (evaluated on server) --- */
   ? "6. Test 4: String Expression + String FOR..."
   Leto_DBEval( "FIELD->VALOR", "FIELD->CODIGO <= 20" )
   ? "   OK - Test 4 completed!"

   /* --- SCENARIO 5: CodeBlock referencing PUBLIC/MEMVAR variable --- */
   ? "7. Test 5: CodeBlock with PUBLIC variable (context serialization)..."
   nTotal := 0
   Leto_DBEval( {|| nTotal += FIELD->VALOR }, {|| FIELD->CODIGO <= M->nPubVal } )
   ? "   OK - Total:", nTotal

   /* --- SCENARIO 6: STRESS TEST in loop to force heap fragmentation --- */
   ? "8. Test 6: Intensive loop (200x) to detect leaks/corruption..."
   FOR i := 1 TO 200
      nTotal := 0
      Leto_DBEval( {|| nTotal += FIELD->VALOR }, ;
                   {|| FIELD->CODIGO >= 1 .AND. FIELD->CODIGO <= 100 .AND. !Empty( FIELD->NOME ) } )
   NEXT
   ? "   OK - Stress test completed!"

   CLOSE TST
   leto_Disconnect()
   ? "All tests completed successfully."

RETURN
