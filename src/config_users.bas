' ====================================================================
' Offline version-2 user editor. Level 0 is disabled/banned.
' ====================================================================

FUNC UserEditor()
  DO
    CLS
    PRINT "         USER EDITOR"
    PRINT "         -----------"
    PRINT " L LIST USERS"
    PRINT " N NEW USER"
    PRINT " E EDIT USER"
    PRINT " A APPROVE USER (LEVEL 1)"
    PRINT " B BAN USER (LEVEL 0)"
    PRINT " R REMOVE USER"
    PRINT " X BACK"
    PRINT
    INPUT "CHOICE >"; In$
    UpperString(In$)
    IF In$ = "L"
      ListConfigUsers()
    ELIF In$ = "N"
      AddConfigUser()
    ELIF In$ = "E"
      EditConfigUser()
    ELIF In$ = "A"
      SetConfigUserAccess(1)
    ELIF In$ = "B"
      SetConfigUserAccess(0)
    ELIF In$ = "R"
      RemoveConfigUser()
    ELIF In$ = "X"
      RETURN
    ENDIF
  LOOP
ENDFUNC

' Read one eleven-line record from #1 after its full-name line has been read.
FUNC ReadConfigUserRecord()
  FullName$ = S$[1, 30]
  INPUT #1, Name$
  INPUT #1, City$
  INPUT #1, Pass$
  INPUT #1, UserLevel
  INPUT #1, LastDate$
  INPUT #1, LastTime$
  INPUT #1, Uploads
  INPUT #1, Downloads
  INPUT #1, MessagesSent
  INPUT #1, MessagesReceived
  RETURN ERR() = 1
ENDFUNC

FUNC FormatConfigCount(Value)
  LOCAL N
  S$ = "0000000000"
  T$ = STR$(Value)
  N = LEN(T$) : IF N > 10 THEN N = 10
  MOVE ADR(T$) + LEN(T$) - N + 1, ADR(S$) + 11 - N, N
  T$ = S$
ENDFUNC

FUNC WriteConfigUserRecord()
  PRINT #2; FullName$
  PRINT #2; Name$
  PRINT #2; City$
  PRINT #2; Pass$
  PRINT #2; UserLevel
  PRINT #2; LastDate$
  PRINT #2; LastTime$
  FormatConfigCount(Uploads) : PRINT #2; T$
  FormatConfigCount(Downloads) : PRINT #2; T$
  FormatConfigCount(MessagesSent) : PRINT #2; T$
  FormatConfigCount(MessagesReceived) : PRINT #2; T$
  RETURN ERR()
ENDFUNC

FUNC OpenConfigUsers()
  F$ = DataDrive$ : F$ =+ "USERS.DAT"
  CLOSE #1
  OPEN #1, 4, 0, F$
  IF ERR() <> 1 THEN RETURN 0
  INPUT #1, S$
  IF ERR() <> 1 OR S$ <> "MUTINREX USERS 2"
    CLOSE #1
    Status = 168
    RETURN 0
  ENDIF
  RETURN 1
ENDFUNC

FUNC ConfigUserExists(CONST CheckName AS STRING)
  IF NOT OpenConfigUsers() THEN RETURN 0
  DO
    INPUT #1, S$
    IF ERR() <> 1 OR S$ = "*" THEN EXIT
    INPUT #1, T$
    IF SameText(T$, CheckName) THEN CLOSE #1 : RETURN 1
    FOR Value = 1 TO 9 : INPUT #1, S$ : NEXT Value
  LOOP
  CLOSE #1
  RETURN 0
ENDFUNC

' Loads Target$ into the editor fields. Value is the one-based record.
FUNC FindConfigUser()
  Found = 0 : Value = 0
  IF NOT OpenConfigUsers() THEN RETURN
  DO
    INPUT #1, S$
    IF ERR() <> 1 OR S$ = "*" THEN EXIT
    INC Value
    IF NOT ReadConfigUserRecord() THEN EXIT
    IF SameText(Name$, Target$) THEN Found = 1 : EXIT
  LOOP
  CLOSE #1
ENDFUNC

FUNC CountConfigUsers()
  Count = 0
  IF NOT OpenConfigUsers() THEN RETURN
  DO
    INPUT #1, S$
    IF ERR() <> 1 OR S$ = "*" THEN EXIT
    FOR Value = 1 TO 10 : INPUT #1, S$ : NEXT Value
    INC Count
  LOOP
  CLOSE #1
ENDFUNC

