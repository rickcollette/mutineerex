' ====================================================================
' File transfers: D (download), U (upload), text, XMODEM-CRC or YMODEM
' ====================================================================
' Binary protocols run in the native overlays built from RESOURCES/transfer.

' Controlled files use NAME.CTL: category, type and minimum level.
' Names have at most seven characters.  Q6=2 (delete) skips protocol.
' Sets BFlag for a good accessible name. Dir is 0 text, 1 XMODEM or 4 YMODEM.
FUNC AskFileName()
  BFlag = 0
  Dir = 0
  FileName$ = ""
  PRINT #ModemCh; "RETURN=Exit, File NAME.CTL >";
  GLine()
  IF L$ = "" THEN RETURN
  Q3 = LEN(L$)
  FOR Q1 = 1 TO Q3
    Q2 = PEEK(ADR(L$) + Q1)
    IF Q2 >= 97 AND Q2 <= 122
      Q2 = Q2 - 32
      POKE ADR(L$) + Q1, Q2
    ENDIF
  NEXT Q1
  Q4 = INSTR(L$, ".")
  IF Q4 < 2 OR Q4 > 8 OR Q4 <> Q3 - 3
    PRINT #ModemCh; "USE 1-7 CHARACTERS PLUS .CTL"
    RETURN
  ENDIF
  FOR Q1 = 1 TO Q4 - 1
    Q2 = PEEK(ADR(L$) + Q1)
    IF NOT ((Q2 >= 65 AND Q2 <= 90) OR (Q2 >= 48 AND Q2 <= 57))
      PRINT #ModemCh; "LETTERS AND DIGITS ONLY"
      RETURN
    ENDIF
  NEXT Q1
  Q2 = PEEK(ADR(L$) + Q4 + 1)
  IF NOT (Q2 = 71 OR Q2 = 65 OR Q2 = 84 OR Q2 = 82 OR Q2 = 85)
    PRINT #ModemCh; "CATEGORY: G,A,T,R,U"
    RETURN
  ENDIF
  Q2 = PEEK(ADR(L$) + Q4 + 2)
  IF NOT (Q2 = 67 OR Q2 = 69 OR Q2 = 88 OR Q2 = 66 OR Q2 = 84 OR Q2 = 85)
    PRINT #ModemCh; "TYPE: C,E,X,B,T,U"
    RETURN
  ENDIF
  Q5 = PEEK(ADR(L$) + Q4 + 3) - 48
  IF Q5 < 1 OR Q5 > UserLevel
    PRINT #ModemCh; "NO ACCESS TO THAT FILE LEVEL"
    RETURN
  ENDIF
  Q2 = FileStorageArea(L$)
  Q3 = -1
  IF Q2 >= 0
    ' AREAS.CFG is read from disk: release the 850/R-Verter concurrent
    ' stream first, as ListFiles does, or the disk SIO breaks the line.
    CloseModem()
    Q3 = ResolveFileArea(Q2)
    OpenModem()
  ENDIF
  IF Q3 <> 1
    PRINT #ModemCh; "FILE AREA CONFIGURATION ERROR"
    RETURN
  ENDIF
  FileName$ = AreaPath$
  FileName$ =+ L$
  BFlag = 1
  IF Q6 = 2 THEN RETURN
  PRINT #ModemCh; "PROTOCOL (X)MODEM-CRC, (Y)MODEM, (T)EXT >";
  DO
    Q1 = GetChr()
    IF Q1 >= 97 AND Q1 <= 122 THEN Q1 = Q1 - 32
  LOOP UNTIL Q1 = 88 OR Q1 = 89 OR Q1 = 84 OR Lost
  IF Q1 = 88 THEN Dir = 1
  IF Q1 = 89 THEN Dir = 4
  PRINT #ModemCh; CHR$(Q1)
ENDFUNC

' Adds up to ChunkSize bytes of the open file to Buf.
' BFlag gets the error code at the end of the file, else 0
FUNC ReadChunk()
  Q1 = ChunkSize
  IF BufLen + Q1 > BufSize THEN Q1 = BufSize - BufLen
  BFlag = 0
  St = 1
  DO
    IF Q1 = 0 THEN EXIT
    Q2 = Q1
    IF Q2 > 255 THEN Q2 = 255
    BGET #FileCh, ADR(Buf) + BufLen, Q2
    St = ERR()
    Q3 = DPEEK($348 + 16 * FileCh)
    BufLen = BufLen + Q3
    Q1 = Q1 - Q3
    IF St <> 1 OR Q3 = 0 THEN EXIT
  LOOP
  IF St <> 1 THEN BFlag = St
ENDFUNC

