' Infrequent message-base selection, deletion and modification for MSGOPS.

FUNC RecNum(R)
  Q1 = ADR(Buf) + (R - 1) * 40
  Q2 = 0
  FOR Q3 = 0 TO 3
    Q2 = Q2 * 10 + PEEK(Q1 + Q3) - 48
  NEXT Q3
  RETURN Q2
ENDFUNC

FUNC ParseRange()
  From = 0 : Upto = 0 : Dir = 0
  Q2 = LEN(SpecText)
  IF Q2 = 0 THEN RETURN
  Q4 = ADR(SpecText) : Q1 = 1
  WHILE Q1 <= Q2
    Q3 = PEEK(Q4 + Q1)
    IF Q3 < 48 OR Q3 > 57 THEN EXIT
    IF From < 3000 THEN From = From * 10 + Q3 - 48
    INC Q1
  WEND
  IF Q1 <= Q2 AND PEEK(Q4 + Q1) = 45
    INC Q1
    WHILE Q1 <= Q2
      Q3 = PEEK(Q4 + Q1)
      IF Q3 < 48 OR Q3 > 57 THEN EXIT
      IF Upto < 3000 THEN Upto = Upto * 10 + Q3 - 48
      INC Q1
    WEND
    Dir = 1
    IF Upto < From THEN Dir = -1
  ELSE
    Upto = From : Dir = 1
  ENDIF
  IF Q1 < Q2 THEN SpecText = SpecText[Q1 + 1] ELSE SpecText = ""
ENDFUNC

FUNC FindRec(NRec)
  LOCAL F
  IF Dir = 1
    F = 1
    WHILE F <= NRec AND RecNum(F) < From : INC F : WEND
  ELSE
    F = NRec
    WHILE F >= 1 AND RecNum(F) > From : DEC F : WEND
  ENDIF
  RETURN F
ENDFUNC

FUNC ShowMessage(R, Mode)
  LOCAL P, C, K, Sect, Bt, Code
  P = ADR(Buf) + (R - 1) * 40
  Sect = PEEK(P + 37) * 256 + PEEK(P + 38)
  Bt = PEEK(P + 39)
  CLOSE #FileCh
  OPEN #FileCh, 4, 0, MessageDataFile
  POINT #FileCh, Sect, Bt
  INPUT #FileCh, ScratchText : MessageNumberText = ScratchText[1, 4]
  INPUT #FileCh, ScratchText : SubjectText = ScratchText[1, 33]
  INPUT #FileCh, ScratchText : MessageDate = ScratchText[1, 10]
  INPUT #FileCh, ScratchText : MessageTime = ScratchText[1, 8]
  INPUT #FileCh, ScratchText : FromName = ScratchText[1, 40]
  INPUT #FileCh, ScratchText : ToName = ScratchText[1, 40]
  INPUT #FileCh, MsgLines
  Code = ERR()
  IF MsgLines > 16 THEN MsgLines = 16
  IF Mode > 0 THEN CLOSE #FileCh
  OpenModem()
  IF Code <> 1
    CLOSE #FileCh
    PRINT #ModemCh; "SYSTEM ERROR --- TRY AGAIN."
    RETURN 24
  ENDIF
  TempText = "MSG# " : TempText =+ MessageNumberText : TempText =+ " DATE:" : TempText =+ MessageDate : TempText =+ " TIME:" : TempText =+ MessageTime
  C = SendLine(TempText) : IF C = 24 THEN RETURN C
  TempText = "FROM: " : TempText =+ FromName
  C = SendLine(TempText) : IF C = 24 THEN RETURN C
  TempText = "  TO: " : TempText =+ ToName
  C = SendLine(TempText) : IF C = 24 THEN RETURN C
  TempText = "SUBJ: " : TempText =+ SubjectText
  C = SendLine(TempText) : IF C = 24 THEN RETURN C
  IF Mode > 0
    C = SendLine("=========")
  ELSE
    FOR K = 1 TO MsgLines
      INPUT #FileCh, ScratchText
      IF ERR() <> 1 THEN CLOSE #FileCh : RETURN 24
      C = SendLine(ScratchText)
      IF C = 24 THEN CLOSE #FileCh : RETURN C
    NEXT K
    CLOSE #FileCh
  ENDIF
  PRINT #ModemCh,
  RETURN C
ENDFUNC

