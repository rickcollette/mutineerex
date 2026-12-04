' ====================================================================
' Private user-to-user internal e-mail
' ====================================================================
' MAIL.DAT is append-only. A one-character status is changed in place:
' + unread, - read, * deleted. Only the addressed logged-in user is shown.

DIM NoteSect, NoteByte

' Copy a caller-owned line into the fixed 121-byte message record without a
' legacy 255-character slice/MOVE temporary.
FUNC StoreMailLine(K, CONST Line AS STRING)
  LOCAL N, Dest, I
  N = LEN(Line) : IF N > 120 THEN N = 120
  Dest = ADR(MsgText) + (K - 1) * 121
  POKE Dest, N
  FOR I = 1 TO N : POKE Dest + I, PEEK(ADR(Line) + I) : NEXT I
ENDFUNC

FUNC SetMailPath()
  FileName = DataDrive$
  FileName =+ "MAIL.DAT"
ENDFUNC

' Opens a validated mailbox for reading and leaves the modem suspended.
' Creates the signature-only file on first use.
FUNC OpenMailRead()
  SetMailPath()
  CLOSE #FileCh
  OPEN #FileCh, 4, 0, FileName
  St = ERR()
  IF St = 170
    CLOSE #FileCh
    OPEN #FileCh, 8, 0, FileName
    PRINT #FileCh; "MUTINREX MAIL 1"
    St = ERR()
    CLOSE #FileCh
    IF St = 1
      OPEN #FileCh, 4, 0, FileName
      St = ERR()
    ENDIF
  ENDIF
  IF St = 1
    INPUT #FileCh, ScratchText
    St = ERR()
    IF ScratchText <> "MUTINREX MAIL 1" THEN St = 18
  ENDIF
  IF St <> 1
    CLOSE #FileCh
    OpenModem()
    PRINT #ModemCh; "E-MAIL FILE ERROR "; St
    RETURN 0
  ENDIF
  RETURN 1
ENDFUNC

' Reads one record. From is the numeric ID. With Body nonzero, its text is
' copied into MsgText; otherwise the body is consumed without retaining it.
FUNC ReadMailRecord(Body)
  INPUT #FileCh, MessageMarker
  St = ERR()
  IF St <> 1 THEN RETURN 0
  INPUT #FileCh, From
  INPUT #FileCh, FromName
  INPUT #FileCh, ToName
  INPUT #FileCh, MessageDate
  INPUT #FileCh, MessageTime
  INPUT #FileCh, SubjectText
  INPUT #FileCh, MsgLines
  St = ERR()
  IF St <> 1 OR From < 1 OR From > 9999 OR MsgLines < 1 OR MsgLines > 16 THEN St = 18 : RETURN 0
  FOR Q1 = 1 TO MsgLines
    INPUT #FileCh, ScratchText
    IF Body THEN StoreMailLine(Q1, ScratchText)
  NEXT Q1
  St = ERR()
  RETURN St = 1
ENDFUNC

' True when ScratchText equals SpecText, without regard to case.
FUNC MailTargetMatches()
  IF LEN(ScratchText) <> LEN(SpecText) THEN RETURN 0
  FOR Q1 = 1 TO LEN(ScratchText)
    Q2 = PEEK(ADR(ScratchText) + Q1)
    Q3 = PEEK(ADR(SpecText) + Q1)
    IF Q2 >= 97 AND Q2 <= 122 THEN Q2 = Q2 - 32
    IF Q3 >= 97 AND Q3 <= 122 THEN Q3 = Q3 - 32
    IF Q2 <> Q3 THEN RETURN 0
  NEXT Q1
  RETURN 1
ENDFUNC

