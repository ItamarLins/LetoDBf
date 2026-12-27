/*
 * Editable, single-table SQL cursor for Harbour.
 * The source area is owned by the cursor. Navigation uses the ordered
 * snapshot of source record numbers; writes are validated under a lock.
 */
#include "hbusrrdd.ch"
#include "rddsys.ch"
#include "error.ch"
#include "rddleto.ch"

#define LC_SOURCE 1
#define LC_ALIAS  2
#define LC_MAP    3
#define LC_FIELDS 4
#define LC_ROWS   5
#define LC_POS    6
#define LC_BOF    7
#define LC_LOCKS  8

THREAD STATIC t_aLetoCursorOpening

/* Returns the opened alias, or NIL and an error message. */
FUNCTION leto_SQLCursor( cSql, cAlias, cError, aSources )
   LOCAL aPlan, aPrevious := t_aLetoCursorOpening, nOld := Select()
   LOCAL bError := ErrorBlock( {|e| Break(e)} ), xError, lOpened := .F.
   cError := ""
   IF ValType(cAlias)!="C" .OR. Empty(cAlias) .OR. Select(cAlias)!=0
      cError := "A free cursor alias is required"
      ErrorBlock(bError)
      RETURN NIL
   ENDIF
   BEGIN SEQUENCE
      aPlan := leto_SQLCursorPlan(cSql,aSources,@cError)
      IF aPlan==NIL
         Break(cError)
      ENDIF
      ASize(aPlan,LC_LOCKS)
      aPlan[LC_POS] := 1
      aPlan[LC_BOF] := Len(aPlan[LC_ROWS])==0
      aPlan[LC_LOCKS] := {=>}
      t_aLetoCursorOpening := aPlan
      dbUseArea(.T.,"LETOSQLCUR","LETOSQLCUR",cAlias,.T.,.F.)
      lOpened := Select(cAlias)>0
      IF !lOpened
         Break("Cannot open SQL cursor")
      ENDIF
   RECOVER USING xError
      IF ValType(xError)=="C"
         cError := xError
      ELSEIF ValType(xError)=="O"
         cError := xError:Description
      ELSE
         cError := "Cannot open SQL cursor"
      ENDIF
   END SEQUENCE
   t_aLetoCursorOpening := aPrevious
   IF !lOpened
      IF ValType(aPlan)=="A" .AND. Select(aPlan[LC_ALIAS])==aPlan[LC_SOURCE]
         dbSelectArea(aPlan[LC_SOURCE])
         dbCloseArea()
      ENDIF
      dbSelectArea(nOld)
   ENDIF
   ErrorBlock(bError)
   RETURN IIF(lOpened,cAlias,NIL)

FUNCTION LETOSQLCUR_GETFUNCTABLE( pCount, pTable, pSuper, nId, pSuperId )
   LOCAL aMethods[UR_METHODCOUNT]
   aMethods[UR_NEW]      := @LCNew()
   aMethods[UR_OPEN]     := @LCOpen()
   aMethods[UR_CLOSE]    := @LCClose()
   aMethods[UR_GOTO]     := @LCGoTo()
   aMethods[UR_GOTOP]    := @LCGoTop()
   aMethods[UR_GOBOTTOM] := @LCGoBottom()
   aMethods[UR_SKIP]     := @LCSkip()
   aMethods[UR_BOF]      := @LCBof()
   aMethods[UR_EOF]      := @LCEof()
   aMethods[UR_RECNO]    := @LCRecNo()
   aMethods[UR_RECID]    := @LCRecNo()
   aMethods[UR_RECCOUNT] := @LCCount()
   aMethods[UR_GETVALUE] := @LCGet()
   aMethods[UR_PUTVALUE] := @LCPut()
   aMethods[UR_LOCK]     := @LCLock()
   aMethods[UR_UNLOCK]   := @LCUnlock()
   aMethods[UR_DELETED]  := @LCDeleted()
   aMethods[UR_FLUSH]    := @LCFlush()
   aMethods[UR_GOCOLD]   := @LCFlush()
   aMethods[UR_GOHOT]    := @LCFlush()
   aMethods[UR_APPEND]   := @LCUnsupported()
   aMethods[UR_DELETE]   := @LCUnsupported()
   aMethods[UR_RECALL]   := @LCUnsupported()
   aMethods[UR_PACK]     := @LCUnsupported()
   aMethods[UR_ZAP]      := @LCUnsupported()
   RETURN USRRDD_GETFUNCTABLE(pCount,pTable,pSuper,nId,NIL,aMethods,pSuperId)