' Loads the selected native transfer image while R: is safely suspended.
FUNC LoadTransferOverlay(Direction, Protocol)
  IF Protocol = 4
    IF Direction = 1 THEN S$ = "D1:ymsend.ovl" ELSE S$ = "D1:ymrecv.ovl"
  ELSE
    IF Direction = 1 THEN S$ = "D1:xmsend.ovl" ELSE S$ = "D1:xmrecv.ovl"
  ENDIF
  CloseModem()
  CLOSE #FileCh : OPEN #FileCh, 4, 0, S$
  IF ERR() <> 1 THEN CLOSE #FileCh : OpenModem() : RETURN 0
  Offset = 0 : Code = 1
  DO
    N = 255 : IF N > 4896 - Offset THEN N = 4896 - Offset
    IF N <= 0 THEN Code = 18 : EXIT
    BGET #FileCh, $8900 + Offset, N
    Code = ERR() : Got = DPEEK($348 + 16 * FileCh) : Offset = Offset + Got
    IF Code <> 1 OR Got = 0 THEN EXIT
  LOOP
  CLOSE #FileCh : OpenModem()
  IF Code <> 136 OR Offset < 16 THEN RETURN 0
  IF DPEEK($8900) <> $584D OR DPEEK($8902) <> $3150 THEN RETURN 0
  IF PEEK($8904) <> 1 OR PEEK($8905) <> Protocol OR PEEK($8906) <> Direction THEN RETURN 0
  Q1 = DPEEK($890C)
  RETURN Q1 >= $8900 AND Q1 < $9C20
ENDFUNC

FUNC RunNativeTransfer(Direction, Protocol)
  IF LocalMode THEN RETURN 0
  IF NOT LoadTransferOverlay(Direction, Protocol) THEN RETURN 0
  N = LEN(FileName$) : IF N < 1 OR N > 63 THEN RETURN 0
  POKE RemmsSession + 163, 88 : POKE RemmsSession + 164, 70
  POKE RemmsSession + 165, 82 : POKE RemmsSession + 166, 49
  POKE RemmsSession + 167, 1
  POKE RemmsSession + 168, Direction
  ' Request protocol 1 is checksum XMODEM and 2 is XMODEM-CRC (the header
  ' family ID stays 1). The menu offers XMODEM-CRC, so an upload requests
  ' CRC with "C"; a download already follows the receiver's request.
  IF Protocol = 1
    POKE RemmsSession + 169, 2
  ELSE
    POKE RemmsSession + 169, Protocol
  ENDIF
  POKE RemmsSession + 170, 0
  POKE RemmsSession + 171, 1
  POKE RemmsSession + 172, 0 : POKE RemmsSession + 173, 0 : POKE RemmsSession + 174, 0
  POKE RemmsSession + 192, N
  FOR I = 1 TO N : POKE RemmsSession + 192 + I, PEEK(ADR(FileName$) + I) : NEXT I
  Q1 = RemmsRoute(1)
  Q1 = USR(@REMMS_NATIVE_CALL0, DPEEK($890C))
  Good = PEEK(RemmsSession + 171) = 8 AND PEEK(RemmsSession + 172) = 0
  IF DPEEK(RemmsApi + 93)
    Q1 = USR(@REMMS_NATIVE_CALL0, DPEEK(RemmsApi + 93) + 39)
    Q1 = USR(@REMMS_NATIVE_CALL0, DPEEK(RemmsApi + 93) + 3)
  ENDIF
  Q1 = RemmsRoute(2)
  ' A serial backend's R: can still be released after the overlay's last
  ' disk CIO; rebuild it before anything else reaches the caller.
  OpenModem()
  ' Discard protocol leftovers (a late ACK after a repeated "C", trailing
  ' EOT/CAN) so they are not read as the next command.
  PAUSE 30
  DrainInput(0)
  RETURN Good
ENDFUNC

' D: sends a file to the caller.
FUNC Download()
  LOCAL C
  Q6 = 0
  AskFileName()
  IF NOT BFlag THEN RETURN
  CloseModem()
  CLOSE #FileCh : OPEN #FileCh, 4, 0, FileName$
  St = ERR() : CLOSE #FileCh
  OpenModem()
  IF St <> 1
    PRINT #ModemCh, : PRINT #ModemCh; "Can't find that file"
    RETURN
  ENDIF
  GetTime()
  IF Dir AND NOT LocalMode
    PRINT #LogCh; "XDL "; FileName$; " "; NowTime$ : LogCheck()
    PRINT #ModemCh; "FILE: "; FileName$; " READY TO SEND"
    IF Dir = 4 THEN PRINT #ModemCh; "START YMODEM" ELSE PRINT #ModemCh; "START XMODEM-CRC"
    IF RunNativeTransfer(1, Dir)
      Q1 = UpdateUserStatistic(Name$, 1)
    ELSE
      PRINT #ModemCh, : PRINT #ModemCh; "* ABORTED *"
    ENDIF
    RETURN
  ENDIF
  CloseModem()
  OPEN #FileCh, 4, 0, FileName$
  PRINT #LogCh; "DL "; FileName$; " "; NowTime$ : LogCheck()
  BufLen = 0 : ReadChunk()
  OpenModem()
  PRINT #ModemCh; "FILE: "; FileName$
  IF NOT XMode THEN ShowCtrlHelp()
  PRINT #ModemCh,
  DO
    C = SendRaw()
    IF BFlag OR C = 24 OR C = 152 OR Lost THEN EXIT
    CloseModem() : BufLen = 0 : ReadChunk() : OpenModem()
  LOOP
  CLOSE #FileCh
  IF BFlag AND NOT Lost THEN Q1 = UpdateUserStatistic(Name$, 1)
  PRINT #ModemCh, : PRINT #ModemCh; "*** END OF FILE ***"
