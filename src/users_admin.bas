' Level administration is part of MAINBBS, not the LOGIN overlay.

FUNC SkipAdminUserLines(N)
  FOR Q1 = 1 TO N
    INPUT #FileCh, TempText
    IF ERR() <> 1 THEN RETURN 0
  NEXT Q1
  RETURN 1
ENDFUNC

' True if ScratchText and SpecText are the same name, ignoring case
FUNC SameTarget()
  Dir = 0
  Q2 = LEN(SpecText)
  IF LEN(ScratchText) <> Q2 THEN RETURN
  Q5 = ADR(ScratchText)
  Q6 = ADR(SpecText)
  FOR Q1 = 1 TO Q2
    Q3 = PEEK(Q5 + Q1)
    Q4 = PEEK(Q6 + Q1)
    IF Q3 >= 97 AND Q3 <= 122 THEN Q3 = Q3 - 32
    IF Q4 >= 97 AND Q4 <= 122 THEN Q4 = Q4 - 32
    IF Q3 <> Q4 THEN RETURN
  NEXT Q1
  Dir = 1
ENDFUNC

' Z: level 9 changes a version-2 user's access level in place. The level line
' is always one byte, so the fixed preallocation and following records do not
' move.
FUNC ManageUsers()
  IF UserLevel < 9
    PRINT #ModemCh; "LEVEL 9 REQUIRED"
    RETURN
  ENDIF
  PRINT #ModemCh; "User name >";
  Il = 40
  GLine()
  IF LineText = "" THEN RETURN
  SpecText = LineText
  PRINT #ModemCh; "New level 0-9 (0=disabled) >";
  GLine()
  From = VAL(LineText)
  IF From < 0 OR From > 9
    PRINT #ModemCh; "NOT VALID"
    RETURN
  ENDIF
  ScratchText = SysopName$
  SameTarget()
  IF Dir AND From <> 9
    PRINT #ModemCh; "CONFIGURED SYSOP IS ALWAYS LEVEL 9"
    RETURN
  ENDIF
  CLOSE #FileCh
  OPEN #FileCh, 12, 0, UserFile
  St = ERR() : BFlag = 0
  IF St = 1
    INPUT #FileCh, ScratchText
    IF ScratchText <> "MUTINREX USERS 2"
      St = 168
    ELSE
      DO
        INPUT #FileCh, ScratchText                 ' full name
        IF ERR() <> 1 OR ScratchText = "*" THEN EXIT
        INPUT #FileCh, ScratchText                 ' handle
        SameTarget()
        IF NOT SkipAdminUserLines(2) THEN St = ERR() : EXIT
        NOTE #FileCh, NoteSect, NoteByte   ' fixed one-byte level line
        INPUT #FileCh, Q1
        IF Dir
          POINT #FileCh, NoteSect, NoteByte
          PRINT #FileCh; From
          St = ERR() : BFlag = 1
          EXIT
        ENDIF
        IF NOT SkipAdminUserLines(6) THEN St = ERR() : EXIT
      LOOP
    ENDIF
  ENDIF
  CLOSE #FileCh
  IF BFlag = 1 AND St = 1
    PrinterOwn()
    PRINT #LogCh; "USER LEVEL "; SpecText; " = "; From; " BY "; NameText
    LogCheck()
  ENDIF
  OpenModem()
  IF St = 168
    PRINT #ModemCh; "INVALID USER DATABASE"
  ELIF NOT BFlag
    PRINT #ModemCh; "USER NOT FOUND"
  ELIF St <> 1
    PRINT #ModemCh; "ERROR "; St; " UPDATING USERS"
  ELSE
    PRINT #ModemCh; SpecText; " IS NOW LEVEL "; From
  ENDIF
ENDFUNC
