' ====================================================================
' Native ATASCII full-screen message editor
' ====================================================================
' MSGEDIT.TMP is an internal handoff shared by MESSAGE, MAIL, FSE and MSGSAVE:
' signature, state, index record, subject, from, to, line count and body.

DIM NoteSect, NoteByte

FUNC LoadEditorDraft()
  FileName = DataDrive$
  FileName =+ "MSGEDIT.TMP"
  CLOSE #FileCh
  OPEN #FileCh, 4, 0, FileName
  INPUT #FileCh, ScratchText
  INPUT #FileCh, SpecText
  INPUT #FileCh, NextApp
  INPUT #FileCh, NoteSect
  INPUT #FileCh, MessageNumberText
  INPUT #FileCh, SubjectText
  INPUT #FileCh, FromName
  INPUT #FileCh, ToName
  INPUT #FileCh, MsgLines
  St = ERR()
  IF St = 1 AND ScratchText = "MUTINREX EDIT 2" AND SpecText = "EDIT" AND (NextApp = 9 OR NextApp = 10) AND MsgLines >= 0 AND MsgLines <= 16
    FOR Q1 = 1 TO MsgLines
      INPUT #FileCh, ScratchText
      Q2 = LEN(ScratchText) : IF Q2 > 120 THEN Q2 = 120
      Q3 = ADR(MsgText) + (Q1 - 1) * 121
      POKE Q3, Q2
      FOR Q4 = 1 TO Q2 : POKE Q3 + Q4, PEEK(ADR(ScratchText) + Q4) : NEXT Q4
    NEXT Q1
    St = ERR()
  ELSE
    St = 18
  ENDIF
  CLOSE #FileCh
  OpenModem()
  RETURN St = 1
ENDFUNC

' Replaces the draft with SAVE or ABORT state for its return module to consume.
FUNC SaveEditorDraft(SaveIt)
  FileName = DataDrive$
  FileName =+ "MSGEDIT.TMP"
  CLOSE #FileCh
  XIO 33, #FileCh, 0, 0, FileName
  OPEN #FileCh, 8, 0, FileName
  PRINT #FileCh; "MUTINREX EDIT 2"
  IF SaveIt THEN PRINT #FileCh; "SAVE" ELSE PRINT #FileCh; "ABORT"
  PRINT #FileCh; NextApp
  IF SaveIt
    PRINT #FileCh; NoteSect
    PRINT #FileCh; MessageNumberText
    PRINT #FileCh; SubjectText
    PRINT #FileCh; FromName
    PRINT #FileCh; ToName
    PRINT #FileCh; MsgLines
    FOR Q1 = 1 TO MsgLines
      PRINT #FileCh; $(ADR(MsgText) + (Q1 - 1) * 121)
    NEXT Q1
  ENDIF
  St = ERR()
  CLOSE #FileCh
  OpenModem()
  RETURN St = 1
ENDFUNC

' Writes one cell without allowing a stored ATASCII control byte to disturb
' the editor display. ESC quotes control bytes into their visible glyphs.
FUNC FsePutCell()
  IF (Q6 >= 27 AND Q6 <= 31) OR (Q6 >= 125 AND Q6 <= 127) OR (Q6 >= 155 AND Q6 <= 159) OR Q6 >= 253
    PUT #ModemCh, 27
  ENDIF
  PUT #ModemCh, Q6
ENDFUNC

' Emits exactly one 40-column row. Filling column 40 advances the terminal
' to column zero of the next screen row without adding a message EOL.
FUNC FseScreenLine()
  Q4 = LEN(TempText)
  IF Q4 > 40 THEN Q4 = 40
  FOR Q5 = 1 TO Q4
    Q6 = PEEK(ADR(TempText) + Q5)
    FsePutCell()
  NEXT Q5
  FOR Q5 = Q4 + 1 TO 40
    PUT #ModemCh, 32
  NEXT Q5
ENDFUNC

' Repaints the 16 body rows. From is row, Upto is logical column and Dir is
' the left edge of the current 40-column page (1, 41 or 81).
FUNC FseDraw()
  PUT #ModemCh, 125
  TempText = "ATASCII MESSAGE EDITOR  COL "
  TempText =+ STR$(1000 + Dir)[2]
  TempText =+ "-"
  TempText =+ STR$(1039 + Dir)[2]
  FseScreenLine()
  FOR Q1 = 1 TO 16
    Q2 = ADR(MsgText) + (Q1 - 1) * 121 + Dir
    FOR Q3 = 0 TO 39
      Q6 = PEEK(Q2 + Q3)
      FsePutCell()
    NEXT Q3
  NEXT Q1
  TempText = "^S SAVE  ^X ABORT  RETURN NEXT LINE"
  FseScreenLine()
  TempText = "ARROWS MOVE  ESC QUOTE  SH-DEL CLEAR"
  FseScreenLine()
  FOR Q1 = From TO 18
    PUT #ModemCh, 28
  NEXT Q1
  FOR Q1 = Dir TO Upto - 1
    PUT #ModemCh, 31
  NEXT Q1
