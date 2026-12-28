/* Disposable DBFNTX managed SQL test. */
REQUEST DBFNTX
PROCEDURE Main(cMode,cFlag)
   LOCAL file:=hb_DirBase()+"items.dbf", idx:=hb_DirBase()+"items.ntx"
   LOCAL src:={"ITEMS",file,"DBFNTX_EXCLUSIVE"}, err, n, affected, path
   IF cFlag!="--disposable"
      ErrorLevel(2)
      RETURN
   ENDIF
   DO CASE
   CASE cMode=="seed"
      IF File(file)
         Fail("File already exists")
      ENDIF
      dbCreate(file,{{"ID","N",6,0},{"QTY","N",4,0},{"NOTE","M",10,0}},"DBFNTX")
      dbUseArea(.T.,"DBFNTX",file,"SEED",.F.,.F.)
      dbAppend()
      FieldPut(1,1)
      FieldPut(2,10)
      FieldPut(3,"first")
      dbAppend()
      FieldPut(1,2)
      FieldPut(2,20)
      FieldPut(3,"second")
      INDEX ON ID TO (idx)
      dbCloseArea()
   CASE cMode=="write"
      n:=leto_SQLExec("UPDATE ITEMS SET ID = 9, QTY = 42 WHERE ID = 1",NIL,@err,@affected,src)
      IF n!=1 .OR. affected!=1
         Fail("Update: "+err)
      ENDIF
      n:=leto_SQLExec("INSERT INTO ITEMS (ID, QTY, NOTE) VALUES (3, 30, 'third')",NIL,@err,@affected,src)
      IF n!=1
         Fail("Insert: "+err)
      ENDIF
      n:=leto_SQLExec("DELETE FROM ITEMS WHERE ID = 2",NIL,@err,@affected,src)
      IF n!=1
         Fail("Delete: "+err)
      ENDIF
      Verify(file,idx)
   CASE cMode=="interrupt"
      path:=leto_LocalTxInit(file,@err,.F.,.T.)
      IF path==NIL
         Fail(err)
      ENDIF
      dbUseArea(.T.,"DBFNTX",leto_LocalTxPath(path),"CRASH",.T.,.F.)
      OrdListAdd(leto_LocalTxPath(idx))
      IF !FLock() .OR. !leto_LocalTxSeal()
         Fail("Cannot seal journal")
      ENDIF
      dbGoTop()
      FieldPut(1,77)
      FieldPut(3,"changed")
      dbCommit()
      dbCloseArea()
      /* Exit without ending the journal. */
   CASE cMode=="recover"
      n:=leto_SQLExec("UPDATE ITEMS SET QTY = 0 WHERE ID = 999",NIL,@err,@affected,src)
      IF n!=0
         Fail("Recovery: "+err)
      ENDIF
      Verify(file,idx)
   OTHERWISE
      Fail("Unknown mode")
   ENDCASE
   OutStd(cMode+" OK"+Chr(10))
   ErrorLevel(0)
   RETURN

STATIC PROCEDURE Verify(file,idx)
   dbUseArea(.T.,"DBFNTX",file,"VERIFY",.F.,.T.)
   OrdListAdd(idx)
   IF !dbSeek(9) .OR. FieldGet(2)!=42 .OR. RTrim(FieldGet(3))!="first" .OR. !dbSeek(3)
      Fail("Index or memo mismatch")
   ENDIF
   dbCloseArea()
   RETURN

STATIC PROCEDURE Fail(message)
   OutStd("FAIL: "+message+Chr(10))
   ErrorLevel(1)
   QUIT
   RETURN