' Resolves SpecText to an active registered account and returns its canonical
' registered spelling in ToName.
FUNC ValidateMailRecipient()
  BFlag = 0
  CLOSE #FileCh
  OPEN #FileCh, 4, 0, UserFile
  IF ERR() = 1
    INPUT #FileCh, ScratchText
    IF ScratchText = "MUTINREX USERS 2"
      DO
        INPUT #FileCh, ScratchText                 ' full name
        IF ERR() <> 1 OR ScratchText = "*" THEN EXIT
        INPUT #FileCh, ScratchText                 ' handle
        Dir = MailTargetMatches()
        IF Dir THEN ToName = ScratchText[1, 20]
        INPUT #FileCh, TempText                 ' city
        INPUT #FileCh, TempText                 ' password
        INPUT #FileCh, Q4                 ' access
        IF Dir AND Q4 >= 1 AND Q4 <= 9 THEN BFlag = 1
        FOR Q1 = 1 TO 6 : INPUT #FileCh, TempText : NEXT Q1
        IF BFlag THEN EXIT
      LOOP
    ENDIF
  ENDIF
  CLOSE #FileCh
  OpenModem()
  RETURN BFlag
ENDFUNC

FUNC MailForMe()
  ScratchText = ToName
  RETURN SameName()
ENDFUNC

' Lists at most 100 nondeleted messages addressed to this account.
FUNC ListMailbox()
  IF NOT OpenMailRead() THEN RETURN
  BufLen = 0
  Upto = 0
  BFlag = 0
  TempText = "PRIVATE E-MAIL FOR "
  TempText =+ NameText
  BufAdd(1)
  DO
    IF NOT ReadMailRecord(0) THEN EXIT
    IF MessageMarker <> "*" AND MailForMe()
      INC Upto
      IF MessageMarker = "+" THEN INC BFlag
      IF Upto <= 100
        IF MessageMarker = "+" THEN TempText = "+" ELSE TempText = " "
        TempText =+ STR$(10000 + From)[2]
        TempText =+ " FROM:"
        TempText =+ FromName
        TempText =+ "  "
        TempText =+ SubjectText
        BufAdd(1)
      ENDIF
    ENDIF
  LOOP
  CLOSE #FileCh
  OpenModem()
  IF Upto = 0
    PRINT #ModemCh; "NO E-MAIL"
  ELSE
    SendBuf(0)
    PRINT #ModemCh; Upto; " MESSAGE(S), "; BFlag; " UNREAD"
    IF Upto > 100 THEN PRINT #ModemCh; "FIRST 100 SHOWN"
  ENDIF
ENDFUNC

FUNC ReadMail()
  LOCAL K
  PRINT #ModemCh; "READ E-MAIL # >";
  Il = 4
  GLine()
  IF LineText = "" THEN RETURN
  Upto = VAL(LineText)
  BFlag = 0
  IF NOT OpenMailRead() THEN RETURN
  DO
    NOTE #FileCh, NoteSect, NoteByte
    IF NOT ReadMailRecord(1) THEN EXIT
    IF From = Upto AND MessageMarker <> "*" AND MailForMe() THEN BFlag = 1 : EXIT
  LOOP
  CLOSE #FileCh
  IF BFlag AND MessageMarker = "+"
    OPEN #FileCh, 12, 0, FileName
    POINT #FileCh, NoteSect, NoteByte
    PRINT #FileCh; "-"
    CLOSE #FileCh
  ENDIF
  OpenModem()
  IF NOT BFlag THEN PRINT #ModemCh; "E-MAIL NOT FOUND" : RETURN
  TempText = "E-MAIL #" : TempText =+ STR$(Upto) : TempText =+ "  " : TempText =+ MessageDate : TempText =+ " " : TempText =+ MessageTime
  IF SendLine(TempText) = 24 THEN RETURN
  TempText = "FROM: " : TempText =+ FromName
  IF SendLine(TempText) = 24 THEN RETURN
  TempText = "SUBJ: " : TempText =+ SubjectText
  IF SendLine(TempText) = 24 THEN RETURN
  FOR K = 1 TO MsgLines
    IF SendLine($(ADR(MsgText) + (K - 1) * 121)) = 24 THEN RETURN
  NEXT K
ENDFUNC

