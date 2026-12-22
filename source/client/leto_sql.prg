/*
 * Read-only SQL over Harbour DBFCDX work areas.
 * Sources are resolved by the caller. No SQL expression is compiled as Harbour.
 * See README.md for the supported grammar and limitations.
 */
REQUEST DBFCDX

FUNCTION leto_SQLQuery( cSql, aSources, cError, aStats )
   LOCAL s := { {}, 1 }, aTables := {}, aSelect := {}, aJoins := {}, aWhere := {}, aOrder := {}
   LOCAL aRows := {}, aOpen := {}, nOld := Select(), bOld := ErrorBlock( {|e| Break(e)} )
   LOCAL xError, lOk := .F., n
   LOCAL aExecution := {0,0,0} /* seeks, full scans, visited records */
   cError := ""
   aStats := aExecution
   BEGIN SEQUENCE
      IF ! HB_ISSTRING(cSql) .OR. Len(cSql) > 65536
         Break("Invalid SQL text")
      ENDIF
      s[1] := LQTokens(cSql)
      LQParse(s,aSelect,aTables,aJoins,aWhere,aOrder)
      FOR n:=1 TO Len(aTables)
         LQOpen(aTables[n],aSources,aOpen)
      NEXT
      aSelect := LQResolveSelect(aSelect,aTables)
      LQResolveConditions(aJoins,aWhere,aTables)
      LQResolveOrder(aOrder,aTables)
      LQWalk(1,aTables,aSelect,aJoins,aWhere,aOrder,aRows,aExecution)
      IF Len(aOrder)>0
         ASort(aRows,,,{|a,b| LQLess(a[2],b[2],aOrder)})
      ENDIF
      lOk := .T.
   RECOVER USING xError
      IF ValType(xError)=="C"
         cError := xError
      ELSEIF ValType(xError)=="O"
         cError := xError:Description
      ELSE
         cError := "SQL query failed"
      ENDIF
   END SEQUENCE
   FOR n:=Len(aOpen) TO 1 STEP -1
      dbSelectArea(aOpen[n])
      dbCloseArea()
   NEXT
   dbSelectArea(nOld)
   ErrorBlock(bOld)
   IF ! lOk
      RETURN NIL
   ENDIF
   FOR n:=1 TO Len(aRows)
      aRows[n] := aRows[n][1]
   NEXT
   RETURN aRows

STATIC FUNCTION LQTokens(c)
   LOCAL a := {}, i:=1, j, ch, q, v, n:=Len(c), closed
   DO WHILE i<=n
      ch := SubStr(c,i,1)
      DO CASE
      CASE Asc(ch)<=32
         i++
      CASE ch=="'" .OR. ch=='"'
         q:=ch
         v:=""
         closed:=.F.
         i++
         DO WHILE i<=n
            ch:=SubStr(c,i,1)
            IF ch==q
               IF SubStr(c,i+1,1)==q
                  v+=q
                  i+=2
               ELSE
                  i++
                  closed:=.T.
                  EXIT
               ENDIF
            ELSE
               v+=ch
               i++
            ENDIF
         ENDDO
         IF ! closed
            Break("Unterminated quoted string")
         ENDIF
         IF q=='"'
            AAdd(a,{"W",Upper(v)})
         ELSE
            AAdd(a,{"L",v})
         ENDIF
      CASE (ch>="A" .AND. ch<="Z") .OR. (ch>="a" .AND. ch<="z") .OR. ch=="_"
         j:=i
         DO WHILE i<=n
            ch:=SubStr(c,i,1)
            IF !( (Upper(ch)>="A" .AND. Upper(ch)<="Z") .OR. (ch>="0" .AND. ch<="9") .OR. ch=="_" .OR. ch=="." )
               EXIT
            ENDIF
            i++
         ENDDO
         AAdd(a,{"W",Upper(SubStr(c,j,i-j))})
      CASE (ch>="0" .AND. ch<="9") .OR. (ch=="-" .AND. SubStr(c,i+1,1)>="0" .AND. SubStr(c,i+1,1)<="9")
         j:=i
         IF ch=="-"
            i++
         ENDIF
         DO WHILE i<=n .AND. SubStr(c,i,1)>="0" .AND. SubStr(c,i,1)<="9"
            i++
         ENDDO
         IF SubStr(c,i,1)=="."
            i++
            DO WHILE i<=n .AND. SubStr(c,i,1)>="0" .AND. SubStr(c,i,1)<="9"
               i++
            ENDDO
         ENDIF
         AAdd(a,{"L",Val(SubStr(c,j,i-j))})
      CASE ch $ "=<>!"
         v:=SubStr(c,i,2)
         IF v=="<=" .OR. v==">=" .OR. v=="<>" .OR. v=="!="
            AAdd(a,{"P",v})
            i+=2
         ELSE
            AAdd(a,{"P",ch})
            i++
         ENDIF
      CASE ch $ "*,;"
         AAdd(a,{"P",ch})
         i++
      OTHERWISE
         Break("Unexpected SQL character: "+ch)
      ENDCASE
      IF Len(a)>8192
         Break("Too many SQL tokens")
      ENDIF
   ENDDO
   RETURN a

