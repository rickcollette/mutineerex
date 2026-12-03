' ====================================================================
' User accounts (new in this version)
' ====================================================================
' USERS.DAT version 2 has a signature followed by eleven lines per account:
' full name, handle, city/state, password, level, last-login date/time, and
' four fixed-width activity counters. Handle is the public/login identity.
' The pre-release format has no legacy compatibility path.
' The sysop can edit it on a PC with tools/atascii.py.

' True if S$ and Name$ are the same name, ignoring upper/lower case
FUNC SameName()
  Q2 = LEN(Name$)
  IF LEN(S$) <> Q2 THEN RETURN 0
  Q5 = ADR(S$)
  Q6 = ADR(Name$)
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
    INPUT #FileCh, T$
    IF ERR() <> 1 THEN RETURN 0
  NEXT Q1
  RETURN 1
ENDFUNC

' Looks for handle Name$ in USERS.DAT. When found, returns 1 and sets the
' canonical handle, city/state, password, access level and record number.
FUNC FindUser()
  LOCAL Found
  Dir = 0
  CloseModem()
  CLOSE #FileCh
  OPEN #FileCh, 4, 0, UserFile$
  IF ERR() = 1
    INPUT #FileCh, S$
    IF ERR() = 1 AND S$ = "MUTINREX USERS 2"
      DO
        INPUT #FileCh, From$
        IF ERR() <> 1 OR From$ = "*" THEN EXIT
        INPUT #FileCh, S$
        IF ERR() <> 1 THEN EXIT
        INC Dir
        Found = SameName()
        IF Found THEN Spec$ = S$
        INPUT #FileCh, T$
        IF Found THEN Addr$ = T$[1, 20]
        INPUT #FileCh, L$
        IF Found THEN UserPass$ = L$[1, 12]
        INPUT #FileCh, Q1
        IF Found THEN UserLevel = Q1
        IF NOT SkipUserLines(6) THEN EXIT
        IF Found AND UserLevel >= 0 AND UserLevel <= 9
          Name$ = Spec$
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

' Reads a case-preserving password of up to 12 characters into L$, showing "*".
FUNC GetPassword()
  LOCAL C, N
  L$ = ""
  NoEcho = 1
  DO
    C = GetChr()
    IF Lost
      L$ = ""
      EXIT
    ENDIF
    N = LEN(L$)
    IF C = 155
      PRINT #ModemCh,
      EXIT
    ELIF C = ControlChar(1) OR C = ControlChar(2) OR (C = 127 AND NOT AMode)
      IF N > 0
        PRINT #ModemCh; CHR$(ControlChar(1)); " "; CHR$(ControlChar(1));
        L$ = L$[1, N - 1]
      ENDIF
    ELIF C > 32 AND C < 127 AND N < 12
      L$ =+ CHR$(C)
      PUT #ModemCh, 42
    ELSE
      PUT #ModemCh, ControlChar(0)
    ENDIF
  LOOP
  NoEcho = 0
ENDFUNC

' True when L$ is safe to show to other callers and on the console:
' characters 32-124 only (ATASCII 125-127 clear the screen, delete and
' tab) and no space at either end.  Names and cities are shown to others,
' so they must not carry escape sequences or screen controls, or pass for
' another user's name.
FUNC PlainLine()
  Q2 = LEN(L$)
  Q5 = ADR(L$)
  IF PEEK(Q5 + 1) = 32 OR PEEK(Q5 + Q2) = 32 THEN RETURN 0
  FOR Q1 = 1 TO Q2
    Q3 = PEEK(Q5 + Q1)
    IF Q3 < 32 OR Q3 > 124 THEN RETURN 0
  NEXT Q1
  RETURN 1
ENDFUNC

' Convert the current MM/DD/YYYY clock string to USERS.DAT's YYYY-MM-DD.
FUNC UserIsoDate()
  MDate$ = NowDate$[7, 4]
  MDate$ =+ "-" : MDate$ =+ NowDate$[1, 2]
  MDate$ =+ "-" : MDate$ =+ NowDate$[4, 2]
ENDFUNC

' Update the fixed-width login stamp in a version-2 record.
FUNC UpdateUserLogin()
  LOCAL Code, Found
  GetTime()
  UserIsoDate()
  CloseModem()
  CLOSE #FileCh
  OPEN #FileCh, 12, 0, UserFile$
  Code = ERR()
  IF Code = 1
    INPUT #FileCh, S$
    IF S$ = "MUTINREX USERS 2"
      DO
        INPUT #FileCh, S$
        IF ERR() <> 1 OR S$ = "*" THEN EXIT
        INPUT #FileCh, S$
        Found = SameName()
        IF NOT SkipUserLines(3) THEN EXIT
        NOTE #FileCh, NoteSect, NoteByte
        INPUT #FileCh, T$
        INPUT #FileCh, T$
        IF Found
          POINT #FileCh, NoteSect, NoteByte
          PRINT #FileCh; MDate$
          PRINT #FileCh; NowTime$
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