INIT PROCEDURE LETOSQLCUR_INIT()
   rddRegister("LETOSQLCUR",RDT_FULL)
   RETURN

STATIC FUNCTION LCNew(nWA)
   USRRDD_AREADATA(nWA,NIL)
   RETURN HB_SUCCESS

STATIC FUNCTION LCOpen(nWA,aInfo)
   LOCAL aPlan := t_aLetoCursorOpening, aField, aDef, nType
   IF ValType(aPlan)!="A" .OR. aInfo[UR_OI_NAME]!="LETOSQLCUR"
      RETURN HB_FAILURE
   ENDIF
   USRRDD_AREADATA(nWA,aPlan)
   IF UR_SUPER_SETFIELDEXTENT(nWA,Len(aPlan[LC_FIELDS]))!=HB_SUCCESS
      RETURN HB_FAILURE
   ENDIF
   FOR EACH aDef IN aPlan[LC_FIELDS]
      DO CASE
      CASE aDef[2]=="C"
         nType:=HB_FT_STRING
      CASE aDef[2]=="N"
         nType:=HB_FT_LONG
      CASE aDef[2]=="F"
         nType:=HB_FT_FLOAT
      CASE aDef[2]=="D"
         nType:=HB_FT_DATE
      CASE aDef[2]=="L"
         nType:=HB_FT_LOGICAL
      CASE aDef[2]=="M"
         nType:=HB_FT_MEMO
      CASE aDef[2]=="I"
         nType:=HB_FT_INTEGER
      CASE aDef[2]=="B"
         nType:=HB_FT_DOUBLE
      CASE aDef[2]=="Y"
         nType:=HB_FT_CURRENCY
      CASE aDef[2]=="T"
         nType:=HB_FT_TIMESTAMP
      OTHERWISE
         RETURN HB_FAILURE
      ENDCASE
      aField:={aDef[1],nType,0,aDef[3],aDef[4]}
      IF UR_SUPER_ADDFIELD(nWA,aField)!=HB_SUCCESS
         RETURN HB_FAILURE
      ENDIF
   NEXT
   RETURN UR_SUPER_OPEN(nWA,aInfo)

STATIC FUNCTION LCSourceOK(aPlan)
   RETURN ValType(aPlan)=="A" .AND. Select(aPlan[LC_ALIAS])==aPlan[LC_SOURCE]

STATIC FUNCTION LCClose(nWA)
   LOCAL aPlan := USRRDD_AREADATA(nWA)
   IF LCSourceOK(aPlan)
      dbSelectArea(aPlan[LC_SOURCE])
      dbUnlock()
      dbCloseArea()
      dbSelectArea(nWA)
   ENDIF
   USRRDD_AREADATA(nWA,NIL)
   RETURN UR_SUPER_CLOSE(nWA)

STATIC FUNCTION LCGoTo(nWA,nPos)
   LOCAL a := USRRDD_AREADATA(nWA), n := Len(a[LC_ROWS])
   a[LC_BOF] := n==0 .OR. nPos<1
   IF nPos<1 .AND. n>0
      a[LC_POS] := IIF(nPos==0,n+1,1)
      a[LC_BOF] := nPos<0
   ELSE
      a[LC_POS] := Min(Max(nPos,1),n+1)
   ENDIF
   RETURN HB_SUCCESS

STATIC FUNCTION LCGoTop(nWA)
   RETURN LCGoTo(nWA,1)

STATIC FUNCTION LCGoBottom(nWA)
   LOCAL a := USRRDD_AREADATA(nWA)
   RETURN LCGoTo(nWA,Max(1,Len(a[LC_ROWS])))