STATIC FUNCTION LQPeek(s)
   IF s[2]>Len(s[1])
      RETURN ""
   ENDIF
   IF s[1][s[2]][1]=="L"
      RETURN "<literal>"
   ENDIF
   RETURN s[1][s[2]][2]

STATIC FUNCTION LQTake(s)
   LOCAL t
   IF s[2]>Len(s[1])
      Break("Unexpected end of SQL")
   ENDIF
   t:=s[1][s[2]]
   s[2]++
   RETURN t

STATIC FUNCTION LQNeed(s,c)
   IF LQPeek(s)!=c
      Break("Expected "+c+" near "+LQPeek(s))
   ENDIF
   s[2]++
   RETURN NIL

STATIC FUNCTION LQWord(s)
   LOCAL t:=LQTake(s)
   IF t[1]!="W"
      Break("Expected identifier")
   ENDIF
   RETURN t[2]

STATIC FUNCTION LQReserved(c)
   RETURN c $ "|FROM|INNER|JOIN|ON|WHERE|AND|ORDER|BY|ASC|DESC|AS|" .AND. ;
      At("|"+c+"|","|FROM|INNER|JOIN|ON|WHERE|AND|ORDER|BY|ASC|DESC|AS|")>0

STATIC FUNCTION LQTable(s)
   LOCAL name:=LQWord(s), alias:=name
   IF "." $ name
      Break("Table names must be simple identifiers")
   ENDIF
   IF LQPeek(s)=="AS"
      s[2]++
      alias:=LQWord(s)
   ELSEIF ! Empty(LQPeek(s)) .AND. ! LQReserved(LQPeek(s)) .AND. LQPeek(s)!=";"
      alias:=LQWord(s)
   ENDIF
   IF "." $ alias
      Break("Invalid table alias")
   ENDIF
   /* name, SQL alias, work area, join tag, join field, seek operand */
   RETURN {name,alias,0,0,0,NIL}

STATIC FUNCTION LQOperand(s)
   LOCAL t:=LQTake(s)
   IF t[1]=="L"
      RETURN {"L",t[2],0}
   ELSEIF t[1]=="W"
      DO CASE
      CASE t[2]=="TRUE"
         RETURN {"L",.T.,0}
      CASE t[2]=="FALSE"
         RETURN {"L",.F.,0}
      CASE t[2]=="NULL"
         RETURN {"L",NIL,0}
      ENDCASE
      RETURN {"F",t[2],0}
   ENDIF
   RETURN Break("Expected field or literal")

STATIC FUNCTION LQParse(s,aSelect,aTables,aJoins,aWhere,aOrder)
   LOCAL c, t, lInner
   LQNeed(s,"SELECT")
   DO WHILE .T.
      c:=LQPeek(s)
      IF c=="*"
         s[2]++
         AAdd(aSelect,"*")
      ELSE
         AAdd(aSelect,LQWord(s))
      ENDIF
      IF LQPeek(s)=="AS"
         s[2]++
         LQWord(s) /* aliases do not change the positional result */
      ENDIF
      IF LQPeek(s)!=","
         EXIT
      ENDIF
      s[2]++
   ENDDO
   LQNeed(s,"FROM")
   AAdd(aTables,LQTable(s))
   DO WHILE LQPeek(s)=="INNER" .OR. LQPeek(s)=="JOIN"
      IF LQPeek(s)=="INNER"
         s[2]++
      ENDIF
      LQNeed(s,"JOIN")
      AAdd(aTables,LQTable(s))
      IF Len(aTables)>16
         Break("Too many joined tables")
      ENDIF
      LQNeed(s,"ON")
      AAdd(aJoins,{LQOperand(s),"=",NIL})
      LQNeed(s,"=")
      aJoins[Len(aJoins)][3]:=LQOperand(s)
   ENDDO
   IF LQPeek(s)=="WHERE"
      s[2]++
      DO WHILE .T.
         t:=LQOperand(s)
         c:=LQTake(s)
         IF c[1]!="P" .OR. ! ( c[2]=="=" .OR. c[2]=="<>" .OR. c[2]=="!=" .OR. ;
            c[2]=="<" .OR. c[2]==">" .OR. c[2]=="<=" .OR. c[2]==">=" )
            Break("Unsupported WHERE operator")
         ENDIF
         AAdd(aWhere,{t,c[2],LQOperand(s)})
         IF LQPeek(s)!="AND"
            EXIT
         ENDIF
         s[2]++
      ENDDO
   ENDIF
   IF LQPeek(s)=="ORDER"
      s[2]++
      LQNeed(s,"BY")
      DO WHILE .T.
         c:=LQWord(s)
         lInner:=.T.
         IF LQPeek(s)=="DESC" .OR. LQPeek(s)=="ASC"
            lInner:=LQPeek(s)=="ASC"
            s[2]++
         ENDIF
         AAdd(aOrder,{{"F",c,0},lInner})
         IF LQPeek(s)!=","
            EXIT
         ENDIF
         s[2]++
      ENDDO
   ENDIF
   IF LQPeek(s)==";"
      s[2]++
   ENDIF
   IF ! Empty(LQPeek(s))
      Break("Unsupported SQL near "+LQPeek(s))
   ENDIF
   RETURN NIL

