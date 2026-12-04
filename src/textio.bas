' Text screens and persistent caller counters shared by several modules.

FUNC ReadFile()
  LOCAL Code, N, Got
  CLOSE #FileCh
  BufLen = 0
  OPEN #FileCh, 4, 0, FileName
  Code = ERR()
  IF Code = 1
    DO
      N = BufSize - BufLen
      IF N = 0 THEN EXIT
      IF N > 255 THEN N = 255
      BGET #FileCh, ADR(Buf) + BufLen, N
      Code = ERR()
      ' EOS 0.7 can leave the previous transfer count in the IOCB on the
      ' zero-byte EOF call.  Only a successful BGET owns a new byte count.
      Got = 0
      IF Code = 1
        Got = DPEEK($348 + 16 * FileCh)
        BufLen = BufLen + Got
      ENDIF
      IF Code <> 1 OR Got = 0 THEN EXIT
    LOOP
    IF Code = 136 THEN Code = 1
  ENDIF
  CLOSE #FileCh
  IF Code <> 1
    PrinterOwn()
    PRINT #LogCh; "Error- "; Code; " FILE "; FileName
    LogCheck()
    OpenModem()
    PRINT #ModemCh,
    PRINT #ModemCh; "SYSTEM ERROR --- TRY AGAIN."
    RETURN Code
  ENDIF
  OpenModem()
  RETURN 1
ENDFUNC

FUNC SelectTextFile()
  RawText = 0
  IF AMode
    FileName =+ ".ATA"
  ELSE
    FileName =+ ".TXT"
    RawText = 1
  ENDIF
  Q1 = ResolveCachePath()
ENDFUNC

FUNC ReadTextFile()
  SelectTextFile()
  St = ReadFile()
  IF St <> 1 THEN RawText = 0
  RETURN St
ENDFUNC

FUNC SendTextFile(Help)
  SelectTextFile()
  Q2 = RawText
  RawText = 0
  OpenModem()
  IF Help AND NOT XMode THEN ShowCtrlHelp()
  PRINT #ModemCh,
  IF Q2
    AMode = 33
    OpenModem()
  ENDIF
  ' REMMS's resident reader reserves Buf(0..63) for an EOL-terminated path
  ' and streams the file through Buf(64..191). Continuous pager mode keeps
  ' automatic --More-- off while still honoring CTRL-S/CTRL-X.
  Q1 = LEN(FileName)
  IF Q1 > 62 THEN Q1 = 62
  FOR Q3 = 1 TO Q1
    Buf(Q3 - 1) = PEEK(ADR(FileName) + Q3)
  NEXT Q3
  Buf(Q1) = 155
  Q1 = USR($3EC1, ADR(Buf))
  Q3 = Q1
  IF Q2
    AMode = 0
    OpenModem()
  ENDIF
  IF Q3 > 1
    IF Q3 = 5 AND NOT LocalMode THEN Lost = 1
    PRINT #ModemCh,
    PRINT #ModemCh; "SYSTEM ERROR --- TRY AGAIN."
  ELIF Q3 = 1
    PRINT #ModemCh,
    PRINT #ModemCh; "Interrupted"
    RETURN 24
  ELSE
    PRINT #ModemCh,
  ENDIF
  RETURN 0
ENDFUNC

FUNC ShowTextFile()
  Q1 = SendTextFile(1)
ENDFUNC

FUNC SaveSystemMeta()
  CacheSystemMeta()
  CLOSE #FileCh
  OPEN #FileCh, 8, 0, SystemFile
  PRINT #FileCh; CSect
  PRINT #FileCh; CByte
  PRINT #FileCh; CallNo
  CLOSE #FileCh
ENDFUNC

FUNC BufAdd(Eol)
  Q1 = LEN(TempText)
  IF BufLen + Q1 + 1 > BufSize THEN RETURN
  MOVE ADR(TempText) + 1, ADR(Buf) + BufLen, Q1
  BufLen = BufLen + Q1
  IF Eol
    Buf(BufLen) = 155
    INC BufLen
  ENDIF
ENDFUNC