STATIC FUNCTION LCSkip(nWA,nSkip)
   LOCAL a := USRRDD_AREADATA(nWA), n := Len(a[LC_ROWS]), p := a[LC_POS]
   IF nSkip!=0
      p+=nSkip
      a[LC_BOF] := n==0 .OR. p<1
      a[LC_POS] := Min(Max(p,1),n+1)
   ENDIF
   RETURN HB_SUCCESS

STATIC FUNCTION LCBof(nWA,lValue)
   LOCAL a := USRRDD_AREADATA(nWA)
   lValue := a[LC_BOF]
   RETURN HB_SUCCESS

STATIC FUNCTION LCEof(nWA,lValue)
   LOCAL a := USRRDD_AREADATA(nWA)
   lValue := a[LC_POS]>Len(a[LC_ROWS])
   RETURN HB_SUCCESS

STATIC FUNCTION LCRecNo(nWA,nValue)
   LOCAL a := USRRDD_AREADATA(nWA)
   nValue := a[LC_POS]
   RETURN HB_SUCCESS

STATIC FUNCTION LCCount(nWA,nValue)
   LOCAL a := USRRDD_AREADATA(nWA)
   nValue := Len(a[LC_ROWS])
   RETURN HB_SUCCESS

STATIC FUNCTION LCGet(nWA,nField,xValue)
   LOCAL a := USRRDD_AREADATA(nWA), p := a[LC_POS]
   IF nField<1 .OR. nField>Len(a[LC_MAP])
      RETURN HB_FAILURE
   ENDIF
   IF p>Len(a[LC_ROWS])
      DO CASE
      CASE a[LC_FIELDS][nField][2]=="C" .OR. a[LC_FIELDS][nField][2]=="M"
         xValue := Space(IIF(a[LC_FIELDS][nField][2]=="C",a[LC_FIELDS][nField][3],0))
      CASE a[LC_FIELDS][nField][2]=="D"
         xValue := CToD("")
      CASE a[LC_FIELDS][nField][2]=="L"
         xValue := .F.
      CASE a[LC_FIELDS][nField][2]=="T"
         xValue := hb_SToT("")
      OTHERWISE
         xValue := 0
      ENDCASE
   ELSE
      xValue := a[LC_ROWS][p][3][a[LC_MAP][nField]]
   ENDIF
   RETURN HB_SUCCESS

/* Check the original snapshot while holding the source record lock. */
STATIC FUNCTION LCAcquire(nWA,a,p)
   LOCAL row, i, ok := .F., acquired := .F.
   IF !LCSourceOK(a) .OR. p<1 .OR. p>Len(a[LC_ROWS]) .OR. leto_ConnectionInTransaction()
      RETURN .F.
   ENDIF
   IF hb_HHasKey(a[LC_LOCKS],p)
      RETURN .T.
   ENDIF
   row := a[LC_ROWS][p]
   BEGIN SEQUENCE
      dbSelectArea(a[LC_SOURCE])
      dbGoTo(row[1])
      IF !Eof() .AND. RecNo()==row[1] .AND. dbRLock(row[1])
         acquired := .T.
         /* The LETO record buffer may predate a write by another client. */
         IF RddName()=="LETO"
            dbInfo(DBI_CLEARBUFFER)
         ENDIF
         dbGoTo(row[1])
         ok := !Eof() .AND. !Deleted()
         IF ok
            FOR i:=1 TO Len(row[3])
               IF !(FieldGet(i)==row[3][i])
                  ok:=.F.
                  EXIT
               ENDIF
            NEXT
         ENDIF
         IF ok
            a[LC_LOCKS][p] := row[1]
         ENDIF
      ENDIF
   ALWAYS
      IF acquired .AND. !ok
         dbSelectArea(a[LC_SOURCE])
         dbRUnlock(row[1])
      ENDIF
      dbSelectArea(nWA)
   END SEQUENCE
   RETURN ok