FUNC DeleteMail()
  PRINT #ModemCh; "DELETE E-MAIL # >";
  Il = 4
  GLine()
  IF LineText = "" THEN RETURN
  Upto = VAL(LineText)
  PRINT #ModemCh; "DELETE E-MAIL "; Upto;
  IF NOT YesNo() THEN RETURN
  BFlag = 0
  IF NOT OpenMailRead() THEN RETURN
  DO
    NOTE #FileCh, NoteSect, NoteByte
    IF NOT ReadMailRecord(0) THEN EXIT
    IF From = Upto AND MessageMarker <> "*" AND MailForMe() THEN BFlag = 1 : EXIT
  LOOP
  CLOSE #FileCh
  IF BFlag
    OPEN #FileCh, 12, 0, FileName
    POINT #FileCh, NoteSect, NoteByte
    PRINT #FileCh; "*"
    St = ERR()
    CLOSE #FileCh
  ENDIF
  OpenModem()
  IF NOT BFlag
    PRINT #ModemCh; "E-MAIL NOT FOUND"
  ELIF St <> 1
    PRINT #ModemCh; "E-MAIL DELETE ERROR "; St
  ELSE
    PRINT #ModemCh; "E-MAIL DELETED"
  ENDIF
ENDFUNC

' Appends the outgoing envelope and MsgText body, assigning the next global
' four-digit mail ID. Deleted IDs are never reused.
FUNC AppendMail()
  SpecText = ToName
  TempText = SubjectText
  Q5 = 0
  IF NOT OpenMailRead() THEN RETURN 0
  DO
    NOTE #FileCh, NoteSect, NoteByte
    IF NOT ReadMailRecord(0) THEN EXIT
    IF From > Q5 THEN Q5 = From
  LOOP
  CLOSE #FileCh
  IF Q5 >= 9999
    OpenModem()
    PRINT #ModemCh; "E-MAIL FILE IS FULL"
    RETURN 0
  ENDIF
  INC Q5
  FromName = NameText
  ToName = SpecText
  SubjectText = TempText
  GetTime()
  OPEN #FileCh, 12, 0, FileName
  POINT #FileCh, NoteSect, NoteByte
  PRINT #FileCh; "+"
  PRINT #FileCh; Q5
  PRINT #FileCh; FromName
  PRINT #FileCh; ToName
  PRINT #FileCh; NowDate
  PRINT #FileCh; NowTime
  PRINT #FileCh; SubjectText
  PRINT #FileCh; MsgLines
  FOR Q1 = 1 TO MsgLines
    PRINT #FileCh; $(ADR(MsgText) + (Q1 - 1) * 121)
  NEXT Q1
  St = ERR()
  CLOSE #FileCh
  OpenModem()
  IF St <> 1
    PRINT #ModemCh; "E-MAIL SAVE ERROR "; St
    RETURN 0
  ENDIF
  PrinterOwn()
  PRINT #LogCh; "E-MAIL #"; Q5; " FROM "; NameText; " TO "; ToName
  LogCheck()
  Q1 = UpdateUserStatistic(NameText, 2)
  Q1 = UpdateUserStatistic(ToName, 3)
  PRINT #ModemCh; "E-MAIL SENT AS #"; Q5
  RETURN 1
ENDFUNC

FUNC StartMailEditor()
  FileName = DataDrive$
  FileName =+ "MSGEDIT.TMP"
  CLOSE #FileCh
  XIO 33, #FileCh, 0, 0, FileName
  OPEN #FileCh, 8, 0, FileName
  PRINT #FileCh; "MUTINREX EDIT 2"
  PRINT #FileCh; "EDIT"
  PRINT #FileCh; 9
  PRINT #FileCh; 0
  PRINT #FileCh; ""
  PRINT #FileCh; SubjectText
  PRINT #FileCh; NameText
  PRINT #FileCh; ToName
  PRINT #FileCh; 0
  St = ERR()
  CLOSE #FileCh
  OpenModem()
  IF St <> 1 THEN PRINT #ModemCh; "CAN'T START EDITOR, ERROR "; St : RETURN
  FileName = TextDrive$ : FileName =+ "fse.com"
  Q1 = ResolveCachePath()
  RunModule(8)
ENDFUNC

FUNC AddMailLines()
  MsgLines = 0
  Il = 120
  PRINT #ModemCh; "ENTER TEXT, BLANK LINE ENDS"
  DO
    INC MsgLines
    IF MsgLines > 16 THEN EXIT
    PRINT #ModemCh; MsgLines; " ";
    GLine()
    IF LineText = "" THEN EXIT
    StoreMailLine(MsgLines, LineText)
  LOOP
  DEC MsgLines
ENDFUNC

