' WFCLOAD - prepare the fixed WFC snapshot before the modem wait loop starts.
INCLUDE "settings.bas"

DIM View(959) BYTE, Chunk(124) BYTE, LastCaller(24) BYTE
DIM FileCh, CfgStatus, Q1, Q2, Q3, Q4, Users, Calls, Bases, FileAreas
DIM Messages, MessageOk, SystemOk, AreaOk, LastOk, JobOk, RemmsSession
DIM F$, D$, CfgFile$, CfgTag$
DIM ScratchText AS STRING(120)
DIM TempText AS STRING(120)
DIM FileName AS STRING(64)

FileCh = 1
InitSettings()
CfgStatus = LoadSettings()
IF CfgStatus = 1 AND StartOption(2)
  CfgFile$ = "DO:BBS.CFG"
  Q1 = LoadSettings()
  IF Q1 <> 1
    CfgFile$ = "D1:BBS.CFG"
    CfgStatus = LoadSettings()
  ENDIF
ENDIF

ReadPreviousCaller()
FileName = TextDrive$ : FileName =+ "WFC.SCR"
Q1 = ResolveCachePath()
IF LoadTemplate()
  CollectSystem()
  CollectUsers()
  CollectAreas()
  CollectJob()
  CollectLastCaller()
  PatchSnapshot()
  SaveSnapshot()
ENDIF

' Preparation is deliberately best-effort. A previous valid view or WFC's
' raw/minimal fallback remains usable when a database or output disk fails.
FileName = TextDrive$ : FileName =+ "wfc.com"
Q1 = ResolveCachePath()
RUN FileName
PRINT "CAN'T RUN "; FileName; ", ERROR "; ERR()
END

FUNC LoadTemplate()
  CLOSE #1 : OPEN #1, 4, 0, FileName
  Q1 = ERR()
  IF Q1 = 1
    BGET #1, ADR(View), 960
    Q1 = ERR()
    IF DPEEK($358) <> 960 THEN Q1 = 18
  ENDIF
  CLOSE #1
  RETURN Q1 = 1
ENDFUNC

FUNC HeaderOk()
  LOCAL K, C
  TempText = "MWFC"
  FOR K = 1 TO 4
    GET #1, C
    IF ERR() <> 1 OR C <> PEEK(ADR(TempText) + K) THEN RETURN 0
  NEXT K
  GET #1, C : IF ERR() <> 1 OR C <> 1 THEN RETURN 0
  GET #1, C : IF ERR() <> 1 OR C <> 192 THEN RETURN 0
  GET #1, C : IF ERR() <> 1 OR C <> 3 THEN RETURN 0
  GET #1, C : IF ERR() <> 1 OR C <> 0 THEN RETURN 0
  RETURN 1
ENDFUNC

FUNC ReadPreviousCaller()
  LOCAL K, C
  LastOk = 0
  F$ = DataDrive$ : F$ =+ "WFCVIEW.DAT"
  CLOSE #1 : OPEN #1, 4, 0, F$
  IF ERR() <> 1 THEN CLOSE #1 : RETURN
  IF NOT HeaderOk() THEN CLOSE #1 : RETURN
  FOR K = 0 TO 493
    GET #1, C
    IF ERR() <> 1 THEN CLOSE #1 : RETURN
  NEXT K
  LastOk = 1
  FOR K = 0 TO 24
    GET #1, C
    IF ERR() <> 1 THEN LastOk = 0 : EXIT
    LastCaller(K) = C
  NEXT K
  CLOSE #1
ENDFUNC

FUNC PutText(Offset, Width)
  LOCAL K, C, Inv
  FOR K = 0 TO Width - 1
    Inv = View(Offset + K) & 128
    C = 32
    IF K < LEN(TempText) THEN C = PEEK(ADR(TempText) + K + 1) & 127
    IF C >= 32 AND C < 96 THEN C = C - 32
    View(Offset + K) = C + Inv
  NEXT K
ENDFUNC

FUNC PutDashes(Offset, Width)
  TempText = "----------------------------------------"
  PutText(Offset, Width)
ENDFUNC

