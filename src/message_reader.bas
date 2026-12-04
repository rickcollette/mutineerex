' MESSAGE reader and new-message launcher. Maintenance commands are compiled
' separately in MSGOPS so these are the only message bodies linked here.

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
    IF C = 24 THEN RETURN C
  ELSE
    FOR K = 1 TO MsgLines
      INPUT #FileCh, ScratchText
      IF ERR() <> 1
        CLOSE #FileCh
        PRINT #ModemCh; "SYSTEM ERROR --- TRY AGAIN."
        RETURN 24
      ENDIF
      C = SendLine(ScratchText)
      IF C = 24 THEN CLOSE #FileCh : RETURN C
    NEXT K
    CLOSE #FileCh
  ENDIF
  PRINT #ModemCh,
  RETURN C
ENDFUNC

FUNC ScanMessages(Mode)
  LOCAL NRec, F, T, C
  IF Mode < 0
    PRINT #ModemCh; "Quick Scan";
  ELIF Mode = 0
    PRINT #ModemCh; "Retrieve";
  ELSE
    PRINT #ModemCh; "Summary of";
  ENDIF
  PRINT #ModemCh; " Messages - "; BaseName
  FileName = MessageIndexFile
  IF ReadFile() <> 1 THEN RETURN
  PRINT #ModemCh; Msgs; " Messages"
  IF NOT XMode THEN ShowCtrlHelp()
  NRec = BufLen / 40
  IF NRec = 0 THEN PRINT #ModemCh; "No Messages" : RETURN
  Msgs = NRec
  PRINT #ModemCh; "First Msg# "; RecNum(1); "  Last Msg# "; RecNum(NRec)
  SpecText = ""
  IF LEN(LineText) > 2 THEN SpecText = LineText[3]
  DO
    IF Lost THEN RETURN
    IF SpecText = ""
      PRINT #ModemCh; "RETURN=Exit, Msg# From-To >";
      GLine() : PRINT #ModemCh,
      IF LineText = "" THEN RETURN
      SpecText = LineText
    ENDIF
    ParseRange()
    IF Dir = 0
      PRINT #ModemCh,
    ELSE
      F = FindRec(NRec)
      WHILE F >= 1 AND F <= NRec
        T = RecNum(F)
        IF Dir = 1 AND (T < From OR T > Upto) THEN EXIT
        IF Dir = -1 AND (T < Upto OR T > From) THEN EXIT
        IF Mode < 0
          PRINT #ModemCh; T; ". ";
          BPUT #ModemCh, ADR(Buf) + F * 40 - 36, 33
          PRINT #ModemCh,
          C = CheckPause()
        ELSE
          C = ShowMessage(F, Mode)
        ENDIF
        IF C = 24 THEN SpecText = "" : EXIT
        F = F + Dir
      WEND
    ENDIF
  LOOP
ENDFUNC

FUNC EnterMessage()
  FromName = NameText
  PRINT #ModemCh; "Enter Message---"
  PRINT #ModemCh; "SUBJECT: ";
  GLine()
  IF LineText = "" THEN RETURN
  SubjectText = LineText[1, 33]
  PRINT #ModemCh; "TO: <RETURN>=All ";
  GLine()
  IF Lost THEN RETURN
  IF LineText = ""
    LineText = "ALL"
    PRINT #ModemCh; "TO: "; LineText
    PRINT #ModemCh,
  ENDIF
  ToName = LineText[1, 40]
  MsgLines = 0
  StartNewEditor()
ENDFUNC

FUNC StartNewEditor()
  FileName = DataDrive$ : FileName =+ "MSGEDIT.TMP"
  CLOSE #FileCh
  XIO 33, #FileCh, 0, 0, FileName
  OPEN #FileCh, 8, 0, FileName
  PRINT #FileCh; "MUTINREX EDIT 2"
  PRINT #FileCh; "EDIT"
  PRINT #FileCh; 10
  PRINT #FileCh; 0
  PRINT #FileCh; MessageNumberText
  PRINT #FileCh; SubjectText
  PRINT #FileCh; FromName
  PRINT #FileCh; ToName
  PRINT #FileCh; 0
  St = ERR()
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
