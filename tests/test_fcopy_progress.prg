/*
 * Read-only server test. EnableFileFunc must be enabled on the test server.
 * Arguments: host:port remote-file new-local-destination
 * The destination and its ".legacy" sibling must not exist.
 */
#include "fileio.ch"
REQUEST LETO

PROCEDURE Main(cServidor,cOrigem,cDestino)
LOCAL nBytes := 0, nAnterior := 0, nTotal, nPos := 0, nParte, nLido
LOCAL cRemoto, cBuffer, nHandle, lProgresso := .T., lOk
IF Empty(cServidor) .OR. Empty(cOrigem) .OR. Empty(cDestino)
   ? "Uso: test_fcopy_progress host:port origem destino_novo"
   ErrorLevel(1)
   RETURN
ENDIF
IF hb_vfExists(cDestino) .OR. hb_vfExists(cDestino+".legacy")
   ? "O destino ja existe."
   ErrorLevel(1)
   RETURN
ENDIF
IF leto_Connect("//"+cServidor+"/") < 0
   ? "Falha na conexao."
   ErrorLevel(1)
   RETURN
ENDIF
nTotal := Leto_FileSize(cOrigem)
IF nTotal < 0
   ? "Origem indisponivel."
   leto_Disconnect()
   ErrorLevel(1)
   RETURN
ENDIF
lOk := Leto_FCopyFromSrv(cDestino,cOrigem,1024,@nBytes, ;
   {|nFeito,nTamanho| lProgresso := lProgresso .AND. ;
      nFeito > nAnterior .AND. nTamanho == nTotal, nAnterior := nFeito})
IF !lOk .OR. !lProgresso .OR. nBytes != nTotal .OR. hb_vfSize(cDestino) != nTotal
   ? "Falha na copia ou progresso."
   leto_Disconnect()
   ErrorLevel(1)
   RETURN
ENDIF
nHandle := FOpen(cDestino,FO_READ+FO_SHARED)
IF nHandle < 0
   leto_Disconnect()
   ErrorLevel(1)
   RETURN
ENDIF
DO WHILE nPos < nTotal
   nParte := Min(65536,nTotal-nPos)
   cBuffer := Space(nParte)
   nLido := FRead(nHandle,@cBuffer,nParte)
   IF nLido != nParte .OR. Leto_FileRead(cOrigem,nPos,nParte,@cRemoto) != nParte .OR. ;
      !(cBuffer == cRemoto)
      lOk := .F.
      EXIT
   ENDIF
   nPos += nParte
ENDDO
FClose(nHandle)
IF lOk
   lOk := Leto_FCopyFromSrv(cDestino+".legacy",cOrigem,1024)
ENDIF
leto_Disconnect()
IF !lOk
   ? "Falha na verificacao ou chamada antiga."
   ErrorLevel(1)
   RETURN
ENDIF
? "Copia e progresso OK. Bytes:",nBytes
RETURN
