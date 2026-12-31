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
   IF ValType(aRows)!="A" .OR. Len(aRows)!=1 .OR. aRows[1][1]!=100 .OR. aRows[1][2]!=10 .OR. ;
      aStats[2]!=0 .OR. aStats[3]!=0
      OutStd("Empty-transaction JOIN was not remote: "+cError+"; stats="+hb_ValToExp(aStats)+Chr(10))
      nFailures++
   ENDIF
   aRows:=leto_SQLQuery("SELECT SUM(QTY) FROM STOCK",NIL,@cError,@aStats)
   IF ValType(aRows)!="A" .OR. Len(aRows)!=1 .OR. aRows[1][1]!=100 .OR. ;
      aStats[2]!=0 .OR. aStats[3]!=0
      OutStd("Empty-transaction aggregate was not remote: "+cError+"; stats="+hb_ValToExp(aStats)+Chr(10))
      nFailures++
   ENDIF

   nCount:=leto_SQLExec("UPDATE STOCK SET QTY = 110 WHERE ID = 1",NIL,@cError)
   IF nCount!=1
      OutStd("SQL update failed: "+cError+Chr(10))
      nFailures++
   ENDIF
   aRows:=leto_SQLQuery("SELECT s.QTY, v.PRICE FROM STOCK s JOIN SALES v ON s.ID = v.ITEM",NIL,@cError,@aStats)
   IF ValType(aRows)!="A" .OR. Len(aRows)!=1 .OR. aRows[1][1]!=110 .OR. aRows[1][2]!=10 .OR. ;
      aStats[3]==0
      OutStd("Pending transaction values were not read through the overlay: "+cError+;
         "; stats="+hb_ValToExp(aStats)+Chr(10))
      nFailures++
   ENDIF
   aRows:=leto_SQLQuery("SELECT SUM(QTY) FROM STOCK",NIL,@cError,@aStats)
   IF ValType(aRows)!="A" .OR. Len(aRows)!=1 .OR. aRows[1][1]!=110 .OR. ;
      aStats[3]==0
      OutStd("Pending aggregate was not read through the overlay: "+cError+;
         "; stats="+hb_ValToExp(aStats)+Chr(10))
      nFailures++
   ENDIF
   /* The disposable test process ends with the client transaction open.
      The runner destroys the temporary server and its data directory. */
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