FUNC PutNumber(Offset, Width, Number, Valid)
  LOCAL K, Pad
  IF NOT Valid THEN PutDashes(Offset, Width) : RETURN
  IF Number < 0
    TempText = ""
    FOR K = 1 TO Width - 1 : TempText =+ "9" : NEXT K
    TempText =+ "+"
  ELSE
    TempText = STR$(Number)
    IF LEN(TempText) < Width
      Pad = Width - LEN(TempText)
      FOR K = LEN(TempText) TO 1 STEP -1
        POKE ADR(TempText) + K + Pad, PEEK(ADR(TempText) + K)
      NEXT K
      FOR K = 1 TO Pad : POKE ADR(TempText) + K, 48 : NEXT K
      POKE ADR(TempText), Width
    ENDIF
    IF LEN(TempText) > Width
      TempText = ""
      FOR K = 1 TO Width - 1 : TempText =+ "9" : NEXT K
      TempText =+ "+"
    ENDIF
  ENDIF
  PutText(Offset, Width)
ENDFUNC

FUNC CollectSystem()
  F$ = DataDrive$ : F$ =+ "SYSTEM.MET"
  CLOSE #1 : OPEN #1, 4, 0, F$
  SystemOk = ERR() = 1
  IF SystemOk
    INPUT #1, Q1 : INPUT #1, Q2 : INPUT #1, Calls
    Q1 = ERR()
    SystemOk = Q1 = 1 OR Q1 = 136
  ENDIF
  CLOSE #1
ENDFUNC

FUNC CollectUsers()
  LOCAL Code, Level
  Users = 0
  F$ = DataDrive$ : F$ =+ "USERS.DAT"
  CLOSE #1 : OPEN #1, 4, 0, F$
  IF ERR() <> 1 THEN CLOSE #1 : Users = -1 : RETURN
  INPUT #1, ScratchText : Code = ERR()
  IF Code <> 1 OR ScratchText <> "MUTINREX USERS 2" THEN CLOSE #1 : Users = -1 : RETURN
  DO
    INPUT #1, ScratchText : Code = ERR()
    IF Code <> 1 OR ScratchText = "*" THEN EXIT
    INPUT #1, TempText : INPUT #1, F$ : INPUT #1, F$ : INPUT #1, Level
    IF ERR() <> 1 THEN Code = ERR() : EXIT
    FOR Q1 = 1 TO 6 : INPUT #1, F$ : NEXT Q1
    IF LEN(ScratchText) >= 3 AND LEN(ScratchText) <= 30 AND LEN(TempText) >= 3 AND LEN(TempText) <= 20 AND Level >= 0 AND Level <= 9 THEN INC Users
  LOOP
  CLOSE #1
  IF Code <> 1 AND Code <> 136 THEN Users = -1
ENDFUNC

FUNC AddMessageMeta(CONST Path AS STRING, BaseId, Level)
  LOCAL Code, Count
  F$ = Path : F$ =+ "MESSAGE.M" : F$ =+ CHR$(65 + BaseId) : F$ =+ STR$(Level)
  CLOSE #2 : OPEN #2, 4, 0, F$
  Code = ERR()
  IF Code = 1
    INPUT #2, ScratchText : INPUT #2, ScratchText : INPUT #2, Q1 : INPUT #2, Q2
    INPUT #2, Count : Code = ERR()
    IF Code = 1 OR Code = 136
      IF Count < 0 OR Messages < 0 OR Messages + Count < Messages
        Messages = -1
      ELSE
        Messages = Messages + Count
      ENDIF
    ELSE
      MessageOk = 0
    ENDIF
  ELSE
    MessageOk = 0
  ENDIF
  CLOSE #2
ENDFUNC

FUNC CollectLegacyAreas()
  LOCAL Code, Id, Level
  FileAreas = 6 : Bases = 0 : AreaOk = 1
  F$ = MsgDrive$ : F$ =+ "MESSAGE.M??"
  CLOSE #3 : OPEN #3, 6, 0, F$
  IF ERR() <> 1 THEN CLOSE #3 : RETURN
  DO
    INPUT #3, ScratchText : Code = ERR()
    IF Code <> 1 OR INSTR(ScratchText, "FREE SECTORS") > 0 THEN EXIT
    IF LEN(ScratchText) >= 13
      Id = PEEK(ADR(ScratchText) + 12) - 65
      Level = PEEK(ADR(ScratchText) + 13) - 48
      IF PEEK(ADR(ScratchText) + 11) = 77 AND Id >= 0 AND Id <= 25 AND Level >= 1 AND Level <= 9
        INC Bases : AddMessageMeta(MsgDrive$, Id, Level)
      ENDIF
    ENDIF
  LOOP
  CLOSE #3
