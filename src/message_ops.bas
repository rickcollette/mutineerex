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
  Q2 = LEN(Spec$)
  IF Q2 = 0 THEN RETURN
  Q4 = ADR(Spec$) : Q1 = 1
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
  IF Q1 < Q2 THEN Spec$ = Spec$[Q1 + 1] ELSE Spec$ = ""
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
  CloseModem()
  CLOSE #FileCh
  OPEN #FileCh, 4, 0, MDF$
  POINT #FileCh, Sect, Bt
  INPUT #FileCh, S$ : MsgNo$ = S$[1, 4]
  INPUT #FileCh, S$ : Subj$ = S$[1, 33]
  INPUT #FileCh, S$ : MDate$ = S$[1, 10]
  INPUT #FileCh, S$ : MTime$ = S$[1, 8]
  INPUT #FileCh, S$ : From$ = S$[1, 40]
  INPUT #FileCh, S$ : ToWho$ = S$[1, 40]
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
  T$ = "MSG# " : T$ =+ MsgNo$ : T$ =+ " DATE:" : T$ =+ MDate$ : T$ =+ " TIME:" : T$ =+ MTime$
  C = SendLine(T$) : IF C = 24 THEN RETURN C
  T$ = "FROM: " : T$ =+ From$
  C = SendLine(T$) : IF C = 24 THEN RETURN C
  T$ = "  TO: " : T$ =+ ToWho$
  C = SendLine(T$) : IF C = 24 THEN RETURN C
  T$ = "SUBJ: " : T$ =+ Subj$
  C = SendLine(T$) : IF C = 24 THEN RETURN C
  IF Mode > 0
    C = SendLine("=========")
  ELSE
    FOR K = 1 TO MsgLines
      INPUT #FileCh, S$
      IF ERR() <> 1 THEN CLOSE #FileCh : RETURN 24
      C = SendLine(S$)
      IF C = 24 THEN CLOSE #FileCh : RETURN C
    NEXT K
    CLOSE #FileCh
  ENDIF
  PRINT #ModemCh,
  RETURN C
ENDFUNC

FUNC StartScreenEditor()
  LOCAL P, Sect, Bt, K
  FileName$ = DataDrive$ : FileName$ =+ "MSGEDIT.TMP"
  CloseModem()
  CLOSE #FileCh
  XIO 33, #FileCh, 0, 0, FileName$
  OPEN #FileCh, 8, 0, FileName$
  PRINT #FileCh; "MUTINREX EDIT 2"
  PRINT #FileCh; "EDIT"
  PRINT #FileCh; 10
  PRINT #FileCh; Q5
  PRINT #FileCh; MsgNo$
  PRINT #FileCh; Subj$
  PRINT #FileCh; From$
  PRINT #FileCh; ToWho$
  PRINT #FileCh; MsgLines
  St = ERR()
  IF Q5 > 0 AND St = 1
    P = ADR(Buf) + (Q5 - 1) * 40
    Sect = PEEK(P + 37) * 256 + PEEK(P + 38)
    Bt = PEEK(P + 39)
    OPEN #6, 4, 0, MDF$
    POINT #6, Sect, Bt
    FOR K = 1 TO 7 : INPUT #6, S$ : NEXT K
    IF ERR() <> 1
      St = ERR()
    ELSE
      FOR K = 1 TO MsgLines
        INPUT #6, S$
        IF ERR() <> 1 THEN St = ERR() : EXIT
        PRINT #FileCh; S$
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
  FileName$ = TextDrive$ : FileName$ =+ "fse.com"
  Q1 = ResolveCachePath()
  RunModule(8)
ENDFUNC

FUNC CanChange()
  IF UserLevel >= 8 THEN RETURN 1
  S$ = From$
  RETURN SameName()
ENDFUNC

FUNC SelectMessage(Mode)
  LOCAL NRec, F
  FileName$ = MIF$
  IF ReadFile() <> 1 THEN RETURN 0
  NRec = BufLen / 40
  IF NRec = 0 THEN PRINT #ModemCh; "No Messages" : RETURN 0
  PRINT #ModemCh; "First Msg# "; RecNum(1); "  Last Msg# "; RecNum(NRec)
  Spec$ = ""
  IF LEN(L$) > 2 THEN Spec$ = L$[3]
  DO
    IF Lost THEN RETURN 0
    IF Spec$ = ""
      IF Mode = 0
        PRINT #ModemCh; "<RETURN>=EXIT, Kill <Msg#>";
      ELSE
        PRINT #ModemCh; "<RETURN>=EXIT, Modify <Msg#>";
      ENDIF
      GLine()
      IF L$ = "" THEN RETURN 0
      Spec$ = L$
    ENDIF
    ParseRange() : Spec$ = ""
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
  CloseModem()
  CLOSE #FileCh
  OPEN #FileCh, 8, 0, MIF$
  IF BufLen > 0 THEN BPUT #FileCh, ADR(Buf), BufLen
  CLOSE #FileCh
  Msgs = NRec - 1
  SaveBaseMeta()
  PRINT #LogCh; "KILLED MSG "; MsgNo$; " BY "; Name$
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
  PRINT #ModemCh; "SUBJECT: "; Subj$
  PRINT #ModemCh; "New subject <RETURN>=NO CHANGE ";
  GLine()
  IF L$ <> "" THEN Subj$ = L$[1, 33]
  IF Lost THEN RETURN
  Q5 = F
  StartScreenEditor()
ENDFUNC
