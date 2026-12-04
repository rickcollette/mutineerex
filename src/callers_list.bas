' Caller-history browsing is used only by the main command loop.  Keeping it
' separate prevents the independently loaded LOGIN overlay from carrying it.

' Reads the next caller record while the modem is closed, going back to
' the start of the file at its end.  Returns 0 at the end marker.
FUNC NextCaller()
  LOCAL Tries
  DO
    INPUT #FileCh, ScratchText
    MessageMarker = ScratchText[1, 1]
    St = ERR()
    IF St = 1 AND MessageMarker = "*" THEN RETURN 0
    IF St = 1 OR St = 137
      INPUT #FileCh, ScratchText : FromName = ScratchText[1, 40]
      INPUT #FileCh, ScratchText : ToName = ScratchText[1, 40]
      INPUT #FileCh, ScratchText : MessageDate = ScratchText[1, 10]
      INPUT #FileCh, ScratchText : MessageTime = ScratchText[1, 8]
      St = ERR()
      IF St = 1 OR St = 137 THEN RETURN 1
    ENDIF
    INC Tries
    IF Tries > 2 THEN RETURN 0
    POINT #FileCh, NoteSect, NoteByte
  LOOP
ENDFUNC

' C: lists the callers from a date
FUNC ListCallers()
  LOCAL Tries, C, Ok
  GetTime()
  PRINT #ModemCh; CallNo; " Callers"
  CLOSE #FileCh
  OPEN #FileCh, 4, 0, CallerDataFile
  NOTE #FileCh, NoteSect, NoteByte
  POINT #FileCh, CSect, CByte
  INPUT #FileCh, ScratchText
  MessageMarker = ScratchText[1, 1]
  ' The oldest caller is the first "+" after the end marker
  DO
    INPUT #FileCh, ScratchText
    MessageMarker = ScratchText[1, 1]
    St = ERR()
    IF St = 1 AND MessageMarker = "+" THEN EXIT
    IF St <> 1 AND St <> 137
      INC Tries
      IF Tries > 1
        CLOSE #FileCh
        OpenModem()
        PRINT #ModemCh; "No callers"
        RETURN
      ENDIF
      POINT #FileCh, NoteSect, NoteByte
    ENDIF
  LOOP
  INPUT #FileCh, ScratchText : FromName = ScratchText[1, 40]
  INPUT #FileCh, ScratchText : ToName = ScratchText[1, 40]
  INPUT #FileCh, ScratchText : MessageDate = ScratchText[1, 10]
  INPUT #FileCh, ScratchText : MessageTime = ScratchText[1, 8]
  DO
    PRINT #ModemCh; "First Date:"; MessageDate; "-Last Date:"; NowDate
    PRINT #ModemCh; "ENTER Starting Date <MM/DD/YYYY>";
    GLine()
    IF LineText = ""
      CLOSE #FileCh
      RETURN
    ENDIF
    IF LEN(LineText) <> 10
      PRINT #ModemCh; "Date not in correct format."
    ELIF PEEK(ADR(LineText) + 3) = 47 AND PEEK(ADR(LineText) + 6) = 47
      IF LineText[7, 2] = "20" THEN EXIT
    ENDIF
  LOOP
  PRINT #ModemCh; "SEARCHING CALLERS..."
  Ok = 1
  WHILE Ok AND LineText <> MessageDate
    Ok = NextCaller()
  WEND
  IF Ok
    Dir = 1
    DO
      BufLen = 0
      ' A complete formatted record needs no more than 126 bytes.
      WHILE Ok AND BufLen + 126 <= BufSize
        TempText = "CALLER: " : TempText =+ FromName : BufAdd(1)
        TempText = "FROM: " : TempText =+ ToName : BufAdd(1)
        TempText = "AT: " : TempText =+ MessageTime : TempText =+ "  ON: " : TempText =+ MessageDate : BufAdd(1)
        TempText = "" : BufAdd(1)
        Ok = NextCaller()
      WEND
      OpenModem()
      IF Dir AND NOT XMode THEN ShowCtrlHelp()
      Dir = 0
      C = SendRaw()
      IF C = 24
        CLOSE #FileCh
        RETURN
      ENDIF
      IF NOT Ok THEN EXIT
    LOOP
  ENDIF
  CLOSE #FileCh
  OpenModem()
  PRINT #ModemCh; "*** END OF FILE ***"
ENDFUNC