STATIC FUNCTION LCRelease(nWA,a,p)
   IF hb_HHasKey(a[LC_LOCKS],p)
      IF LCSourceOK(a)
         dbSelectArea(a[LC_SOURCE])
         dbRUnlock(a[LC_LOCKS][p])
         dbSelectArea(nWA)
      ENDIF
      hb_HDel(a[LC_LOCKS],p)
   ENDIF
   RETURN NIL

STATIC FUNCTION LCLock(nWA,aInfo)
   LOCAL a := USRRDD_AREADATA(nWA), p := a[LC_POS]
   IF aInfo[UR_LI_METHOD]==DBLM_FILE
      aInfo[UR_LI_RESULT] := .F.
      RETURN HB_SUCCESS
   ENDIF
   IF aInfo[UR_LI_METHOD]==DBLM_EXCLUSIVE
      LCUnlock(nWA,NIL)
   ENDIF
   IF ValType(aInfo[UR_LI_RECORD])=="N" .AND. aInfo[UR_LI_RECORD]>0
      p := aInfo[UR_LI_RECORD]
   ENDIF
   aInfo[UR_LI_RESULT] := LCAcquire(nWA,a,p)
   RETURN HB_SUCCESS

STATIC FUNCTION LCUnlock(nWA,nRec)
   LOCAL a := USRRDD_AREADATA(nWA), keys, p
   IF ValType(nRec)=="N" .AND. nRec>0
      LCRelease(nWA,a,nRec)
   ELSE
      keys := hb_HKeys(a[LC_LOCKS])
      FOR EACH p IN keys
         LCRelease(nWA,a,p)
      NEXT
   ENDIF
   RETURN HB_SUCCESS

STATIC FUNCTION LCPut(nWA,nField,xValue)
   LOCAL a := USRRDD_AREADATA(nWA), p := a[LC_POS], temporary, ok := .F., i
   IF nField<1 .OR. nField>Len(a[LC_MAP]) .OR. p>Len(a[LC_ROWS])
      RETURN LCError(nWA,EG_BOUND,"Invalid cursor field or position")
   ENDIF
   /* FieldPut(NIL) is ignored by Harbour itself. hb_FieldPut(NIL)
    * reaches the RDD; DBF fields here do not represent SQL NULL. */
   IF ValType(xValue)=="U"
      RETURN LCError(nWA,EG_DATATYPE,"DBF cursor cannot store NULL")
   ENDIF
   temporary := !hb_HHasKey(a[LC_LOCKS],p)
   IF !LCAcquire(nWA,a,p)
      RETURN LCError(nWA,EG_LOCK,"Source record changed, locked or unavailable")
   ENDIF
   BEGIN SEQUENCE
      dbSelectArea(a[LC_SOURCE])
      dbGoTo(a[LC_ROWS][p][1])
      NetErr(.F.)
      hb_FieldPut(a[LC_MAP][nField],xValue)
      dbCommit()
      ok := !NetErr()
      IF ok
         FOR i:=1 TO Len(a[LC_ROWS][p][3])
            a[LC_ROWS][p][3][i] := FieldGet(i)
         NEXT
      ENDIF
   ALWAYS
      dbSelectArea(nWA)
      IF temporary
         LCRelease(nWA,a,p)
      ENDIF
   END SEQUENCE
   IF !ok
      RETURN LCError(nWA,EG_WRITE,"Source record update failed")
   ENDIF
   RETURN HB_SUCCESS

STATIC FUNCTION LCDeleted(nWA,lValue)
   HB_SYMBOL_UNUSED(nWA)
   lValue := .F.
   RETURN HB_SUCCESS

STATIC FUNCTION LCFlush(nWA)
   HB_SYMBOL_UNUSED(nWA)
   RETURN HB_SUCCESS

STATIC FUNCTION LCUnsupported(nWA)
   RETURN LCError(nWA,EG_UNSUPPORTED,"Operation is not supported by SQL cursor")

STATIC FUNCTION LCError(nWA,nCode,cMessage)
   LOCAL e := ErrorNew()
   e:SubSystem := "LETOSQLCUR"
   e:GenCode := nCode
   e:Description := cMessage
   UR_SUPER_ERROR(nWA,e)
   RETURN HB_FAILURE
