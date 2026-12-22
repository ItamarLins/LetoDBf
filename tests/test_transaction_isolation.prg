/* Two independent clients. Run through run_transaction_isolation.py. */
REQUEST LETO

STATIC FUNCTION WaitSignal(cDir,cName)
   LOCAL n
   FOR n:=1 TO 600
      IF File(cDir+"/"+cName)
         RETURN .T.
      ENDIF
      hb_idleSleep(0.05)
   NEXT
   RETURN .F.

STATIC FUNCTION Signal(cDir,cName)
   RETURN MemoWrit(cDir+"/"+cName,"ready")

PROCEDURE Main(cPort,cFlag,cRole,cDir)
   LOCAL addr, ok:=.T., owned:=.F., found
   IF Val(cPort)<20000 .OR. Val(cPort)>65534 .OR. cFlag!="--disposable" .OR. Empty(cDir)
      ErrorLevel(2)
      RETURN
   ENDIF
   addr:="//127.0.0.1:"+cPort+"/"
   IF leto_Connect(addr)<0
      ErrorLevel(2)
      RETURN
   ENDIF
   IF cRole=="writer"
      IF leto_File(addr+"txisolation_test.dbf") .OR. leto_File(addr+"txisolation_test.cdx")
         ok:=.F.
      ELSE
         dbCreate(addr+"txisolation_test.dbf",{{"ID","N",6,0},{"VAL","N",8,0}},"LETO")
         owned:=.T.
         dbUseArea(.T.,"LETO",addr+"txisolation_test.dbf","W",.T.,.F.)
         INDEX ON ID TAG ID
         dbAppend(.F.)
         FieldPut(1,1)
         FieldPut(2,10)
         dbCommit()
         leto_BeginTransaction()
         dbGoTop()
         IF ! RLock()
            ok:=.F.
         ELSE
            FieldPut(2,20)
            dbCommit()
            dbAppend(.F.)
            IF NetErr()
               ok:=.F.
            ELSE
               FieldPut(1,2)
               FieldPut(2,30)
               dbCommit()
               Signal(cDir,"pending")
               ok:=WaitSignal(cDir,"read_pending")
               IF ok
                  ok:=leto_CommitTransaction(.F.)
               ELSE
                  leto_Rollback(.F.)
               ENDIF
               Signal(cDir,"committed")
               IF ok
                  ok:=WaitSignal(cDir,"read_committed")
               ENDIF
               IF ok
                  dbGoTop()
                  leto_BeginTransaction()
                  ok:=RLock()
                  IF ok
                     FieldPut(2,99)
                     dbCommit()
                     dbAppend(.F.)
                     ok:=! NetErr()
                     IF ok
                        FieldPut(1,3)
                        FieldPut(2,40)
                        dbCommit()
                        Signal(cDir,"rollback_pending")
                        ok:=WaitSignal(cDir,"read_rollback_pending")
                     ENDIF
                  ENDIF
                  leto_Rollback(.F.)
                  Signal(cDir,"rolled_back")
                  IF ok
                     ok:=WaitSignal(cDir,"read_rolled_back")
                  ENDIF
               ENDIF
            ENDIF
         ENDIF
         IF ! ok
            leto_Rollback(.F.)
         ENDIF
         dbCloseArea()
      ENDIF
   ELSEIF cRole=="reader"
      ok:=WaitSignal(cDir,"pending")
      IF ok
         dbUseArea(.T.,"LETO",addr+"txisolation_test.dbf","R",.T.,.T.)
         OrdSetFocus("ID")
         dbSeek(1)
         ok:=Found() .AND. FieldGet(2)==10
         found:=dbSeek(2)
         ok:=ok .AND. ! found .AND. RecCount()==1
         Signal(cDir,"read_pending")
         IF WaitSignal(cDir,"committed")
            found:=dbSeek(1)
            ok:=ok .AND. found .AND. FieldGet(2)==20
            found:=dbSeek(2)
            ok:=ok .AND. found .AND. FieldGet(2)==30
         ELSE
            ok:=.F.
         ENDIF
         Signal(cDir,"read_committed")
         IF WaitSignal(cDir,"rollback_pending")
            found:=dbSeek(1)
            ok:=ok .AND. found .AND. FieldGet(2)==20
            found:=dbSeek(3)
            ok:=ok .AND. ! found
            Signal(cDir,"read_rollback_pending")
            IF WaitSignal(cDir,"rolled_back")
               found:=dbSeek(1)
               ok:=ok .AND. found .AND. FieldGet(2)==20
               found:=dbSeek(3)
               ok:=ok .AND. ! found
            ELSE
               ok:=.F.
            ENDIF
         ELSE
            ok:=.F.
         ENDIF
         dbCloseArea()
         Signal(cDir,"read_rolled_back")
      ENDIF
   ELSE
      ok:=.F.
   ENDIF
   IF owned
      leto_FErase(addr+"txisolation_test.cdx")
      leto_FErase(addr+"txisolation_test.dbf")
   ENDIF
   leto_Disconnect()
   OutStd(cRole+" "+iif(ok,"OK","FAIL")+Chr(10))
   ErrorLevel(iif(ok,0,1))
   RETURN