ENDFUNC

' Records the description shown by the categorized file list.
FUNC DescribeUpload()
  PRINT #ModemCh; "DESCRIPTION (70 CHARACTERS) >";
  Il = 70
  GLine()
  IF L$ = ""
    BaseDesc$ = "No description available."
  ELSE
    BaseDesc$ = L$[1, 70]
  ENDIF
  Q6 = 0
  UpdateFileCatalog()
  Q1 = UpdateUserStatistic(Name$, 0)
ENDFUNC

' U: receives a file from the caller
FUNC Upload()
  IF UserLevel < 8
    PRINT #ModemCh; "LEVEL 8 FILE MODERATOR REQUIRED"
    RETURN
  ENDIF
  Q6 = 1
  AskFileName()
  IF NOT BFlag THEN RETURN
  ' Show free space for the selected file's actual destination area.
  CloseModem()
  CLOSE #FileCh
  S$ = AreaPath$ : S$ =+ "*.XXX"
  OPEN #FileCh, 6, 0, S$
  S$ = ""
  DO
    INPUT #FileCh, S$
    IF ERR() <> 1 OR INSTR(S$, "FREE") > 0 THEN EXIT
  LOOP
  CLOSE #FileCh
  OpenModem()
  PRINT #ModemCh; S$
  PRINT #ModemCh,
  IF LocalMode THEN Dir = 0
  CloseModem()
  GetTime()
  IF Dir
    PRINT #LogCh; "XUP "; FileName$; " "; NowTime$
  ELSE
    PRINT #LogCh; "UP "; FileName$; " "; NowTime$
  ENDIF
  LogCheck()
  CLOSE #FileCh
  OPEN #FileCh, 4, 0, FileName$
  St = ERR()
  CLOSE #FileCh
  IF St = 1
    OpenModem()
    PRINT #ModemCh,
    PRINT #ModemCh; CHR$(ControlChar(0)); "FILE ALREADY EXISTS!!!"
    RETURN
  ENDIF
  IF Dir
    OpenModem()
    PRINT #ModemCh; "READY TO RECEIVE ";
    IF Dir = 4 THEN PRINT #ModemCh; "YMODEM" ELSE PRINT #ModemCh; "XMODEM-CRC"
    IF RunNativeTransfer(2, Dir) THEN DescribeUpload() ELSE PRINT #ModemCh; "* ABORTED *"
    RETURN
  ENDIF
  OPEN #FileCh, 8, 0, FileName$
  OpenModem()
  PRINT #ModemCh; "Upload --- Enter file <CR>=Exit "
  Il = 120
  DO
    PRINT #ModemCh; ">";
    GLine()
    CloseModem()
    IF L$ = "" THEN EXIT
    PRINT #FileCh; L$
    OpenModem()
  LOOP
  CLOSE #FileCh
  DescribeUpload()
ENDFUNC

' V: level 8/9 file moderators delete a controlled file
FUNC DeleteFile()
  IF UserLevel < 8
    PRINT #ModemCh; "LEVEL 8 FILE MODERATOR REQUIRED"
    RETURN
  ENDIF
  Q6 = 2
  AskFileName()
  IF NOT BFlag THEN RETURN
  PRINT #ModemCh; "Delete "; FileName$;
  IF NOT YesNo() THEN RETURN
  CloseModem()
  XIO 33, #FileCh, 0, 0, FileName$
  St = ERR()
  IF St = 1
    GetTime()
    PRINT #LogCh; "DEL "; FileName$; " BY "; Name$; " "; NowTime$
    LogCheck()
    Q6 = 1
    UpdateFileCatalog()
  ENDIF
  OpenModem()
  IF St = 1
    PRINT #ModemCh; "FILE DELETED"
  ELSE
    PRINT #ModemCh; "DELETE ERROR "; St
  ENDIF
ENDFUNC