STATIC FUNCTION LQOpen(t,aSources,aOpen)
   LOCAL file:=Lower(t[1])+".dbf", driver:="DBFCDX", i, alias, k:=1, found:=.F.
   IF ValType(aSources)=="A"
      FOR i:=1 TO Len(aSources)
         IF ValType(aSources[i])=="A" .AND. Len(aSources[i])>=2 .AND. Upper(aSources[i][1])==t[1]
            found:=.T.
            file:=aSources[i][2]
            IF Len(aSources[i])>=3
               driver:=Upper(aSources[i][3])
               IF driver!="DBFCDX" .AND. driver!="LETO"
                  Break("Unsupported RDD "+driver)
               ENDIF
            ENDIF
            EXIT
         ENDIF
      NEXT
      IF ! found
         Break("No source mapping for "+t[1])
      ENDIF
   ENDIF
   DO WHILE .T.
      alias:="LQ"+StrZero(k,6)
      IF Select(alias)==0
         EXIT
      ENDIF
      k++
   ENDDO
   dbUseArea(.T.,driver,file,alias,.T.,.T.)
   IF Select(alias)==0
      Break("Cannot open DBFCDX table "+file)
   ENDIF
   t[3]:=Select(alias)
   AAdd(aOpen,t[3])
   /* A conditional or unique default tag must not hide physical records. */
   OrdSetFocus(0)
   RETURN NIL

STATIC FUNCTION LQResolve(op,tables)
   LOCAL name:=op[2], dot, alias:="", field, i,j, found:=0, pos:=0
   IF op[1]=="L"
      RETURN op
   ENDIF
   dot:=At(".",name)
   IF dot>0
      alias:=Left(name,dot-1)
      field:=SubStr(name,dot+1)
   ELSE
      field:=name
   ENDIF
   FOR i:=1 TO Len(tables)
      IF Empty(alias) .OR. tables[i][2]==alias
         dbSelectArea(tables[i][3])
         j:=FieldPos(field)
         IF j>0
            IF found>0
               Break("Ambiguous field "+name)
            ENDIF
            found:=i
            pos:=j
         ENDIF
      ENDIF
   NEXT
   IF found==0
      Break("Unknown field "+name)
   ENDIF
   RETURN {"F",found,pos}

STATIC FUNCTION LQResolveSelect(a,tables)
   LOCAL out:={}, i,j,k
   FOR i:=1 TO Len(a)
      IF a[i]=="*"
         FOR j:=1 TO Len(tables)
            dbSelectArea(tables[j][3])
            FOR k:=1 TO FCount()
               AAdd(out,{"F",j,k})
            NEXT
         NEXT
      ELSE
         AAdd(out,LQResolve({"F",a[i],0},tables))
      ENDIF
   NEXT
   RETURN out

STATIC FUNCTION LQResolveConditions(joins,wheres,tables)
   LOCAL i,a,b,t,field,key,tag,expr
   FOR i:=1 TO Len(joins)
      joins[i][1]:=LQResolve(joins[i][1],tables)
      joins[i][3]:=LQResolve(joins[i][3],tables)
      a:=joins[i][1]
      b:=joins[i][3]
      IF a[1]!="F" .OR. b[1]!="F" .OR. ;
         !( (a[2]==i+1 .AND. b[2]<=i) .OR. (b[2]==i+1 .AND. a[2]<=i) )
         Break("JOIN must compare the new table with an earlier table")
      ENDIF
      IF a[2]==i+1
         field:=a
         key:=b
      ELSE
         field:=b
         key:=a
      ENDIF
      t:=tables[i+1]
      dbSelectArea(t[3])
      expr:=Upper(FieldName(field[3]))
      FOR tag:=1 TO OrdCount()
         IF Upper(AllTrim(OrdKey(tag)))==expr .AND. Empty(OrdFor(tag)) .AND. ;
            ! OrdIsUnique(tag) .AND. ! OrdCustom(tag)
            t[4]:=tag
            t[5]:=field[3]
            t[6]:=key
            EXIT
         ENDIF
      NEXT
   NEXT
   FOR i:=1 TO Len(wheres)
      wheres[i][1]:=LQResolve(wheres[i][1],tables)
      wheres[i][3]:=LQResolve(wheres[i][3],tables)
   NEXT
   RETURN NIL

