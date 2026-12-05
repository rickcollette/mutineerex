' ====================================================================
' User accounts (new in this version)
' ====================================================================
' USERS.DAT version 2 has a signature followed by eleven lines per account:
' full name, handle, city/state, password, level, last-login date/time, and
' four fixed-width activity counters. Handle is the public/login identity.
' The pre-release format has no legacy compatibility path.
' The sysop can edit it on a PC with tools/atascii.py.

' True if ScratchText and NameText are the same name, ignoring upper/lower case
FUNC SameName()
  Q2 = LEN(NameText)
  IF LEN(ScratchText) <> Q2 THEN RETURN 0
  Q5 = ADR(ScratchText)
  Q6 = ADR(NameText)
  FOR Q1 = 1 TO Q2
    Q3 = PEEK(Q5 + Q1)
    Q4 = PEEK(Q6 + Q1)
    IF Q3 >= 97 AND Q3 <= 122 THEN Q3 = Q3 - 32
    IF Q4 >= 97 AND Q4 <= 122 THEN Q4 = Q4 - 32
    IF Q3 <> Q4 THEN RETURN 0
  NEXT Q1
  RETURN 1
ENDFUNC

' Consume N input lines from the open USERS.DAT stream.
FUNC SkipUserLines(N)
  FOR Q1 = 1 TO N
    INPUT #FileCh, TempText
    IF ERR() <> 1 THEN RETURN 0
  NEXT Q1
  RETURN 1
ENDFUNC

' Looks for handle NameText in USERS.DAT. When found, returns 1 and sets the
' canonical handle, city/state, password, access level and record number.
FUNC FindUser()
  LOCAL Found
  Dir = 0
  CLOSE #FileCh
  OPEN #FileCh, 4, 0, UserFile
  IF ERR() = 1
    INPUT #FileCh, ScratchText
    IF ERR() = 1 AND ScratchText = "MUTINREX USERS 2"
      DO
        INPUT #FileCh, FromName
        IF ERR() <> 1 OR FromName = "*" THEN EXIT
        INPUT #FileCh, ScratchText
        IF ERR() <> 1 THEN EXIT
        INC Dir
        Found = SameName()
        IF Found THEN SpecText = ScratchText
        INPUT #FileCh, TempText
        IF Found THEN AddressText = TempText[1, 20]
        INPUT #FileCh, LineText
        IF Found THEN UserPassword = LineText[1, 12]
        INPUT #FileCh, Q1
        IF Found THEN UserLevel = Q1
        IF NOT SkipUserLines(6) THEN EXIT
        IF Found AND UserLevel >= 0 AND UserLevel <= 9
          NameText = SpecText
          IF NameIsSysop() THEN UserLevel = 9
          EXIT
        ENDIF
        Found = 0
      LOOP
    ENDIF
  ENDIF
  CLOSE #FileCh
  OpenModem()
  RETURN Found
ENDFUNC

' Reads a case-preserving password of up to 12 characters into LineText, showing "*".
FUNC GetPassword()
  LOCAL C, N
  LineText = ""
  NoEcho = 1
  DO
    C = GetChr()
    IF Lost
      LineText = ""
      EXIT
    ENDIF
    N = LEN(LineText)
    IF C = 155
      PRINT #ModemCh,
      EXIT
    ELIF C = ControlChar(1) OR C = ControlChar(2) OR (C = 127 AND NOT AMode)
      IF N > 0
        PRINT #ModemCh; CHR$(ControlChar(1)); " "; CHR$(ControlChar(1));
        LineText = LineText[1, N - 1]
      ENDIF
    ELIF C > 32 AND C < 127 AND N < 12
      LineText =+ CHR$(C)
      PUT #ModemCh, 42
    ELSE
      PUT #ModemCh, ControlChar(0)
    ENDIF
  LOOP
  NoEcho = 0
ENDFUNC

' True when LineText is safe to show to other callers and on the console:
' characters 32-124 only (ATASCII 125-127 clear the screen, delete and
' tab) and no space at either end.  Names and cities are shown to others,
' so they must not carry escape sequences or screen controls, or pass for
' another user's name.
FUNC PlainLine()
  Q2 = LEN(LineText)
  Q5 = ADR(LineText)
  IF PEEK(Q5 + 1) = 32 OR PEEK(Q5 + Q2) = 32 THEN RETURN 0
  FOR Q1 = 1 TO Q2
    Q3 = PEEK(Q5 + Q1)
    IF Q3 < 32 OR Q3 > 124 THEN RETURN 0
  NEXT Q1
  RETURN 1
