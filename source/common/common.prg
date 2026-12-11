/*
 * Ini files reading procedure
 *
 * Copyright 2008 Alexander S. Kresin <alex / at / belacy.belgorod.su>
 *
 * This program is free software; you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation; either version 2, or (at your option)
 * any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this software; see the file COPYING.  If not, write to
 * the Free Software Foundation, Inc., 59 Temple Place, Suite 330,
 * Boston, MA 02111-1307 USA (or visit the web site http://www.gnu.org/).
 *
 * As a special exception, the Harbour Project gives permission for
 * additional uses of the text contained in its release of Harbour.
 *
 * The exception is that, if you link the Harbour libraries with other
 * files to produce an executable, this does not by itself cause the
 * resulting executable to be covered by the GNU General Public License.
 * Your use of that executable is in no way restricted on account of
 * linking the Harbour library code into it.
 *
 * This exception does not however invalidate any other reasons why
 * the executable file might be covered by the GNU General Public License.
 *
 * This exception applies only to the code released by the Harbour
 * Project under the name Harbour.  If you copy code from other
 * Harbour Project or Free Software Foundation releases into a copy of
 * Harbour, as the General Public License permits, the exception does
 * not apply to the code that you add in this way.  To avoid misleading
 * anyone as to the status of such modified files, you must delete
 * this exception notice from them.
 *
 * If you write modifications of your own for Harbour, it is your choice
 * whether to permit this exception to apply to your modifications.
 * If you do not wish that, delete this exception notice.
 *
 */

FUNCTION RDINI( fname )

   LOCAL stroka, strfull := "", poz1, vname
   LOCAL arr := {}, cData := hb_MemoRead( fname )

   IF Empty( cData ) .AND. ! File( fname )
      RETURN NIL
   ENDIF

   cData := StrTran( StrTran( cData, Chr( 13 ) + Chr( 10 ), Chr( 10 ) ), Chr( 13 ), Chr( 10 ) )
   FOR EACH stroka IN hb_ATokens( cData, Chr( 10 ) )
      stroka := AllTrim( stroka )
      IF Empty( stroka ) .OR. Left( stroka, 1 ) $ ";#"
         LOOP
      ENDIF
      IF Right( stroka, 1 ) == '&'
         strfull += Left( stroka, Len( stroka ) - 1 )
         LOOP
      ENDIF
      stroka := strfull + stroka
      strfull := ""

      IF Left( stroka, 1 ) == "["
         IF ( poz1 := At( "]", stroka ) ) > 1
            AAdd( arr, { Upper( SubStr( stroka, 2, poz1 - 2 ) ), {} } )
         ENDIF
      ELSEIF ( poz1 := At( "=", stroka ) ) != 0
         IF Empty( arr )
            AAdd( arr, { "MAIN", {} } )
         ENDIF
         vname := Upper( AllTrim( Left( stroka, poz1 - 1 ) ) )
         stroka := AllTrim( SubStr( stroka, poz1 + 1 ) )
         IF Left( stroka, 1 ) == '"' .AND. Right( stroka, 1 ) == '"'
            stroka := SubStr( stroka, 2, Len( stroka ) - 2 )
         ENDIF
         AAdd( arr[ Len( arr ), 2 ], { vname, stroka } )
      ENDIF
   NEXT

   RETURN arr
