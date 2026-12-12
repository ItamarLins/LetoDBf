/*
 * Verifica filtros Harbour com MEMVARs em uma tabela LetoDBf aberta
 * somente para leitura. A tabela precisa ter um campo numerico ID,
 * pelo menos dois valores distintos e registros ativos.
 *
 * Uso: ./test_varexpr 127.0.0.1:2812/tabela.dbf
 */
REQUEST LETO

PROCEDURE Main( cTable )

   LOCAL nFirst, nLast, nIdField, nId, nRows := 0
   LOCAL nFailures := 0
   LOCAL oError
   MEMVAR nVeMin, nVeMax
   PRIVATE nVeMin, nVeMax

   ErrorLevel( 2 )

   IF Empty( cTable )
      ? "Uso: test_varexpr servidor:porta/tabela.dbf"
      RETURN
   ENDIF

   IF Left( cTable, 2 ) != "//"
      cTable := "//" + cTable
   ENDIF

   BEGIN SEQUENCE WITH {|oErr| Break( oErr ) }
      SET DELETED ON
      dbUseArea( .T., "LETO", cTable, "VAREXPR", .T., .T. )

      IF ! Used()
         ? "Nao foi possivel abrir a tabela LETO."
         BREAK
      ENDIF

      nIdField := FieldPos( "ID" )
      IF nIdField == 0
         ? "A tabela precisa ter um campo numerico ID."
         BREAK
      ENDIF

      dbGoTop()
      DO WHILE ! Eof()
         nId := FieldGet( nIdField )
         IF ValType( nId ) != "N"
            ? "O campo ID precisa ser numerico."
            BREAK
         ENDIF
         IF nRows == 0
            nFirst := nId
            nLast := nId
         ELSE
            nFirst := Min( nFirst, nId )
            nLast := Max( nLast, nId )
         ENDIF
         nRows++
         dbSkip()
      ENDDO

      IF nRows < 2 .OR. nFirst == nLast
         ? "Use uma tabela de teste com pelo menos dois IDs distintos."
         BREAK
      ENDIF

      nVeMin := nFirst
      nVeMax := nLast

      nFailures += CheckFilter( "MEMVAR", ;
         {|| ID == M->nVeMin }, "ID == M->nVeMin", nIdField )

      nFailures += CheckFilter( "AND", ;
         {|| ( ID >= M->nVeMin ).AND.( ID < M->nVeMax ) }, ;
         "( ID >= M->nVeMin ).AND.( ID < M->nVeMax )", nIdField )

      nFailures += CheckFilter( "OR", ;
         {|| ( ID == M->nVeMin ).OR.( ID == M->nVeMax ) }, ;
         "( ID == M->nVeMin ).OR.( ID == M->nVeMax )", nIdField )

      nFailures += CheckFilter( "NOT", ;
         {|| .NOT.( ID == M->nVeMin ) }, ;
         ".NOT.( ID == M->nVeMin )", nIdField )

      nVeMin := nLast
      nFailures += CheckFilter( "MEMVAR alterada e filtro reaplicado", ;
         {|| ID == M->nVeMin }, "ID == M->nVeMin", nIdField )

      ? "Falhas:", nFailures
      ErrorLevel( iif( nFailures == 0, 0, 1 ) )
   RECOVER USING oError
      IF ValType( oError ) == "O"
         ? "Erro:", oError:Description, oError:Operation
      ENDIF
   END SEQUENCE

   IF Used()
      dbCloseArea()
   ENDIF

   RETURN

STATIC FUNCTION CheckFilter( cName, bFilter, cFilter, nIdField )

   LOCAL aExpected := {}
   LOCAL aActual := {}
   LOCAL nRow
   LOCAL lMatch := .T.

   dbClearFilter()
   dbGoTop()
   DO WHILE ! Eof()
      IF Eval( bFilter )
         AAdd( aExpected, { RecNo(), FieldGet( nIdField ) } )
      ENDIF
      dbSkip()
   ENDDO

   dbSetFilter( bFilter, cFilter )
   dbGoTop()
   DO WHILE ! Eof()
      AAdd( aActual, { RecNo(), FieldGet( nIdField ) } )
      dbSkip()
   ENDDO
   dbClearFilter()

   lMatch := Len( aActual ) == Len( aExpected )
   IF lMatch
      FOR nRow := 1 TO Len( aExpected )
         IF aActual[ nRow, 1 ] != aExpected[ nRow, 1 ] .OR. ;
            aActual[ nRow, 2 ] != aExpected[ nRow, 2 ]
            lMatch := .F.
            EXIT
         ENDIF
      NEXT
   ENDIF

   ? iif( lMatch, "OK", "FALHOU" ), cName, ;
      "esperados:", Len( aExpected ), "obtidos:", Len( aActual )

   RETURN iif( lMatch, 0, 1 )