FUNC ListConfigUsers()
  CLS
  PRINT "LV HANDLE / NAME / CITY"
  PRINT "-- -------------------------------------"
  IF NOT OpenConfigUsers() THEN PRINT "INVALID USER DATABASE" : PauseForKey() : RETURN
  Count = 0
  DO
    INPUT #1, S$
    IF ERR() <> 1 OR S$ = "*" THEN EXIT
    IF NOT ReadConfigUserRecord() THEN EXIT
    IF UserLevel = 0 THEN PRINT "B  "; Name$ ELSE PRINT UserLevel; "  "; Name$
    PRINT "   "; FullName$
    PRINT "   "; City$; "  "; LastDate$
    INC Count
  LOOP
  CLOSE #1
  IF Count = 0 THEN PRINT "NO USERS"
  PauseForKey()
ENDFUNC

FUNC AskUserFields()
  DO
    PRINT "FIRST AND LAST NAME (3-30) >";
    INPUT ; FullName$
  LOOP UNTIL LEN(FullName$) >= 3 AND LEN(FullName$) <= 30
  DO
    PRINT "HANDLE (3-20) >";
    INPUT ; Name$
  LOOP UNTIL LEN(Name$) >= 3 AND LEN(Name$) <= 20
  DO
    PRINT "CITY/STATE (3-20) >";
    INPUT ; City$
  LOOP UNTIL LEN(City$) >= 3 AND LEN(City$) <= 20
  DO
    PRINT "PASSWORD (4-12, CASE SENSITIVE) >";
    INPUT ; Pass$
  LOOP UNTIL LEN(Pass$) >= 4 AND LEN(Pass$) <= 12
  UserLevel = AskNumber(1, 0, 9)
ENDFUNC

FUNC AddConfigUser()
  CLS
  AskUserFields()
  IF ConfigUserExists(Name$)
    PRINT "HANDLE ALREADY EXISTS" : PauseForKey() : RETURN
  ENDIF
  CountConfigUsers()
  IF Count = 0 OR SameText(Name$, SysopName$) THEN UserLevel = 9
  F$ = DataDrive$ : F$ =+ "USERS.DAT"
  CLOSE #1
  OPEN #1, 12, 0, F$
  Status = ERR()
  IF Status = 1
    INPUT #1, S$
    IF S$ <> "MUTINREX USERS 2" THEN Status = 168
  ENDIF
  IF Status = 1
    DO
      NOTE #1, CSect, CByte
      INPUT #1, S$
      Status = ERR()
      IF Status <> 1 OR S$ = "*" THEN EXIT
      FOR Value = 1 TO 10 : INPUT #1, S$ : NEXT Value
    LOOP
  ENDIF
  IF Status = 1
    POINT #1, CSect, CByte
    PRINT #1; FullName$
    PRINT #1; Name$
    PRINT #1; City$
    PRINT #1; Pass$
    PRINT #1; UserLevel
    PRINT #1; "0000-00-00"
    PRINT #1; "00:00:00"
    PRINT #1; "0000000000"
    PRINT #1; "0000000000"
    PRINT #1; "0000000000"
    PRINT #1; "0000000000"
    PRINT #1; "*"
    Status = ERR()
  ENDIF
  CLOSE #1
  IF Status = 1 THEN PRINT "USER CREATED AT LEVEL "; UserLevel ELSE ShowError()
  PauseForKey()
ENDFUNC

' Copy USERS.TMP over USERS.DAT in update mode, retaining INIT's allocation.
FUNC InstallUsersTemp()
  CLOSE #1
  OPEN #1, 4, 0, BaseDesc$
  Status = ERR()
  IF Status <> 1 THEN RETURN
  CLOSE #2
  OPEN #2, 12, 0, F$
  Status = ERR()
  IF Status <> 1 THEN CLOSE #1 : RETURN
  DO
    INPUT #1, T$
    Status = ERR()
    IF Status <> 1 THEN EXIT
    PRINT #2; T$
    Status = ERR()
    IF Status <> 1 OR T$ = "*" THEN EXIT
  LOOP
  CLOSE #1 : CLOSE #2
  IF Status = 1 THEN XIO 33, #1, 0, 0, BaseDesc$
ENDFUNC

' Target$ identifies the old handle. DeleteFlag skips its record.
FUNC RewriteConfigUser(DeleteFlag)
  F$ = DataDrive$ : F$ =+ "USERS.DAT"
  BaseDesc$ = DataDrive$ : BaseDesc$ =+ "USERS.TMP"
  XIO 33, #2, 0, 0, BaseDesc$
  CLOSE #2 : OPEN #2, 8, 0, BaseDesc$
  Status = ERR()
  IF Status <> 1 THEN RETURN
  IF NOT OpenConfigUsers() THEN CLOSE #2 : RETURN
  Status = 1
  PRINT #2; "MUTINREX USERS 2"
  Found = 0
  DO
    INPUT #1, S$
    IF ERR() <> 1 OR S$ = "*" THEN EXIT
    IF NOT ReadConfigUserRecord() THEN Status = ERR() : EXIT
    IF SameText(Name$, Target$)
      Found = 1
      IF NOT DeleteFlag
        FullName$ = NewFullName$
        Name$ = NewName$
        City$ = NewCity$
        Pass$ = NewPass$
        UserLevel = NewLevel
        Status = WriteConfigUserRecord()
      ENDIF
    ELSE
      Status = WriteConfigUserRecord()
    ENDIF
    IF Status <> 1 THEN EXIT
  LOOP
  CLOSE #1
  IF Status = 136 THEN Status = 1
  IF Status = 1 AND Found THEN PRINT #2; "*" : Status = ERR()
  CLOSE #2
  IF Status <> 1 OR NOT Found
    XIO 33, #1, 0, 0, BaseDesc$
    RETURN
  ENDIF
  InstallUsersTemp()