ENDFUNC

FUNC CollectAreas()
  LOCAL Code, Id, Level, FileSeen
  Bases = 0 : FileAreas = 0 : Messages = 0 : MessageOk = 1 : AreaOk = 0
  CLOSE #3 : OPEN #3, 4, 0, "D1:AREAS.CFG"
  IF ERR() <> 1 THEN CLOSE #3 : CollectLegacyAreas() : RETURN
  INPUT #3, ScratchText
  IF ScratchText <> "MUTINREX AREAS 1" THEN CLOSE #3 : CollectLegacyAreas() : RETURN
  AreaOk = 1
  DO
    INPUT #3, ScratchText : Code = ERR()
    IF Code <> 1 THEN EXIT
    IF LEN(ScratchText) >= 6 AND ScratchText[1, 2] = "F|" AND ScratchText[4, 1] = "|"
      Id = PEEK(ADR(ScratchText) + 3) - 48
      IF Id >= 0 AND Id <= 5 THEN INC FileAreas
    ELIF LEN(ScratchText) >= 8 AND ScratchText[1, 2] = "M|" AND ScratchText[4, 1] = "|" AND ScratchText[6, 1] = "|"
      Id = PEEK(ADR(ScratchText) + 3) - 65
      Level = PEEK(ADR(ScratchText) + 5) - 48
      IF Id >= 0 AND Id <= 25 AND Level >= 1 AND Level <= 9
        INC Bases : TempText = ScratchText[7] : AddMessageMeta(TempText, Id, Level)
      ENDIF
    ELSE
      AreaOk = 0
    ENDIF
  LOOP
  CLOSE #3
  IF Code <> 136 THEN AreaOk = 0
  IF FileAreas <> 6 THEN AreaOk = 0
ENDFUNC

FUNC CollectJob()
  Q3 = 0 : Q4 = 0 : JobOk = 0
  CLOSE #1 : OPEN #1, 4, 0, "D1:JOBS.CFG"
  IF ERR() = 1
    INPUT #1, ScratchText
    IF ScratchText = "MUTINREX JOBS 1"
      INPUT #1, Q3 : INPUT #1, Q1 : INPUT #1, Q2
      IF ERR() = 1
        IF NOT Q3
          JobOk = 1
        ELIF Q1 >= 0 AND Q1 <= 23 AND Q2 >= 0 AND Q2 <= 59
          JobOk = 1 : Q4 = 1
        ENDIF
      ENDIF
    ENDIF
  ENDIF
  CLOSE #1
ENDFUNC

FUNC CollectLastCaller()
  LOCAL K, N, C
  IF DPEEK($3EBC) = 0 THEN RETURN
  RemmsSession = DPEEK($3EBC)
  IF PEEK(RemmsSession) <> 77 OR PEEK(RemmsSession + 1) <> 9 THEN RETURN
  IF PEEK(RemmsSession + 103) <> 1 OR PEEK(RemmsSession + 96) THEN RETURN
  N = PEEK(RemmsSession + 2) : IF N > 25 THEN N = 25
  IF N = 0 THEN RETURN
  FOR K = 0 TO 24
    C = 32
    IF K < N THEN C = PEEK(RemmsSession + 3 + K) & 127
    IF C >= 32 AND C < 96 THEN C = C - 32
    LastCaller(K) = C
  NEXT K
  LastOk = 1
  POKE RemmsSession + 103, 0
ENDFUNC

