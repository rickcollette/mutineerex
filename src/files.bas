' ====================================================================
' Disk files
' ====================================================================

' Only the FILES module needs this selector.  Keeping it here avoids spending
' one of exBASIC's 256 variable slots in every unrelated live module.
DIM FileCategory

' Reads the file FileName into Buf (RFILE of the original).
' The modem is closed during the disk access and opened again.
' Returns 1, or the error code after telling the caller
FUNC ReadFile()
  LOCAL Code, N, Got
  CLOSE #FileCh
  BufLen = 0
  OPEN #FileCh, 4, 0, FileName
  Code = ERR()
  IF Code = 1
    ' EOS only transfers up to 255 bytes reliably in one request (the
    ' original RFILE used 255-byte XIO reads), so fill Buf in blocks.
    DO
      N = BufSize - BufLen
      IF N = 0 THEN EXIT
      IF N > 255 THEN N = 255
      BGET #FileCh, ADR(Buf) + BufLen, N
      Code = ERR()
      Got = DPEEK($348 + 16 * FileCh)
      BufLen = BufLen + Got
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

' Adds .ATA for an ATASCII terminal or .TXT for an ASCII terminal.
FUNC SelectTextFile()
  RawText = 0
  IF AMode
    FileName =+ ".ATA"
  ELSE
    FileName =+ ".TXT"
    RawText = 1
  ENDIF
ENDFUNC

' Selects and reads the terminal-specific version of FileName.
FUNC ReadTextFile()
  SelectTextFile()
  St = ReadFile()
  IF St <> 1 THEN RawText = 0
  RETURN St
ENDFUNC

' Sends the terminal-specific text screen FileName to the caller.
FUNC ShowTextFile()
  IF ReadTextFile() <> 1 THEN RETURN
  SendBuf(1)
ENDFUNC

' Writes the caller-log state to SYSTEM.MET
FUNC SaveSystemMeta()
  CacheSystemMeta()
  CLOSE #FileCh
  OPEN #FileCh, 8, 0, SystemFile
  PRINT #FileCh; CSect
  PRINT #FileCh; CByte
  PRINT #FileCh; CallNo
  CLOSE #FileCh
ENDFUNC

' Adds TempText to Buf, followed by an EOL when Eol is 1
FUNC BufAdd(Eol)
  Q1 = LEN(TempText)
  IF BufLen + Q1 + 1 > BufSize THEN RETURN
  MOVE ADR(TempText) + 1, ADR(Buf) + BufLen, Q1
  BufLen = BufLen + Q1
  IF Eol
    POKE ADR(Buf) + BufLen, 155
    INC BufLen
  ENDIF
ENDFUNC

' Sets TempText to the name of the selected file-list category.  Text files
' are a useful first view even though text is stored in the type byte;
' the other five views use the category byte of NAME.CTL.
FUNC FileCategoryName()
  IF FileCategory = 0
    TempText = "TEXT FILES"
  ELIF FileCategory = 1
    TempText = "GAMES"
  ELIF FileCategory = 2
    TempText = "APPLICATIONS"
  ELIF FileCategory = 3
    TempText = "TOOLS"
  ELIF FileCategory = 4
    TempText = "ARCHIVERS"
  ELSE
    TempText = "UNKNOWN"
  ENDIF
ENDFUNC

' Looks up FileName in FILES.DAT.  Records are NAME.CTL|description.
' Missing catalog files and uncataloged downloads get a useful default.
FUNC FindFileDescription()
  BaseDescription = "No description available."
  CLOSE #5
  LineText = FileDrive$
  LineText =+ "FILES.DAT"
  OPEN #5, 4, 0, LineText
  Q2 = ERR()
  IF Q2 = 1
    DO
      INPUT #5, LineText
      Q2 = ERR()
      IF Q2 <> 1 THEN EXIT
      Q1 = INSTR(LineText, "|")
      IF Q1 > 1 AND LineText[1, Q1 - 1] = FileName
        BaseDescription = LineText[Q1 + 1, 70]
        EXIT
      ENDIF
    LOOP
  ENDIF
  CLOSE #5
ENDFUNC

' Adds a 40-column table row to Buf.  The columns are 11, 8 and 19
' characters wide; description continuations leave the first two blank.
FUNC AddFileRow()
  TempText = FileName
  WHILE LEN(TempText) < 11
    TempText =+ " "
  WEND
  TempText =+ "|"
  IF Q6 = 71
    TempText =+ "GAME"
  ELIF Q6 = 65
    TempText =+ "APP"
  ELIF Q6 = 84
    TempText =+ "TOOL"
  ELIF Q6 = 82
    TempText =+ "ARCHIVER"
  ELSE
    TempText =+ "UNKNOWN"
  ENDIF
  WHILE LEN(TempText) < 20
    TempText =+ " "
  WEND
  TempText =+ "|"
  Q2 = 1
  DO
    Q3 = LEN(BaseDescription) - Q2 + 1
    IF Q3 > 19
      Q4 = 0
      FOR Q5 = 1 TO 19
        IF PEEK(ADR(BaseDescription) + Q2 + Q5 - 1) = 32 THEN Q4 = Q5
      NEXT Q5
      IF Q4 = 0 THEN Q4 = 19
      Q3 = Q4
    ENDIF
    TempText =+ BaseDescription[Q2, Q3]
    BufAdd(1)
    Q2 = Q2 + Q3
    WHILE Q2 <= LEN(BaseDescription) AND PEEK(ADR(BaseDescription) + Q2) = 32
      INC Q2
    WEND
    IF Q2 > LEN(BaseDescription) THEN EXIT
    TempText = "           |        |"
  LOOP
  TempText = "-----------+--------+-------------------"
  BufAdd(1)
