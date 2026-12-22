/* Acceptance test for pending appends. Disposable local server only.
 * Usage: <port> --disposable
 */
REQUEST LETO
PROCEDURE Main(cPort,cFlag)
   LOCAL addr, ok:=.T., nFirst, nSecond, owned:=.F.
   IF Val(cPort)<20000 .OR. Val(cPort)>65534 .OR. cFlag!="--disposable"
      ErrorLevel(2)
      RETURN
   ENDIF
   addr:="//127.0.0.1:"+cPort+"/"
   IF leto_Connect(addr)<0
      ErrorLevel(2)
      RETURN
   ENDIF
   IF leto_File(addr+"txappend_test.dbf") .OR. leto_File(addr+"txappend_test.cdx")
      leto_Disconnect()
      ErrorLevel(2)
      RETURN
   ENDIF
   dbCreate(addr+"txappend_test.dbf",{{"ID","N",6,0},{"VAL","N",8,0},{"NOTE","M",10,0}},"LETO")
   owned:=.T.
   dbUseArea(.T.,"LETO",addr+"txappend_test.dbf","WA",.T.,.F.)
   INDEX ON ID TAG ID
   dbAppend(.F.)
   FieldPut(1,1)
   FieldPut(2,10)
   dbCommit()
   dbUseArea(.T.,"LETO",addr+"txappend_test.dbf","WB",.T.,.F.)
   OrdSetFocus("ID")
   dbSelectArea("WA")
   leto_BeginTransaction()
   WA->(dbAppend(.F.))
   IF NetErr()
      ok:=.F.
   ELSE
      WA->ID:=2
      WA->VAL:=20
      WA->NOTE:="first"
      WA->(dbCommit())
      nFirst:=WA->(RecNo())
      WA->(dbAppend(.F.))
      IF NetErr()
         ok:=.F.
      ELSE
         WA->ID:=3
         WA->VAL:=30
         WA->(dbCommit())
         nSecond:=WA->(RecNo())
         IF nFirst!=2 .OR. nSecond!=3
            OutStd("Pending record numbers are unavailable"+Chr(10))
            ok:=.F.
         ENDIF
         IF WB->(RecCount())!=3
            OutStd("Alias record count missed appends"+Chr(10))
            ok:=.F.
         ENDIF
         IF ! WB->(dbSeek(2)) .OR. WB->VAL!=20 .OR. WB->NOTE!="first"
            OutStd("CDX seek missed pending append or memo"+Chr(10))
            ok:=.F.
         ENDIF
         IF ! WB->(dbSeek(3)) .OR. WB->VAL!=30
            OutStd("CDX seek missed second append"+Chr(10))
            ok:=.F.
         ENDIF
      ENDIF
   ENDIF
   /* Only exercise repositioning and commit after visibility is available. */
   IF ok
      WA->(dbGoTo(nFirst))
      WA->VAL:=25
      WA->(dbCommit())
      dbSelectArea("WA")
      ok:=leto_CommitTransaction(.F.)
      IF ok
         WB->(dbSeek(2))
         ok:=WB->(Found()) .AND. WB->VAL==25 .AND. WB->NOTE=="first"
         WB->(dbSeek(3))
         ok:=ok .AND. WB->(Found()) .AND. WB->VAL==30
      ENDIF
      IF ok
         dbSelectArea("WA")
         leto_BeginTransaction()
         dbAppend(.F.)
         ok:=!NetErr()
         IF ok
            FieldPut(1,4)
            FieldPut(3,"discard")
            dbCommit()
            ok:=RecNo()==4
         ENDIF
         leto_Rollback(.F.)
         ok:=ok .AND. WA->(RecCount())==3 .AND. !WB->(dbSeek(4))
         IF ok
            dbSelectArea("WA")
            leto_BeginTransaction()
            dbAppend(.F.)
            ok:=!NetErr()
            IF ok
               FieldPut(1,4)
               FieldPut(2,40)
               dbCommit()
               ok:=leto_CommitTransaction(.F.)
            ELSE
               leto_Rollback(.F.)
            ENDIF
            ok:=ok .AND. WB->(dbSeek(4)) .AND. WB->VAL==40
         ENDIF
      ENDIF
   ELSE
      dbSelectArea("WA")
      leto_Rollback(.F.)
   ENDIF
   WB->(dbCloseArea())
   WA->(dbCloseArea())
   IF owned
      leto_FErase(addr+"txappend_test.cdx")
      leto_FErase(addr+"txappend_test.fpt")
      leto_FErase(addr+"txappend_test.dbt")
      leto_FErase(addr+"txappend_test.dbf")
   ENDIF
   leto_Disconnect()
   OutStd("Pending appends "+iif(ok,"OK","FAIL")+Chr(10))
   ErrorLevel(iif(ok,0,1))
   RETURN