ENDFUNC

' Convert the current MM/DD/YYYY clock string to USERS.DAT's YYYY-MM-DD.
FUNC UserIsoDate()
  MessageDate = NowDate[7, 4]
  MessageDate =+ "-" : MessageDate =+ NowDate[1, 2]
  MessageDate =+ "-" : MessageDate =+ NowDate[4, 2]
ENDFUNC

' Update the fixed-width login stamp in a version-2 record.
FUNC UpdateUserLogin()
  LOCAL Code, Found
  GetTime()
  UserIsoDate()
  CLOSE #FileCh
  OPEN #FileCh, 12, 0, UserFile
  Code = ERR()
  IF Code = 1
    INPUT #FileCh, ScratchText
    IF ScratchText = "MUTINREX USERS 2"
      DO
        INPUT #FileCh, ScratchText
        IF ERR() <> 1 OR ScratchText = "*" THEN EXIT
        INPUT #FileCh, ScratchText
        Found = SameName()
        IF NOT SkipUserLines(3) THEN EXIT
        NOTE #FileCh, NoteSect, NoteByte
        INPUT #FileCh, TempText
        INPUT #FileCh, TempText
        IF Found
          POINT #FileCh, NoteSect, NoteByte
          PRINT #FileCh; MessageDate
          PRINT #FileCh; NowTime
          Code = ERR()
          EXIT
        ENDIF
        IF NOT SkipUserLines(4) THEN EXIT
      LOOP
    ENDIF
  ENDIF
  CLOSE #FileCh
  OpenModem()
  RETURN Code
ENDFUNC

' Registers handle NameText as a new version-2 user. Returns 1 when done.
FUNC Register()
  Il = 30
  DO
    PRINT #ModemCh; "First and Last Name >";
    GLine()
    IF Lost THEN RETURN 0
    IF LEN(LineText) >= 3 AND PlainLine() THEN EXIT
  LOOP
  FromName = LineText
  Il = 20
  DO
    PRINT #ModemCh; "From City,State >";
    GLine()
    IF Lost THEN RETURN 0
    IF LEN(LineText) >= 3 AND PlainLine() THEN EXIT
  LOOP
  AddressText = LineText
  PRINT #ModemCh; "Name: "; FromName
  PRINT #ModemCh; "Handle: "; NameText
  PRINT #ModemCh; "Calling from "; AddressText
  PRINT #ModemCh; "CORRECT";
  IF NOT YesNo() THEN RETURN 0
  DO
    PRINT #ModemCh; "Choose a 4-12 character password >";
    GetPassword()
    IF Lost THEN RETURN 0
    IF LEN(LineText) >= 4 AND LEN(LineText) <= 12
      UserPassword = LineText
      PRINT #ModemCh; "Type it again >";
      GetPassword()
      IF LineText = UserPassword THEN EXIT
      PRINT #ModemCh; "The passwords are different."
    ELSE
      PRINT #ModemCh; "The password must have 4-12 characters."
    ENDIF
    IF Lost THEN RETURN 0
  LOOP
  CLOSE #FileCh
  ' Find the end marker in the fixed version-2 user base.
  OPEN #FileCh, 12, 0, UserFile
  IF ERR() = 170
    CLOSE #FileCh
    OPEN #FileCh, 8, 0, UserFile
    PRINT #FileCh; "MUTINREX USERS 2"
    PRINT #FileCh; "*"
    CLOSE #FileCh
    OPEN #FileCh, 12, 0, UserFile
  ENDIF
  INPUT #FileCh, ScratchText
  IF ScratchText <> "MUTINREX USERS 2"
    CLOSE #FileCh
    OpenModem()
    PRINT #ModemCh; "INVALID USER DATABASE."
    RETURN 0
  ENDIF
  Dir = 0
  DO
    NOTE #FileCh, NoteSect, NoteByte
    INPUT #FileCh, ScratchText
    St = ERR()
    IF St <> 1 OR ScratchText = "*" THEN EXIT
    IF NOT SkipUserLines(10) THEN St = ERR() : EXIT
    INC Dir
  LOOP
  ' The first account is the sysop only when made at the BBS keyboard
  BFlag = 0
  IF Dir = 0 AND LocalMode THEN BFlag = 1
  POINT #FileCh, NoteSect, NoteByte
  PRINT #FileCh; FromName
  PRINT #FileCh; NameText
  PRINT #FileCh; AddressText
  UserLevel = 1
  IF BFlag OR NameIsSysop() THEN UserLevel = 9
  PRINT #FileCh; UserPassword
  PRINT #FileCh; UserLevel
  GetTime()
  UserIsoDate()
  PRINT #FileCh; MessageDate
  PRINT #FileCh; NowTime
  PRINT #FileCh; "0000000000"
  PRINT #FileCh; "0000000000"
  PRINT #FileCh; "0000000000"
  PRINT #FileCh; "0000000000"
  PRINT #FileCh; "*"
  St = ERR()
  CLOSE #FileCh
  IF St <> 1
    OpenModem()
    PRINT #ModemCh; "SYSTEM ERROR - YOU ARE NOT REGISTERED."
    RETURN 0
  ENDIF
  PrinterOwn()
  PRINT #LogCh; "NEW USER "; NameText; " FROM "; AddressText
  LogCheck()
  OpenModem()
  IF UserLevel = 1
    PRINT #ModemCh; "Registered at access level 1."
    PRINT #ModemCh; "The sysop must approve higher access."
  ELSE
    PRINT #ModemCh; "You are registered. Remember your password!"
  ENDIF
  RETURN 1
