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
#ifdef TEST_NTX
   LETO_DBDRIVER("DBFNTX","DBT")
#endif
   IF leto_File(addr+"txappend_test.dbf") .OR. leto_File(addr+"txappend_test.cdx") .OR. ;
      leto_File(addr+"txappend_test.ntx") .OR. leto_File(addr+"txappend_date.ntx") .OR. ;
      leto_File(addr+"txappend_flag.ntx") .OR. leto_File(addr+"txappend_name.ntx")
      leto_Disconnect()
      ErrorLevel(2)
      RETURN
   ENDIF
   dbCreate(addr+"txappend_test.dbf",{{"ID","N",6,0},{"VAL","N",8,0},{"NOTE","M",10,0},;
      {"DVAL","D",8,0},{"FLAG","L",1,0},{"CNAME","C",8,0}},"LETO")
   owned:=.T.
   dbUseArea(.T.,"LETO",addr+"txappend_test.dbf","WA",.T.,.F.)
#ifdef TEST_NTX
   INDEX ON ID TO (addr+"txappend_test.ntx")
   INDEX ON DVAL TO (addr+"txappend_date.ntx") ADDITIVE
   INDEX ON FLAG TO (addr+"txappend_flag.ntx") ADDITIVE
   INDEX ON CNAME TO (addr+"txappend_name.ntx") ADDITIVE
   OrdSetFocus(1)
#else
   INDEX ON ID TAG ID
   INDEX ON DVAL TAG DVAL
   INDEX ON FLAG TAG FLAG
   INDEX ON CNAME TAG CNAME
   OrdSetFocus("ID")
#endif
   dbAppend(.F.)
   FieldPut(1,1)
   FieldPut(2,10)
   FieldPut(6,"Bravo")
   dbCommit()
   dbUseArea(.T.,"LETO",addr+"txappend_test.dbf","WB",.T.,.F.)
#ifdef TEST_NTX
   SET INDEX TO (addr+"txappend_test.ntx")
   SET INDEX TO (addr+"txappend_date.ntx") ADDITIVE
   SET INDEX TO (addr+"txappend_flag.ntx") ADDITIVE
   SET INDEX TO (addr+"txappend_name.ntx") ADDITIVE
   OrdSetFocus(1)
#else
   OrdSetFocus("ID")