' Registers handle Name$ as a new version-2 user. Returns 1 when done.
FUNC Register()
  Il = 30
  DO
    PRINT #ModemCh; "First and Last Name >";
    GLine()
    IF Lost THEN RETURN 0
    IF LEN(L$) >= 3 AND PlainLine() THEN EXIT
  LOOP
  From$ = L$
  Il = 20
  DO
    PRINT #ModemCh; "From City,State >";
    GLine()
    IF Lost THEN RETURN 0
    IF LEN(L$) >= 3 AND PlainLine() THEN EXIT
  LOOP
  Addr$ = L$
  PRINT #ModemCh; "Name: "; From$
  PRINT #ModemCh; "Handle: "; Name$
  PRINT #ModemCh; "Calling from "; Addr$
  PRINT #ModemCh; "CORRECT";
  IF NOT YesNo() THEN RETURN 0
  DO
    PRINT #ModemCh; "Choose a 4-12 character password >";
    GetPassword()
    IF Lost THEN RETURN 0
    IF LEN(L$) >= 4 AND LEN(L$) <= 12
      UserPass$ = L$
      PRINT #ModemCh; "Type it again >";
      GetPassword()
      IF L$ = UserPass$ THEN EXIT
      PRINT #ModemCh; "The passwords are different."
    ELSE
      PRINT #ModemCh; "The password must have 4-12 characters."
    ENDIF
    IF Lost THEN RETURN 0
  LOOP
  CloseModem()
  CLOSE #FileCh
  ' Find the end marker in the fixed version-2 user base.
  OPEN #FileCh, 12, 0, UserFile$
  IF ERR() = 170
    CLOSE #FileCh
    OPEN #FileCh, 8, 0, UserFile$
    PRINT #FileCh; "MUTINREX USERS 2"
    PRINT #FileCh; "*"
    CLOSE #FileCh
    OPEN #FileCh, 12, 0, UserFile$
  ENDIF
  INPUT #FileCh, S$
  IF S$ <> "MUTINREX USERS 2"
    CLOSE #FileCh
    OpenModem()
    PRINT #ModemCh; "INVALID USER DATABASE."
    RETURN 0
  ENDIF
  Dir = 0
  DO
    NOTE #FileCh, NoteSect, NoteByte
    INPUT #FileCh, S$
    St = ERR()
    IF St <> 1 OR S$ = "*" THEN EXIT
    IF NOT SkipUserLines(10) THEN St = ERR() : EXIT
    INC Dir
  LOOP
  ' The first account is the sysop only when made at the BBS keyboard
  BFlag = 0
  IF Dir = 0 AND LocalMode THEN BFlag = 1
  POINT #FileCh, NoteSect, NoteByte
  PRINT #FileCh; From$
  PRINT #FileCh; Name$
  PRINT #FileCh; Addr$
  UserLevel = 1
  IF BFlag OR NameIsSysop() THEN UserLevel = 9
  PRINT #FileCh; UserPass$
  PRINT #FileCh; UserLevel
  GetTime()
  UserIsoDate()
  PRINT #FileCh; MDate$
  PRINT #FileCh; NowTime$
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
  PRINT #LogCh; "NEW USER "; Name$; " FROM "; Addr$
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

' True when Name$ is the sysop account (SysopName$ of the settings)
FUNC NameIsSysop()
  S$ = SysopName$
  RETURN SameName()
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
      PRINT #ModemCh; "Enter your Handle >";
      GLine()
      IF Lost THEN RETURN 0
      IF LEN(L$) >= 3 AND PlainLine() THEN EXIT
    LOOP
    Name$ = L$
    IF FindUser()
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
        IF L$ = UserPass$
          Q1 = UpdateUserLogin()
          PRINT #ModemCh; "Welcome back, "; Name$; " from "; Addr$
          PRINT #ModemCh; "Access level "; UserLevel
          RETURN 1
        ENDIF
        PRINT #ModemCh; "WRONG PASSWORD"; CHR$(ControlChar(0))
      NEXT Tries
      CloseModem()
      GetTime()
      PRINT #LogCh; "BAD PASSWORD FOR "; Name$; " AT "; NowTime$
      LogCheck()
      OpenModem()
      PRINT #ModemCh; "Sorry, please call again."
      RETURN 0
    ENDIF
    PRINT #ModemCh; Name$; " is not a user of this BBS."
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
    IF Lost THEN RETURN 0
  LOOP
ENDFUNC