ENDFUNC

' True when NameText is the sysop account (SysopName$ of the settings)
FUNC NameIsSysop()
  ScratchText = SysopName$
  RETURN SameName()
ENDFUNC

' After NEW at the handle prompt: asks for a handle until one is free.
' Returns 1 with NameText set, 0 when the line is lost.
FUNC NewHandle()
  Il = 20
  DO
    PRINT #ModemCh; "Choose a handle >";
    GLine()
    IF Lost THEN RETURN 0
    IF LEN(LineText) >= 3 AND PlainLine()
      NameText = LineText
      ScratchText = "NEW"
      IF SameName()
        PRINT #ModemCh; "Pick a handle other than NEW."
      ELIF NameIsSysop() AND NOT LocalMode
        PRINT #ModemCh; "That name is reserved."
      ELIF FindUser()
        PRINT #ModemCh; "That handle is taken."
      ELSE
        RETURN 1
      ENDIF
    ENDIF
  LOOP
ENDFUNC

' Asks the handle and password, or registers a new user.
' Sets UserLevel from 1 through 9.
' Returns 0 = failed, 1 = known user, 2 = new user
FUNC UserLogin()
  LOCAL Tries
  UserLevel = 1
  DO
    Il = 20
    DO
      PRINT #ModemCh,
      PRINT #ModemCh; "Enter your handle"
      PRINT #ModemCh; "Or NEW to register >";
      GLine()
      IF Lost THEN RETURN 0
      IF LEN(LineText) >= 3 AND PlainLine() THEN EXIT
    LOOP
    NameText = LineText
    ScratchText = "NEW"
    IF SameName()
      ' NEW: choose a handle that is free, then register.
      IF NewHandle()
        IF Register()
          UserNumber = Dir + 1
          RETURN 2
        ENDIF
      ENDIF
    ELIF FindUser()
      UserNumber = Dir
      IF UserLevel = 0
        PRINT #ModemCh; "THIS ACCOUNT IS DISABLED."
        PRINT #ModemCh; "CONTACT THE SYSOP."
        RETURN 0
      ENDIF
      FOR Tries = 1 TO 3
        PRINT #ModemCh; "Password >";
        GetPassword()
        IF Lost THEN RETURN 0
        IF LineText = UserPassword
          Q1 = UpdateUserLogin()
          PRINT #ModemCh; "Welcome back, "; NameText; " from "; AddressText
          PRINT #ModemCh; "Access level "; UserLevel
          RETURN 1
        ENDIF
        PRINT #ModemCh; "WRONG PASSWORD"; CHR$(ControlChar(0))
      NEXT Tries
      GetTime()
      PrinterOwn()
      PRINT #LogCh; "BAD PASSWORD FOR "; NameText; " AT "; NowTime
      LogCheck()
      OpenModem()
      PRINT #ModemCh; "Sorry, please call again."
      RETURN 0
    ELSE
      PRINT #ModemCh; NameText; " is not a user of this BBS."
      ' The sysop account can only be made at the BBS keyboard
      IF NameIsSysop() AND NOT LocalMode
        PRINT #ModemCh; "That name is reserved."
      ELSE
        PRINT #ModemCh; "Register as a new user";
        IF YesNo()
          IF Register()
            UserNumber = Dir + 1
            RETURN 2
          ENDIF
        ENDIF
      ENDIF
    ENDIF
    IF Lost THEN RETURN 0
  LOOP
ENDFUNC

