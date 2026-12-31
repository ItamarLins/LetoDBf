/* Run only against the isolated disposable TLS server. */
#include "rddleto.ch"

PROCEDURE Main(cPort,cFlag)
   LOCAL cEndpoint, aFiles, nIndex, cError:="", aRows, aStats
   LOCAL nCount, nFailures:=0
   ErrorBlock({|e| RemoteReadError(e)})
   IF Empty(cPort) .OR. Val(cPort)<20000 .OR. Val(cPort)>65534 .OR. cFlag!="--disposable"
      ErrorLevel(2)
      RETURN
   ENDIF
   cEndpoint:="//127.0.0.1:"+cPort+"/"
   IF leto_Connect(cEndpoint)<0
      ErrorLevel(2)
      RETURN
   ENDIF
   aFiles:={cEndpoint+"stock.dbf",cEndpoint+"sales.dbf",cEndpoint+"anchor.dbf"}
   FOR nIndex:=1 TO Len(aFiles)
      IF leto_File(aFiles[nIndex])
         OutStd("Refusing to overwrite test data"+Chr(10))
         ErrorLevel(2)
         RETURN
      ENDIF
   NEXT
   dbCreate(aFiles[1],{{"ID","N",6,0},{"QTY","N",10,0}},"LETO")
   dbUseArea(.T.,"LETO",aFiles[1],"STOCK",.T.,.F.)
   dbAppend()
   FieldPut(1,1)
   FieldPut(2,100)
   dbCommit()
   dbCloseArea()
   dbCreate(aFiles[2],{{"ITEM","N",6,0},{"PRICE","N",10,2}},"LETO")
   dbUseArea(.T.,"LETO",aFiles[2],"SALES",.T.,.F.)
   dbAppend()
   FieldPut(1,1)
   FieldPut(2,10)
   dbCommit()
   dbCloseArea()
   dbCreate(aFiles[3],{{"ID","N",6,0}},"LETO")
   dbUseArea(.T.,"LETO",aFiles[3],"ANCHOR",.T.,.F.)
   leto_BeginTransaction()
   aRows:=leto_SQLQuery("SELECT s.QTY, v.PRICE FROM STOCK s JOIN SALES v ON s.ID = v.ITEM",NIL,@cError,@aStats)
   IF ValType(aRows)!="A" .OR. Len(aRows)!=1 .OR. aRows[1][1]!=100 .OR. ;
      aRows[1][2]!=10 .OR. aStats[2]!=0 .OR. aStats[3]!=0
      OutStd("Empty transaction JOIN failed: "+cError+Chr(10))
      nFailures++
   ENDIF
   nCount:=leto_SQLExec("UPDATE STOCK SET ID = 2, QTY = 110 WHERE ID = 1",NIL,@cError)
   IF nCount!=1
      OutStd("SQL update failed: "+cError+Chr(10))
      nFailures++
   ENDIF
   aRows:=leto_SQLQuery("SELECT COUNT(*), SUM(QTY), AVG(QTY), MIN(QTY), MAX(QTY) FROM STOCK",NIL,@cError,@aStats)
   IF ValType(aRows)!="A" .OR. Len(aRows)!=1 .OR. aRows[1][1]!=1 .OR. ;
      aRows[1][2]!=110 .OR. aRows[1][3]!=110 .OR. aRows[1][4]!=110 .OR. ;
      aRows[1][5]!=110 .OR. aStats[4]!=1
      OutStd("Pending scalar aggregates failed: "+cError+"; rows="+hb_ValToExp(aRows)+Chr(10))
      nFailures++
   ENDIF
   nCount:=leto_SQLExec("UPDATE SALES SET ITEM = 2 WHERE ITEM = 1",NIL,@cError)
   IF nCount!=1
      OutStd("Pending second JOIN-key update failed: "+cError+Chr(10))
      nFailures++
   ENDIF
   aRows:=leto_SQLQuery("SELECT s.ID, s.QTY, v.PRICE FROM STOCK s JOIN SALES v ON s.ID = v.ITEM",NIL,@cError,@aStats)
   IF ValType(aRows)!="A" .OR. Len(aRows)!=1 .OR. aRows[1][1]!=2 .OR. aRows[1][2]!=110 .OR. ;
      aRows[1][3]!=10 .OR. ;
      aStats[2]!=0 .OR. aStats[3]!=0
      OutStd("Pending transaction JOIN was not evaluated remotely: "+cError+;
         "; rows="+hb_ValToExp(aRows)+;
         "; stats="+hb_ValToExp(aStats)+Chr(10))
      nFailures++
   ENDIF
   aRows:=leto_SQLQuery("SELECT s.QTY FROM STOCK s WHERE s.QTY = 110",NIL,@cError,@aStats)
   IF ValType(aRows)!="A" .OR. Len(aRows)!=1 .OR. aRows[1][1]!=110 .OR. ;
      aStats[2]!=0 .OR. aStats[3]!=0
      OutStd("Pending transaction WHERE was not evaluated remotely: "+cError+;
         "; rows="+hb_ValToExp(aRows)+;
         "; stats="+hb_ValToExp(aStats)+Chr(10))
      nFailures++
   ENDIF
   aRows:=leto_SQLQuery("SELECT SUM(QTY) FROM STOCK",NIL,@cError,@aStats)
   IF ValType(aRows)!="A" .OR. Len(aRows)!=1 .OR. aRows[1][1]!=110 .OR. ;
      aStats[2]!=0 .OR. aStats[3]!=0 .OR. aStats[4]!=1
      OutStd("Pending transaction aggregate was not evaluated remotely: "+cError+;
         "; rows="+hb_ValToExp(aRows)+;
         "; stats="+hb_ValToExp(aStats)+Chr(10))
      nFailures++
   ENDIF
   aRows:=leto_SQLQuery("SELECT ID, SUM(QTY) FROM STOCK GROUP BY ID",NIL,@cError,@aStats)
   IF ValType(aRows)!="A" .OR. Len(aRows)!=1 .OR. aRows[1][1]!=2 .OR. ;
      aRows[1][2]!=110 .OR. aStats[4]!=1
      OutStd("Pending grouped aggregate failed: "+cError+"; rows="+hb_ValToExp(aRows)+Chr(10))
      nFailures++
   ENDIF
   nCount:=leto_SQLExec("DELETE FROM STOCK WHERE ID = 2",NIL,@cError)
   aRows:=leto_SQLQuery("SELECT COUNT(*) FROM STOCK",NIL,@cError,@aStats)
   IF nCount!=1 .OR. ValType(aRows)!="A" .OR. Len(aRows)!=1 .OR. ;
      aRows[1][1]!=0 .OR. aStats[4]!=1
      OutStd("Pending delete failed: "+cError+"; rows="+hb_ValToExp(aRows)+Chr(10))
      nFailures++
   ENDIF
   leto_Rollback(.F.)
   aRows:=leto_SQLQuery("SELECT QTY FROM STOCK",NIL,@cError,@aStats)
   IF ValType(aRows)!="A" .OR. Len(aRows)!=1 .OR. aRows[1][1]!=100
      OutStd("Rollback visibility failed: "+cError+"; rows="+hb_ValToExp(aRows)+Chr(10))
      nFailures++
   ENDIF
   dbCloseAll()
   FOR nIndex:=1 TO Len(aFiles)
      leto_FErase(aFiles[nIndex])
   NEXT
   leto_Disconnect()
   OutStd("Remote transaction read failures: "+hb_ntos(nFailures)+Chr(10))
   ErrorLevel(IIF(nFailures==0,0,1))
   RETURN

STATIC FUNCTION RemoteReadError(oError)
   LOCAL nIndex
   OutErr("Runtime: "+oError:Description+" "+oError:Operation+Chr(10))
   FOR nIndex:=1 TO 10
      OutErr(ProcName(nIndex)+"("+hb_ntos(ProcLine(nIndex))+")"+Chr(10))
   NEXT
   ErrorLevel(3)
   QUIT
   RETURN NIL