STATIC FUNCTION LQResolveOrder(a,tables)
   LOCAL i
   FOR i:=1 TO Len(a)
      a[i][1]:=LQResolve(a[i][1],tables)
   NEXT
   RETURN NIL

STATIC FUNCTION LQValue(op,tables)
   IF op[1]=="L"
      RETURN op[2]
   ENDIF
   dbSelectArea(tables[op[2]][3])
   RETURN FieldGet(op[3])

STATIC FUNCTION LQCmp(a,b)
   LOCAL ta:=ValType(a), tb:=ValType(b)
   IF ta=="C" .AND. tb=="C"
      a:=RTrim(a)
      b:=RTrim(b)
   ENDIF
   IF ta!=tb
      RETURN iif(ta<tb,-1,1)
   ENDIF
   IF ta=="U"
      RETURN 0
   ENDIF
   IF ta=="L"
      RETURN iif(a==b,0,iif(a,1,-1))
   ENDIF
   IF a==b
      RETURN 0
   ENDIF
   RETURN iif(a<b,-1,1)

STATIC FUNCTION LQTest(cond,tables)
   LOCAL a:=LQValue(cond[1],tables), b:=LQValue(cond[3],tables), n
   IF a==NIL .OR. b==NIL .OR. ValType(a)!=ValType(b)
      RETURN .F.
   ENDIF
   n:=LQCmp(a,b)
   DO CASE
   CASE cond[2]=="="
      RETURN n==0
   CASE cond[2]=="<>" .OR. cond[2]=="!="
      RETURN n!=0
   CASE cond[2]=="<"
      RETURN n<0
   CASE cond[2]==">"
      RETURN n>0
   CASE cond[2]=="<="
      RETURN n<=0
   CASE cond[2]==">="
      RETURN n>=0
   ENDCASE
   RETURN .F.

STATIC FUNCTION LQWalk(depth,tables,sel,joins,wheres,orders,rows,stats)
   LOCAL t, i, key:=NIL, indexed:=.F., ok, vals, sort, area
   IF depth>Len(tables)
      FOR i:=1 TO Len(joins)
         IF ! LQTest(joins[i],tables)
            RETURN NIL
         ENDIF
      NEXT
      FOR i:=1 TO Len(wheres)
         IF ! LQTest(wheres[i],tables)
            RETURN NIL
         ENDIF
      NEXT
      IF Len(rows)>=100000
         Break("SQL result exceeds 100000 rows")
      ENDIF
      vals:={}
      sort:={}
      FOR i:=1 TO Len(sel)
         AAdd(vals,LQValue(sel[i],tables))
      NEXT
      FOR i:=1 TO Len(orders)
         AAdd(sort,LQValue(orders[i][1],tables))
      NEXT
      AAdd(rows,{vals,sort})
      RETURN NIL
   ENDIF
   t:=tables[depth]
   area:=t[3]
   IF t[4]>0
      key:=LQValue(t[6],tables)
      dbSelectArea(area)
      OrdSetFocus(t[4])
      /* Only seek compatible scalar keys. String keys are padded to field width. */
      IF ValType(key)==FieldType(t[5])
         IF ValType(key)=="C"
            key:=PadR(RTrim(key),FieldLen(t[5]))
         ENDIF
         indexed:=.T.
         stats[1]++
         ok:=dbSeek(key,.F.)
      ENDIF
   ENDIF
   IF ! indexed
      dbSelectArea(area)
      stats[2]++
      dbGoTop()
   ENDIF
   DO WHILE .T.
      dbSelectArea(area)
      IF Eof()
         EXIT
      ENDIF
      IF indexed
         IF ! ok .OR. LQCmp(FieldGet(t[5]),key)!=0
            EXIT
         ENDIF
      ENDIF
      IF ! Deleted()
         stats[3]++
         LQWalk(depth+1,tables,sel,joins,wheres,orders,rows,stats)
      ENDIF
      dbSelectArea(area)
      dbSkip()
   ENDDO
   RETURN NIL

STATIC FUNCTION LQLess(a,b,orders)
   LOCAL i,n
   FOR i:=1 TO Len(orders)
      n:=LQCmp(a[i],b[i])
      IF n!=0
         RETURN iif(orders[i][2],n<0,n>0)
      ENDIF
   NEXT
   RETURN .F.