#endif
   dbSelectArea("WA")
   leto_BeginTransaction()
   WA->(dbAppend(.F.))
   IF NetErr()
      OutStd("Append check failed at line "+LTrim(Str(ProcLine()))+Chr(10))
      ok:=.F.
   ELSE
      WA->ID:=2
      WA->VAL:=20
      WA->NOTE:="first"
         WA->DVAL:=StoD("20260102")
         WA->FLAG:=.T.
         WA->CNAME:="Alpha"
      WA->(dbCommit())
      nFirst:=WA->(RecNo())
      WA->(dbAppend(.F.))
      IF NetErr()
         OutStd("Append check failed at line "+LTrim(Str(ProcLine()))+Chr(10))
         ok:=.F.
      ELSE
         WA->ID:=3
         WA->VAL:=30
         WA->CNAME:="Charlie"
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
            OutStd("Index seek missed pending append or memo"+Chr(10))
            ok:=.F.
         ENDIF
         IF ! WB->(dbSeek(3)) .OR. WB->VAL!=30
            OutStd("Index seek missed second append"+Chr(10))
            ok:=.F.
         ENDIF
         WB->(dbGoTop())
         IF WB->ID!=1
            OutStd("Append check failed at line "+LTrim(Str(ProcLine()))+Chr(10))
            ok:=.F.
         ENDIF
         WB->(dbSkip())
         IF WB->ID!=2
            OutStd("Append check failed at line "+LTrim(Str(ProcLine()))+Chr(10))
            ok:=.F.
         ENDIF
         WB->(dbSkip())
         IF WB->ID!=3
            OutStd("Append check failed at line "+LTrim(Str(ProcLine()))+Chr(10))
            ok:=.F.
         ENDIF
         WB->(dbGoBottom())
         WB->(dbSkip(-1))
         IF WB->ID!=2
            OutStd("Append check failed at line "+LTrim(Str(ProcLine()))+Chr(10))
            ok:=.F.
         ENDIF
         IF WB->(dbSeek(0,.T.)) .OR. WB->ID!=1
            OutStd("Append check failed at line "+LTrim(Str(ProcLine()))+Chr(10))
            ok:=.F.
         ENDIF
         WB->(OrdDescend(,,.T.))
         IF WB->(dbSeek(4,.T.)) .OR. WB->ID!=3
            OutStd("Append check failed at line "+LTrim(Str(ProcLine()))+Chr(10))
            ok:=.F.
         ENDIF
         WB->(dbGoTop())
         WB->(dbSkip())
         IF WB->ID!=2
            OutStd("Append check failed at line "+LTrim(Str(ProcLine()))+Chr(10))
            ok:=.F.
         ENDIF
         WB->(dbSkip(-1))
         IF WB->ID!=3
            OutStd("Append check failed at line "+LTrim(Str(ProcLine()))+Chr(10))
            ok:=.F.
         ENDIF
         WB->(OrdDescend(,,.F.))
         WB->(OrdSetFocus(2))
         IF !WB->(dbSeek(StoD("20260102"))) .OR. WB->ID!=2
            OutStd("Date index missed pending key"+Chr(10))
            ok:=.F.
         ENDIF
         WB->(OrdSetFocus(3))
         IF !WB->(dbSeek(.T.)) .OR. WB->ID!=2
            OutStd("Logical index missed pending key"+Chr(10))
            ok:=.F.
         ENDIF
         WB->(OrdSetFocus(4))
         IF !WB->(dbSeek("Al")) .OR. WB->ID!=2
            OutStd("Text prefix seek missed pending key"+Chr(10))
            ok:=.F.
         ENDIF
         WA->(dbGoTo(nSecond))
         WA->CNAME:="Alpine"
         WA->(dbCommit())
         IF !WB->(dbSeek("Al",.F.,.T.)) .OR. WB->ID!=3
            OutStd("Text last prefix seek missed pending key"+Chr(10))
            ok:=.F.
         ENDIF
         WA->(dbGoTo(nSecond))
         WA->CNAME:="Charlie"
         WA->(dbCommit())
         IF WB->(dbSeek("Bz",.T.)) .OR. WB->ID!=3
            OutStd("Text soft seek missed pending key"+Chr(10))
            ok:=.F.
         ENDIF
         WB->(dbGoTop())
         IF WB->ID!=2
            OutStd("Append check failed at line "+LTrim(Str(ProcLine()))+Chr(10))
            ok:=.F.
         ENDIF
         WB->(dbSkip())
         IF WB->ID!=1
            OutStd("Append check failed at line "+LTrim(Str(ProcLine()))+Chr(10))
            ok:=.F.
         ENDIF
         WB->(dbGoBottom())
         WB->(dbSkip(-1))
         IF WB->ID!=1
            OutStd("Text backward skip ID "+LTrim(Str(WB->ID))+Chr(10))
            ok:=.F.
         ENDIF
         WA->(dbGoTo(nFirst))
         WA->CNAME:="Delta"
         WA->(dbCommit())
         IF WB->(dbSeek("Alpha")) .OR. !WB->(dbSeek("Delta"))
            OutStd("Text index retained old key"+Chr(10))
            ok:=.F.
         ENDIF
         WB->(OrdSetFocus(1))
         WA->(dbGoTo(nFirst))
         WA->ID:=5
         WA->(dbCommit())
         IF WB->(dbSeek(2)) .OR. !WB->(dbSeek(5))
            OutStd("Index missed changed pending key"+Chr(10))
            ok:=.F.
         ENDIF
         WA->(dbGoTo(nFirst))
         WA->ID:=2
         WA->(dbCommit())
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
      leto_FErase(addr+"txappend_test.ntx")
      leto_FErase(addr+"txappend_date.ntx")
      leto_FErase(addr+"txappend_flag.ntx")
      leto_FErase(addr+"txappend_name.ntx")
      leto_FErase(addr+"txappend_test.fpt")
      leto_FErase(addr+"txappend_test.dbt")
      leto_FErase(addr+"txappend_test.dbf")
   ENDIF
   leto_Disconnect()
   OutStd("Pending appends "+iif(ok,"OK","FAIL")+Chr(10))
   ErrorLevel(iif(ok,0,1))
   RETURN