ENDFUNC

' Rewrites FILES.DAT after a moderator uploads or deletes FileName.
' Q6 is true for deletion; otherwise BaseDescription is stored.
FUNC UpdateFileCatalog()
  AreaLine = FileName
  AreaBasename()
  ScratchText = AreaLine
  CLOSE #FileCh
  LineText = FileDrive$
  LineText =+ "FILES.DAT"
  OPEN #FileCh, 4, 0, LineText
  Q2 = ERR()
  BufLen = 0
  IF Q2 = 1
    DO
      INPUT #FileCh, TempText
      Q2 = ERR()
      IF Q2 <> 1 THEN EXIT
      Q1 = INSTR(TempText, "|")
      IF Q1 < 2 OR TempText[1, Q1 - 1] <> ScratchText THEN BufAdd(1)
    LOOP
  ENDIF
  CLOSE #FileCh
  IF NOT Q6
    TempText = ScratchText
    TempText =+ "|"
    TempText =+ BaseDescription
    BufAdd(1)
  ENDIF
  OPEN #FileCh, 8, 0, LineText
  Q2 = ERR()
  IF Q2 = 1 AND BufLen > 0 THEN BPUT #FileCh, ADR(Buf), BufLen
  IF ERR() <> 1 THEN Q2 = ERR()
  CLOSE #FileCh
  OpenModem()
  IF Q2 <> 1 THEN PRINT #ModemCh; "CATALOG UPDATE ERROR "; Q2
ENDFUNC

' F: lists accessible controlled files in the selected category.
FUNC ListFiles()
  CLOSE #FileCh
  Q1 = ResolveFileArea(FileCategory)
  IF Q1 <> 1
    OpenModem()
    PRINT #ModemCh; "CONFIGURATION ERROR "; AreaError
    RETURN
  ENDIF
  ScratchText = AreaPath
  ScratchText =+ "*.???"
  OPEN #FileCh, 6, 0, ScratchText
  BufLen = 0
  TempText = "CATEGORY: "
  FileCategoryName()
  ScratchText = TempText
  TempText = "CATEGORY: "
  TempText =+ ScratchText
  BufAdd(1)
  TempText = "FILENAME   |CATEGORY|DESCRIPTION"
  BufAdd(1)
  TempText = "-----------+--------+-------------------"
  BufAdd(1)
  BFlag = 0
  DO
    INPUT #FileCh, ScratchText
    IF ERR() <> 1 OR INSTR(ScratchText, "FREE SECTORS") > 0 THEN EXIT
    IF LEN(ScratchText) >= 13
      Q1 = PEEK(ADR(ScratchText) + 11)
      Q2 = PEEK(ADR(ScratchText) + 12)
      Q3 = PEEK(ADR(ScratchText) + 13) - 48
      IF (Q1 = 71 OR Q1 = 65 OR Q1 = 84 OR Q1 = 82 OR Q1 = 85) AND (Q2 = 67 OR Q2 = 69 OR Q2 = 88 OR Q2 = 66 OR Q2 = 84 OR Q2 = 85) AND Q3 >= 1 AND Q3 <= UserLevel
        Q6 = Q1
        FileName = ""
        FOR Q4 = 3 TO 10
          IF PEEK(ADR(ScratchText) + Q4) <> 32 THEN FileName =+ CHR$(PEEK(ADR(ScratchText) + Q4))
        NEXT Q4
        FileName =+ "."
        FileName =+ ScratchText[11, 3]
        IF FileStorageArea(FileName) = FileCategory
          FindFileDescription()
          AddFileRow()
          INC BFlag
        ENDIF
      ENDIF
    ENDIF
  LOOP
  CLOSE #FileCh
  IF BFlag = 0
    TempText = "NO FILES IN THIS CATEGORY"
    BufAdd(1)
  ENDIF
  OpenModem()
  SendBuf(1)
ENDFUNC

' J: selects a file category, then displays it.
FUNC ChangeFileCategory()
  PRINT #ModemCh; "1 TEXT FILES   2 GAMES"
  PRINT #ModemCh; "3 APPLICATIONS 4 TOOLS"
  PRINT #ModemCh; "5 ARCHIVERS    6 UNKNOWN"
  PRINT #ModemCh; "CATEGORY 1-6, RETURN=KEEP >";
  GLine()
  IF LineText <> ""
    Q1 = VAL(LineText)
    IF Q1 < 1 OR Q1 > 6
      PRINT #ModemCh; "CHOOSE A CATEGORY FROM 1 TO 6"; CHR$(ControlChar(0))
      RETURN
    ENDIF
    FileCategory = Q1 - 1
  ENDIF
  ListFiles()
ENDFUNC