ENDFUNC

' Trims fixed editing rows into the normal message-line representation.
FUNC FseFinish()
  MsgLines = 0
  FOR Q1 = 1 TO 16
    Q2 = ADR(MsgText) + (Q1 - 1) * 121
    Q3 = 120
    WHILE Q3 > 0 AND PEEK(Q2 + Q3) = 32
      DEC Q3
    WEND
    POKE Q2, Q3
    IF Q3 > 0 THEN MsgLines = Q1
  NEXT Q1
ENDFUNC

' Returns 1 to save and 0 to abort. ESC makes the next byte literal, except
' for ATASCII EOL, which cannot occur inside the line-oriented draft format.
FUNC FullScreenEditor()
  From = 1
  Upto = 1
  Dir = 1
  BFlag = NoEcho
  NoEcho = 1
  FOR Q1 = 1 TO 16
    Q2 = ADR(MsgText) + (Q1 - 1) * 121
    Q3 = 0
    IF Q1 <= MsgLines THEN Q3 = PEEK(Q2)
    IF Q3 > 120 THEN Q3 = 120
    FOR Q4 = Q3 + 1 TO 120
      POKE Q2 + Q4, 32
    NEXT Q4
    POKE Q2, 120
  NEXT Q1
  FseDraw()
  DO
    Q1 = GetChr()
    IF Lost THEN EXIT
    RawText = 0
    IF Q1 = 27
      Q1 = GetChr()
      IF Lost THEN EXIT
      RawText = 1
    ENDIF
    IF RawText
      IF Q1 = 0 OR Q1 = 155
        PUT #ModemCh, 253
      ELSE
        Q2 = ADR(MsgText) + (From - 1) * 121 + Upto
        POKE Q2, Q1
        Q6 = Q1
        FsePutCell()
        IF Upto < 120
          INC Upto
          IF Upto > Dir + 39
            Dir = Dir + 40
            FseDraw()
          ENDIF
        ELSE
          FseDraw()
        ENDIF
      ENDIF
    ELIF Q1 = 147
      FseFinish()
      IF MsgLines > 0
        NoEcho = BFlag
        RawText = 0
        PUT #ModemCh, 125
        RETURN 1
      ENDIF
      PUT #ModemCh, 253
    ELIF Q1 = 152
      NoEcho = BFlag
      RawText = 0
      PUT #ModemCh, 125
      RETURN 0
    ELIF Q1 = 28
      IF From > 1 THEN DEC From : PUT #ModemCh, 28 ELSE PUT #ModemCh, 253
    ELIF Q1 = 29
      IF From < 16 THEN INC From : PUT #ModemCh, 29 ELSE PUT #ModemCh, 253
    ELIF Q1 = 30
      IF Upto > 1
        DEC Upto
        IF Upto < Dir THEN Dir = Dir - 40 : FseDraw() ELSE PUT #ModemCh, 30
      ELSE
        PUT #ModemCh, 253
      ENDIF
    ELIF Q1 = 31
      IF Upto < 120
        INC Upto
        IF Upto > Dir + 39 THEN Dir = Dir + 40 : FseDraw() ELSE PUT #ModemCh, 31
      ELSE
        PUT #ModemCh, 253
      ENDIF
    ELIF Q1 = 126
      IF Upto > 1
        DEC Upto
        Q2 = ADR(MsgText) + (From - 1) * 121 + Upto
        POKE Q2, 32
        IF Upto < Dir
          Dir = Dir - 40
          FseDraw()
        ELSE
          PUT #ModemCh, 30
          PUT #ModemCh, 32
          PUT #ModemCh, 30
        ENDIF
      ELSE
        PUT #ModemCh, 253
      ENDIF
    ELIF Q1 = 156
      Q2 = ADR(MsgText) + (From - 1) * 121
      MSET Q2 + 1, 120, 32
      Upto = 1
      Dir = 1
      FseDraw()
    ELIF Q1 = 155
      IF From < 16
        INC From
        Upto = 1
        Dir = 1
        FseDraw()
      ELSE
        PUT #ModemCh, 253
      ENDIF
    ELIF (Q1 > 0 AND Q1 < 27) OR (Q1 >= 32 AND Q1 <= 124) OR (Q1 >= 128 AND Q1 <= 154) OR (Q1 >= 160 AND Q1 <= 252)
      Q2 = ADR(MsgText) + (From - 1) * 121 + Upto
      POKE Q2, Q1
      Q6 = Q1
      FsePutCell()
      IF Upto < 120
        INC Upto
        IF Upto > Dir + 39 THEN Dir = Dir + 40 : FseDraw()
      ELSE
        FseDraw()
      ENDIF
    ELSE
      PUT #ModemCh, 253
    ENDIF
  LOOP
  NoEcho = BFlag
  RawText = 0
  RETURN 0
ENDFUNC