FUNC StartScreenEditor()
  LOCAL P, Sect, Bt, K
  FileName = DataDrive$ : FileName =+ "MSGEDIT.TMP"
  CLOSE #FileCh
  XIO 33, #FileCh, 0, 0, FileName
  OPEN #FileCh, 8, 0, FileName
  PRINT #FileCh; "MUTINREX EDIT 2"
  PRINT #FileCh; "EDIT"
  PRINT #FileCh; 10
  PRINT #FileCh; Q5
  PRINT #FileCh; MessageNumberText
  PRINT #FileCh; SubjectText
  PRINT #FileCh; FromName
  PRINT #FileCh; ToName
  PRINT #FileCh; MsgLines
  St = ERR()
  IF Q5 > 0 AND St = 1
    P = ADR(Buf) + (Q5 - 1) * 40
    Sect = PEEK(P + 37) * 256 + PEEK(P + 38)
    Bt = PEEK(P + 39)
    OPEN #6, 4, 0, MessageDataFile
    POINT #6, Sect, Bt
    FOR K = 1 TO 7 : INPUT #6, ScratchText : NEXT K
    IF ERR() <> 1
      St = ERR()
    ELSE
      FOR K = 1 TO MsgLines
        INPUT #6, ScratchText
        IF ERR() <> 1 THEN St = ERR() : EXIT
        PRINT #FileCh; ScratchText
        IF ERR() <> 1 THEN St = ERR() : EXIT
      NEXT K
    ENDIF
    CLOSE #6
  ENDIF
  IF St = 1 THEN St = ERR()
  CLOSE #FileCh
  OpenModem()
  IF St <> 1
    PRINT #ModemCh; "CAN'T START EDITOR, ERROR "; St
    RETURN
  ENDIF
  FileName = TextDrive$ : FileName =+ "fse.com"
  Q1 = ResolveCachePath()
  RunModule(8)
ENDFUNC

FUNC CanChange()
  IF UserLevel >= 8 THEN RETURN 1
  ScratchText = FromName
  RETURN SameName()
ENDFUNC

FUNC SelectMessage(Mode)
  LOCAL NRec, F
  FileName = MessageIndexFile
  IF ReadFile() <> 1 THEN RETURN 0
  NRec = BufLen / 40
  IF NRec = 0 THEN PRINT #ModemCh; "No Messages" : RETURN 0
  PRINT #ModemCh; "First Msg# "; RecNum(1); "  Last Msg# "; RecNum(NRec)
  SpecText = ""
  IF LEN(LineText) > 2 THEN SpecText = LineText[3]
  DO
    IF Lost THEN RETURN 0
    IF SpecText = ""
      IF Mode = 0
        PRINT #ModemCh; "<RETURN>=EXIT, Kill <Msg#>";
      ELSE
        PRINT #ModemCh; "<RETURN>=EXIT, Modify <Msg#>";
      ENDIF
      GLine()
      IF LineText = "" THEN RETURN 0
      SpecText = LineText
    ENDIF
    ParseRange() : SpecText = ""
    IF Dir <> 0
      F = FindRec(NRec)
      IF F >= 1 AND F <= NRec THEN EXIT
    ENDIF
  LOOP
  IF RecNum(F) <> From
    PRINT #ModemCh; "MESSAGE NOT FOUND"
    RETURN 0
  ENDIF
  RETURN F
ENDFUNC

FUNC KillMessage()
  LOCAL NRec, F, P
  PRINT #ModemCh; "Kill Message"
  F = SelectMessage(0)
  IF F = 0 THEN RETURN
  IF ShowMessage(F, 1) = 24 THEN RETURN
  IF NOT CanChange()
    PRINT #ModemCh; "AUTHOR OR MODERATOR REQUIRED"; CHR$(ControlChar(0))
    RETURN
  ENDIF
  PRINT #ModemCh; "Delete this message";
  IF NOT YesNo() THEN RETURN
  NRec = BufLen / 40
  P = ADR(Buf) + (F - 1) * 40
  IF F < NRec THEN MOVE P + 40, P, (NRec - F) * 40
  BufLen = (NRec - 1) * 40
  CLOSE #FileCh
  OPEN #FileCh, 8, 0, MessageIndexFile
  IF BufLen > 0 THEN BPUT #FileCh, ADR(Buf), BufLen
  CLOSE #FileCh
  Msgs = NRec - 1
  SaveBaseMeta()
  PrinterOwn()
  PRINT #LogCh; "KILLED MSG "; MessageNumberText; " BY "; NameText
  LogCheck()
  OpenModem()
  PRINT #ModemCh; "MESSAGE DELETED"
ENDFUNC

FUNC ModifyMessage()
  LOCAL F
  PRINT #ModemCh; "Modify Message"
  F = SelectMessage(1)
  IF F = 0 THEN RETURN
  IF ShowMessage(F, 0) = 24 THEN RETURN
  IF NOT CanChange()
    PRINT #ModemCh; "AUTHOR OR MODERATOR REQUIRED"; CHR$(ControlChar(0))
    RETURN
  ENDIF
  PRINT #ModemCh; "SUBJECT: "; SubjectText
  PRINT #ModemCh; "New subject <RETURN>=NO CHANGE ";
  GLine()
  IF LineText <> "" THEN SubjectText = LineText[1, 33]
  IF Lost THEN RETURN
  Q5 = F
  StartScreenEditor()
ENDFUNC