FUNC PatchSnapshot()
  LOCAL K
  PutNumber(248, 7, Calls, SystemOk)
  PutNumber(265, 6, Users, Users >= 0)
  PutNumber(407, 6, Messages, AreaOk AND MessageOk)
  PutNumber(425, 2, Bases, AreaOk)
  PutNumber(453, 2, FileAreas, AreaOk)
  IF NOT JobOk
    TempText = "-----"
  ELIF Q4
    TempText = STR$(100 + Q1)[2] : TempText =+ ":" : TempText =+ STR$(100 + Q2)[2]
  ELSE
    TempText = "OFF"
  ENDIF
  PutText(468, 5)
  IF LastOk
    FOR K = 0 TO 24 : View(494 + K) = LastCaller(K) : NEXT K
  ELSE
    PutDashes(494, 25)
  ENDIF
  IF CfgStatus <> 1
    PutDashes(673, 3) : PutDashes(690, 6)
  ELSE
    IF CarrierWatch THEN TempText = "ON" ELSE TempText = "OFF"
    PutText(673, 3)
    TempText = STR$(IdleMinutes) : TempText =+ " MIN" : PutText(690, 6)
  ENDIF
  TempText = "OFFLINE" : PutText(648, 10)
  TempText = "0/1" : PutText(705, 3)
  TempText = "INITIALIZING" : PutText(889, 30)
ENDFUNC

FUNC WriteView(CONST Path AS STRING)
  CLOSE #1 : OPEN #1, 8, 0, Path
  IF ERR() <> 1 THEN CLOSE #1 : RETURN 0
  TempText = "MWFC"
  FOR Q1 = 1 TO 4 : PUT #1, PEEK(ADR(TempText) + Q1) : NEXT Q1
  PUT #1, 1 : PUT #1, 192 : PUT #1, 3 : PUT #1, 0
  BPUT #1, ADR(View), 960
  Q1 = ERR() : CLOSE #1
  RETURN Q1 = 1
ENDFUNC

FUNC VerifyView(CONST Path AS STRING)
  LOCAL K, C
  CLOSE #1 : OPEN #1, 4, 0, Path
  IF ERR() <> 1 THEN CLOSE #1 : RETURN 0
  IF NOT HeaderOk() THEN CLOSE #1 : RETURN 0
  FOR K = 0 TO 959
    GET #1, C
    IF ERR() <> 1 OR C <> View(K) THEN CLOSE #1 : RETURN 0
  NEXT K
  GET #1, C
  Q1 = ERR() : CLOSE #1
  RETURN Q1 = 136
ENDFUNC

FUNC CopyFile(CONST Source AS STRING, CONST Dest AS STRING)
  LOCAL Code, Got, K
  CLOSE #1 : CLOSE #2
  OPEN #1, 4, 0, Source : Code = ERR()
  IF Code <> 1 THEN CLOSE #1 : RETURN 0
  OPEN #2, 8, 0, Dest : Code = ERR()
  IF Code <> 1 THEN CLOSE #1 : CLOSE #2 : RETURN 0
  DO
    BGET #1, ADR(Chunk), 125 : Code = ERR() : Got = DPEEK($358)
    IF Got > 0 THEN BPUT #2, ADR(Chunk), Got
    IF ERR() <> 1 THEN Code = ERR() : EXIT
  LOOP UNTIL Code = 136 OR Got = 0
  CLOSE #1 : CLOSE #2
  RETURN Code = 136 OR (Code = 1 AND Got = 0)
ENDFUNC

FUNC SaveSnapshot()
  F$ = DataDrive$ : F$ =+ "WFCVIEW.TMP"
  D$ = DataDrive$ : D$ =+ "WFCVIEW.DAT"
  IF NOT WriteView(F$) THEN RETURN 0
  IF NOT VerifyView(F$) THEN XIO 33, #1, 0, 0, F$ : RETURN 0
  ScratchText = DataDrive$ : ScratchText =+ "WFCVIEW.BAK"
  XIO 33, #1, 0, 0, ScratchText
  Q1 = CopyFile(D$, ScratchText)
  XIO 33, #1, 0, 0, D$
  TempText = F$ : TempText =+ ",WFCVIEW.DAT"
  XIO 32, #1, 0, 0, TempText
  IF ERR() = 1 THEN RETURN 1
  IF CopyFile(F$, D$) AND VerifyView(D$)
    XIO 33, #1, 0, 0, F$
    RETURN 1
  ENDIF
  XIO 33, #1, 0, 0, D$
  IF Q1 THEN Q2 = CopyFile(ScratchText, D$)
  RETURN 0
ENDFUNC

INCLUDE "ramcache.bas"