ENDFUNC

FUNC RememberConfigReplacement()
  NewFullName$ = FullName$
  NewName$ = Name$
  NewCity$ = City$
  NewPass$ = Pass$
  NewLevel = UserLevel
ENDFUNC

FUNC EditConfigUser()
  CLS
  PRINT "HANDLE >"; : INPUT ; Target$
  IF Target$ = "" THEN RETURN
  FindConfigUser()
  IF NOT Found THEN PRINT "USER NOT FOUND" : PauseForKey() : RETURN
  OldName$ = Name$
  PRINT "NAME: "; FullName$
  PRINT "NEW NAME, RETURN=KEEP >"; : INPUT ; In$
  IF In$ <> "" THEN FullName$ = In$[1, 30]
  IF LEN(FullName$) < 3 THEN PRINT "BAD NAME" : PauseForKey() : RETURN
  PRINT "HANDLE: "; Name$
  PRINT "NEW HANDLE, RETURN=KEEP >"; : INPUT ; In$
  IF In$ <> "" THEN Name$ = In$[1, 20]
  IF LEN(Name$) < 3 THEN PRINT "BAD HANDLE" : PauseForKey() : RETURN
  IF NOT SameText(Name$, OldName$) AND ConfigUserExists(Name$)
    PRINT "THAT HANDLE ALREADY EXISTS" : PauseForKey() : RETURN
  ENDIF
  PRINT "CITY: "; City$
  PRINT "NEW CITY, RETURN=KEEP >"; : INPUT ; In$
  IF In$ <> "" THEN City$ = In$[1, 20]
  PRINT "PASSWORD: "; Pass$
  PRINT "NEW 4-12 CHAR PASSWORD, RETURN=KEEP >"; : INPUT ; In$
  IF In$ <> ""
    IF LEN(In$) < 4 OR LEN(In$) > 12 THEN PRINT "BAD PASSWORD" : PauseForKey() : RETURN
    Pass$ = In$
  ENDIF
  UserLevel = AskNumber(UserLevel, 0, 9)
  IF SameText(OldName$, SysopName$) OR SameText(Name$, SysopName$) THEN UserLevel = 9
  RememberConfigReplacement()
  Target$ = OldName$
  RewriteConfigUser(0)
  IF Status = 1 THEN PRINT "USER UPDATED" ELSE ShowError()
  PauseForKey()
ENDFUNC

FUNC SetConfigUserAccess(Level)
  CLS
  PRINT "HANDLE >"; : INPUT ; Target$
  IF Target$ = "" THEN RETURN
  FindConfigUser()
  IF NOT Found THEN PRINT "USER NOT FOUND" : PauseForKey() : RETURN
  IF Level = 0 AND SameText(Name$, SysopName$)
    PRINT "THE SYSOP CANNOT BE BANNED" : PauseForKey() : RETURN
  ENDIF
  UserLevel = Level
  IF SameText(Name$, SysopName$) THEN UserLevel = 9
  RememberConfigReplacement()
  Target$ = Name$
  RewriteConfigUser(0)
  IF Status = 1
    IF UserLevel = 0 THEN PRINT "USER BANNED" ELSE PRINT "USER APPROVED AT LEVEL "; UserLevel
  ELSE
    ShowError()
  ENDIF
  PauseForKey()
ENDFUNC

FUNC RemoveConfigUser()
  CLS
  PRINT "HANDLE >"; : INPUT ; Target$
  IF Target$ = "" THEN RETURN
  FindConfigUser()
  IF NOT Found THEN PRINT "USER NOT FOUND" : PauseForKey() : RETURN
  IF SameText(Name$, SysopName$)
    PRINT "THE SYSOP CANNOT BE REMOVED" : PauseForKey() : RETURN
  ENDIF
  PRINT "REMOVE "; Name$; " (Y/N) >";
  IF NOT AskYes() THEN RETURN
  Target$ = Name$
  RewriteConfigUser(1)
  IF Status = 1 THEN PRINT "USER REMOVED" ELSE ShowError()
  PauseForKey()
ENDFUNC