FUNC SendMail()
  PRINT #ModemCh; "SEND TO USER >";
  Il = 40
  GLine()
  IF LineText = "" THEN RETURN
  SpecText = LineText
  IF NOT ValidateMailRecipient() THEN PRINT #ModemCh; "ACTIVE USER NOT FOUND" : RETURN
  PRINT #ModemCh; "SUBJECT >";
  Il = 33
  GLine()
  IF LineText = "" THEN RETURN
  SubjectText = LineText
  FromName = NameText
  MsgLines = 0
  IF AMode OR LocalMode
    StartMailEditor()
  ELSE
    AddMailLines()
    IF MsgLines > 0
      PRINT #ModemCh; "SEND THIS E-MAIL";
      IF YesNo() THEN Q1 = AppendMail()
    ENDIF
  ENDIF
ENDFUNC

' Completes or resumes an FSE handoff addressed back to app 9.
FUNC ResumeMailEditor()
  FileName = DataDrive$
  FileName =+ "MSGEDIT.TMP"
  CLOSE #FileCh
  OPEN #FileCh, 4, 0, FileName
  St = ERR()
  IF St = 170 THEN CLOSE #FileCh : RETURN 0
  INPUT #FileCh, ScratchText
  INPUT #FileCh, SpecText
  INPUT #FileCh, Q4
  St = ERR()
  IF St <> 1 OR ScratchText <> "MUTINREX EDIT 2" OR Q4 <> 9
    CLOSE #FileCh
    XIO 33, #FileCh, 0, 0, FileName
    PRINT #ModemCh; "EDITOR DRAFT ERROR"
    RETURN 1
  ENDIF
  IF SpecText = "EDIT"
    CLOSE #FileCh
    FileName = TextDrive$ : FileName =+ "fse.com"
    Q1 = ResolveCachePath()
    RunModule(8)
  ENDIF
  IF SpecText = "ABORT"
    CLOSE #FileCh
    XIO 33, #FileCh, 0, 0, FileName
    PRINT #ModemCh; "E-MAIL ABORTED"
    RETURN 1
  ENDIF
  INPUT #FileCh, NoteSect
  INPUT #FileCh, MessageNumberText
  INPUT #FileCh, SubjectText
  INPUT #FileCh, FromName
  INPUT #FileCh, ToName
  INPUT #FileCh, MsgLines
  IF SpecText <> "SAVE" OR MsgLines < 1 OR MsgLines > 16
    St = 18
  ELSE
    FOR Q1 = 1 TO MsgLines
      INPUT #FileCh, ScratchText
      StoreMailLine(Q1, ScratchText)
    NEXT Q1
    St = ERR()
  ENDIF
  CLOSE #FileCh
  FileName = DataDrive$
  FileName =+ "MSGEDIT.TMP"
  XIO 33, #FileCh, 0, 0, FileName
  ScratchText = FromName
  IF St <> 1 OR NOT SameName() THEN PRINT #ModemCh; "EDITOR DRAFT ERROR" : RETURN 1
  SpecText = ToName
  IF NOT ValidateMailRecipient() THEN PRINT #ModemCh; "RECIPIENT IS NO LONGER ACTIVE" : RETURN 1
  Q1 = AppendMail()
  RETURN 1
ENDFUNC

FUNC MailLoop()
  ListMailbox()
  DO
    IF Lost THEN RETURN
    PRINT #ModemCh,
    PRINT #ModemCh; "E-MAIL: (L)IST (R)EAD (S)END (D)ELETE (X)EXIT >";
    ' Read through RETURN so the next prompt cannot consume this command's EOL.
    Il = 120
    GLine()
    IF LineText <> ""
      Q1 = PEEK(ADR(LineText) + 1)
      IF Q1 >= 97 AND Q1 <= 122 THEN Q1 = Q1 - 32
      IF Q1 = 76
        ListMailbox()
      ELIF Q1 = 82
        ReadMail()
      ELIF Q1 = 83
        SendMail()
      ELIF Q1 = 68
        DeleteMail()
      ELIF Q1 = 88
        RETURN
      ELSE
        PUT #ModemCh, ControlChar(0)
      ENDIF
    ENDIF
  LOOP
ENDFUNC
